# Architecture & Data Topology Specification

**Project:** LeverPilot  
**Target Platform:** iOS 17+ (iPhone Landscape), iPadOS 17+, macOS 14+  
**Language / Concurrency:** Swift 6 (Strict Concurrency Checking)  
**Status:** Version 0.3.0 (Milestone 7 Complete)  
**Revision:** 3.0  
**Date:** November 30, 2026  

---

## 1. Executive Summary & Design Philosophy

LeverPilot is a high-precision digital twin and software copilot engineered for manual lever espresso platforms (specifically the Flair 58 / 59) equipped with Bluetooth transducers and smart scales, built around the Open Espresso Profile Format (OEPF) / Meticulous profile standard.

The application serves three operational workflows across a unified shell:
1. **Brew Console & In-Flight Barista Copilot (`ProfileConsoleView`, `BaristaHUDView`, `ShotRecordView`)**: Profile browsing, sparse pre-flight dial-in overrides, real-time low-latency HUD telemetry (target steering curves, delta guidance cues, limit guardrails, terminal approach reticle), and immediate post-shot telemetry review.
2. **Shot History & Cockpit Replay (`ShotHistoryBrowserView`, `ShotProfileAuditSheet`, `ShotReplayView`)**: Forensic master-detail inspection of archived `.shotlog` pulls using a shared tight-headroom dual-axis chart (`ShotTelemetryChartView`), historical profile snapshot auditing, and full-HUD scrubbed playback (`ShotPlaybackController`).
3. **System & Companion Appliance (`SettingsView`, `HardwareSettingsSheet`, `MeticulousServer`)**: Threshold and iCloud sync configuration, BLE peripheral pairing/diagnostics, and a continuous Meticulous API v0.4 loopback server for ecosystem clients (Metic/MeticAI, Beanconqueror, `meticulous-web-ui`).

In accordance with OEPF §4, unsupported motorized capabilities (such as motorized piston position or electrical power stages) utilize non-blocking visual approximation and pre-flight notices rather than synthetic emulation.

---

## 2. System Topology (The 5-Layer Stack)

The architecture enforces a strict unidirectional data flow. Higher layers observe lower layers; lower layers have zero knowledge of higher layers.

```
+-------------------------------------------------------------------------+
| Layer 4: Presentation, Responsive Layout & Formatting                   |
| • Brew: ProfileConsoleView • ProfileHeroDossierView • RotaryEncoderDeck |
| • Sheets: ProfileSummarySheet • ProfileVariableOverridesView            |
|           ShotProfileAuditSheet • HardwareSettingsSheet                 |
| • Flight / Replay: BaristaHUDView • LeftCockpitView • ShotReplayView    |
|                    StageDynamicsChartView • ExitTriggersPanelView       |
| • Analysis: ShotHistoryBrowserView • ShotRecordView                     |
|             (shared ShotTelemetryChartView)                             |
| • System: SettingsView • QuickHardwareDockView                          |
| • Design Tokens & Formatting: Theme • ViewportRegime • DisplayFormatter |
+------------------------------------^------------------------------------+
                                     | Observes via @Observable / @State
+------------------------------------+------------------------------------+
| Layer 3: State & Orchestration                                          |
| ShotCoordinator (@MainActor @Observable class)                          |
| • Owns MachineState (.idle, .armed, .extracting, .shotEnded)            |
| • Evaluates stage transitions & auto-start / auto-stop heuristics       |
| • Manages guidance frame buffer, terminal reticle, and ShotRecord save  |
+------------------------------------^------------------------------------+
                                     | Consumes AsyncStream<MachineFrame>
+------------------------------------+------------------------------------+
| Layer 2: Engine & Telemetry Bridges                                     |
| +--------------------------------+  +---------------------------------+ |
| | ProfileExecutionEngine         |  | TelemetryProvider               | |
| | (Pure, Nonisolated Struct)     |  | (Protocol Contract)             | |
| | • Trajectory interpolation     |  +---------------------------------+ |
| | • Normalized trigger progress  |  | BLETelemetryProvider (Live)     | |
| | • Limit guardrail checks       |  | ScenarioTelemetryProvider (Sim) | |
| +--------------------------------+  +---------------------------------+ |
+------------------------------------^------------------------------------+
                                     | Streams Hardware / Mock Telemetry
+------------------------------------+------------------------------------+
| Layer 1: Hardware, Stores & Loopback Transceivers                       |
| • EspressoBLEManager (CoreBluetooth central manager)                    |
| • BookooScaleDriver / BookooPressureDriver (GATT streaming)             |
| • ProfileStore (Disk/Bundle catalog, overrides, variable resolution)    |
| • ShotRecordStore / ShotStorageLocator (.shotlog + iCloud Ubiquity)     |
| • MeticulousServer (v0.4 HTTP + Engine.IO v4 polling loopback actor)    |
+------------------------------------^------------------------------------+
                                     | Validates & Conforms
+------------------------------------+------------------------------------+
| Layer 0: OEPF Domain & Contracts                                        |
| • MeticulousProfile • MachineFrame • GuidanceFrame                      |
| • ShotRecord • ProfileOverride • SensorKey • MachineConfig              |
+-------------------------------------------------------------------------+
```

---

## 3. Concurrency & Isolation Model (Swift 6)

1. **Stateless Core Engine (`ProfileExecutionEngine`)**:
   * Marked `nonisolated struct` with `Sendable` conformance.
   * Maintains **zero mutable state**, no internal timers, no background tasks, and no actor hops.
   * Calls `nonisolated` pure formatting helpers in `DisplayFormatter` (`Sendable`) for HUD trigger strings.
2. **Orchestrator (`ShotCoordinator`)**:
   * Isolated to `@MainActor` and marked `@Observable`.
   * Resolves `$variable` tokens at arm time via `ProfileStore.resolveForExecution(_:)` (`MeticulousProfile.processProfileVariables`), and stamps the resolved snapshot into the archived `ShotRecord`.
3. **Telemetry Streams (`TelemetryProvider`)**:
   * `protocol TelemetryProvider: AnyObject, Sendable`, streaming synchronized `MachineFrame` values over `AsyncStream<MachineFrame>`.
4. **Hardware Driver (`EspressoBLEManager`)**:
   * Manages CoreBluetooth delegate callbacks on a dedicated queue while exposing `@Observable` slot state to the UI.
5. **Loopback Server (`MeticulousServer`)**:
   * Isolated as a Swift 6 `actor`, reporting operational state (`disabled`, `standby`, `active`) via `MeticulousTransponder`.

---

## 4. Telemetry Ingestion & In-Flight Processing

### 4.1. Metronome Ingestion Engine
1. **Sample-and-Hold Buffer**: Incoming raw packets asynchronously update `rawPressure` and `rawWeight` with packet timestamps.
2. **Dual-Channel Staleness Watchdog**: Flags `isScaleStale` / `isPressureStale` if no packet arrives for > 500ms.
3. **Weight Latching Policy (ADR-009)**: Latches onto the last known valid weight during packet gaps, preventing drops to `0.0g`.
4. **10 Hz Clock Metronome**: Emits a synchronized `MachineFrame` every 100ms (+/- 1ms) to `ShotCoordinator`.

### 4.2. Signal Conditioning Algorithms

#### Flow Derivation (Rolling Linear Regression)
Buffers the most recent 6 scale samples (500ms window) and derives flow as the best-fit OLS slope (assuming `1 g ≈ 1 ml` espresso density for 1:1 overlay onto OEPF `ml/s` curves):

$$\text{Flow} = \frac{N \sum (t \cdot w) - \sum t \sum w}{N \sum (t^2) - (\sum t)^2}$$

If $\Delta t > 0.5\text{s}$ between scale packets, the regression buffer is purged and re-anchored before resuming flow output.

#### Delta Deadbands
* **Pressure Deadband**: $\pm 0.4\text{ bar}$
* **Flow Deadband**: $\pm 0.3\text{ ml/s}$
Variations inside the deadband display `"ON TARGET"`.

#### HUD Sliding Viewport (`StageDynamicsChartView`) & Forensic History Chart (`ShotTelemetryChartView`)
* **Live HUD (`StageDynamicsChartView`)**: Enforces a bounded sliding window (`slidingWindowSpan = 25.0s`) during extraction and replay.
* **Post-Shot & History (`ShotRecordView` & `ShotHistoryBrowserView`)**: Both views share `ShotTelemetryChartView`, `ShotStageBreadcrumbsView`, and `ShotTelemetryMetricsFooter`—providing tight 8% headroom Y-ceiling snapping (`5–14`), duration-clamped X-axes, dual colored Y-axes (`ml/s` leading, `bar` trailing), dynamic weight scaling, and dashed stage transition hairlines.

---

## 5. Shot Lifecycle & Extraction Heuristics

```
[.idle] ---> Select Profile ---> [.armed] (BLE Tare & Timer Reset)
                                      |
                                      | Pressure >= autoStartPressure (Auto-Start)
                                      v
                                 [.extracting] <---+
                                      |            | Evaluate Stage Triggers
                 Check Auto-Stop      |            | Advance Stage & Baseline
                 or Weight Cutoff     +----+-------+
                                           v
                                      [.shotEnded] (BLE Stop Timer + Tail Trim)
                                           |
                                           | ShotRecordView Review Dismissed
                                           v
                                        [.idle]
```

* **Auto-Start**: Strictly pressure-gated ($\ge \text{autoStartPressure}$, default `0.5 bar`) while `.armed`.
* **Auto-Stop**: Activates once $\text{Elapsed Time} \ge 5.0\text{s}$ and ($\text{Weight} \ge 5.0\text{g}$ or $\text{Weight} \ge \text{Dose}$), triggering when smoothed flow $\le \text{deadFlowThreshold}$ (default `0.15 ml/s`) sustained for `deadFlowSustainDuration` (default `2.0s`), suspended whenever `isScaleStale` is true.
* **Tail Trimming**: Retroactively snaps archived duration and final weight to the final significant flow sample.

---

## 6. Storage, Persistence, and State Boundaries

1. **Profiles & Overrides (`ProfileStore`)**:
   * Bundled factory presets load from the app bundle; user profiles reside in `<Documents>/Profiles/*.json`.
   * Pre-flight dial-in tweaks (`Dose`, `Final Weight`, `Temperature`, `Variables`) save either ephemerally for the session or as sparse `ProfileOverride` deltas in `UserDefaults` (`profile_dial_in_overrides`). Base profile JSON files on disk remain untouched.
2. **Shot Logs & iCloud Sync (`ShotRecordStore` / `ShotStorageLocator`)**:
   * Completed pulls persist atomically via `NSFileCoordinator` in `.shotlog` format inside the resolved iCloud Ubiquity container (when enabled and signed in) with transparent local sandbox fallback and dual-read support for legacy `.json` shot files.
   * `NSMetadataQuery` ingests remote additions and prunes deletions reactively across iPadOS and macOS.
