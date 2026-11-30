# Domain Glossary

### Coffee Extraction Physics
* **Pre-infusion / Soak**: Wetting the coffee puck at low pressure (1.0–3.0 bar) to saturate grounds, eliminate air pockets, and reduce channeling.
* **First Drip**: The timestamp and weight threshold (typically >= 0.5g) when the first drops of liquid fall through the portafilter into the cup.
* **Puck Resistance**: Dynamic hydraulic resistance calculated in real-time as Pressure / Flow (`bar / (ml/s)`).
* **Lever Vacuum (Suck-Back)**: Transient vacuum created in the brew chamber when raising a manual lever arm. Causes pressure transducers to read zero or slightly negative.

### Engine & Profiling Concepts
* **Knot**: A coordinate pair `(x, y)` in a stage's dynamics array defining a target setpoint `y` at domain progress `x`.
* **Horizon**: The maximum anticipated domain span (`x`) of a stage used to render the full trajectory curve on the HUD.
* **Zero-Order Hold (`.none`)**: Step interpolation mode where the setpoint instantly jumps and holds the knot value without ramping.
* **Deadband**: An intentional tolerance zone around a target setpoint where the system considers the pull `"ON TARGET"`, preventing visual indicator jitter.
* **Limit / Guardrail**: A safety ceiling capping pressure (`bar`) or flow (`ml/s`). Exceeding a limit trips an audio/visual alarm (`LIMIT BREACHED!`).
* **Tail Trimming**: Retroactively snapping final shot duration and weight to the exact sample where flow permanently fell below cutoff, pruning the sustained 2.0s confirmation window.
* **Stage-Relative Exit Trigger (`relative: true`)**: A condition evaluated strictly against the local delta accumulated since entering the current stage (e.g. elapsed stage time $t - t_0$, or stage weight $w - w_0$).
* **Absolute Shot Exit Trigger (`relative: false`)**: A condition evaluated against the cumulative extraction timeline or aggregate scale weight since shot start ($t = 0.0\text{s}$). Default behavior when `relative` is omitted in the OEPF schema.
* **Dial-In Override (`ProfileOverride`)**: Sparse session or persisted user adjustments (`Dose`, `Final Weight`, `Temperature`, `Variables`) layered in memory over a base profile without mutating the canonical profile JSON file on disk.

### Fault Tolerance & Signal Continuity
* **Sensor Staleness / Heartbeat**: The duration threshold (500ms) after which the absence of incoming GATT notifications marks a sensor degraded (`isStale = true`).
* **Weight Latching**: Freezing the last verified positive weight reading during a radio dropout to prevent downward graph spikes, zero-weight collapse, and erroneous flow calculations.
* **Regression Re-Anchoring**: Purging the 6-sample OLS rolling buffer when the time delta between packets exceeds 500ms ($\Delta t > 0.5\text{s}$) to prevent burst arrivals from producing false rate-of-change spikes.
* **Mid-Flight Reconnection Immunity**: A safeguard ensuring that re-establishing a Bluetooth connection during `.extracting` never issues a tare command, zeroes the shot clock, or re-arms the state coordinator.

### Integration, UI & Persistence Concepts
* **Loopback REST Emulation (`MeticulousServer`)**: A local Swift `actor` HTTP/Engine.IO v4 polling server (`127.0.0.1:8080`, Contract v0.4) implementing the Meticulous machine API so ecosystem tools (Metic/MeticAI, Beanconqueror, `meticulous-web-ui`) can query shot archives and profiles without cloud dependencies.
* **`.shotlog` Persistence & iCloud Ubiquity**: Atomic `NSFileCoordinator`-managed shot log persistence (`ShotStorageLocator`) with reactive `NSMetadataQuery` iCloud sync between iPadOS and macOS and read compatibility for legacy `.json` logs.
* **Sliding Viewport Window**: The bounded horizontal domain window (`slidingWindowSpan = 25.0s`) rendered on `StageDynamicsChartView`. Once elapsed stage time exceeds this window, the X-axis continuously scrolls to keep the live extraction point pinned near the right edge of the display.
* **Viewport Regime (`ViewportRegime`)**: Centralized available-space classifier driving responsive adaptation across macOS, iPadOS (full and compact split windows), and locked iPhone Landscape.
