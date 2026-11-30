# LeverPilot UI & Editorial Canon (v0.3 Reference)

Authoritative visual, editorial, and formatting standard for LeverPilot UI work. Keep all user-facing strings, tokens, and controls aligned with this reference and `LeverPilot/Theme/`.

---

## 1. Capitalization & Hierarchy Rules

Determine casing strictly by the element's **UI role**:

1. **`UPPERCASE` (Monospaced) — Structural Chrome & Telemetry Tags**
   * Section headers & card eyebrows: `PARAMETERS`, `VARIABLES`, `DOSE`, `CLOUD SYNC`, `PAIRED DEVICES`, `PROGRAMMED TARGETS`, `STAGE SEQUENCE`
   * Table columns & metric pod titles: `#`, `STAGE`, `TYPE`, `TARGET`, `EXIT RULES`, `FINAL WEIGHT`, `TEMPERATURE`, `PEAK PRESSURE`, `PEAK FLOW`, `FINAL TIME`
   * Compact status & mode pills: `STAGE 01`, `CONNECTED`, `UNPAIRED`, `OFF`, `READY (PORT 8080)`, `iCLOUD READY`, `SNAPSHOT`, `OVERRIDDEN`, `PRESSURE`, `FLOW`, `ABORTED`, `LIMIT`, `ON TARGET`, `EASE OFF`, `PULL HARDER`

2. **`Title Case` — Interactive Controls & Screen/Row Titles**
   * Screen & sheet titles: `Settings`, `Bluetooth Devices`, `Profile Overrides`
   * Buttons, links & menu actions: `Done`, `Cancel`, `Save & Apply`, `Apply (Session)`, `Revert to Profile Defaults`, `Summary`, `Configure`, `Profile`, `Replay`, `Connect`, `Forget`, `Tare`, `Reset Defaults`
   * Setting & parameter row names: `Default Dose`, `Final Weight`, `Temperature`, `Auto-Start Pressure`, `Auto-Stop Flow`, `Auto-Stop Sustain`, `iCloud Shot Sync`, `Keep Screen Awake`

3. **Natural / As-Authored Case — Domain Data & Hardware Content**
   * Never force-uppercase profile names (`Slinky`), authors (`Ben Self`), variable names (`TaperWeight`), stage names (`Soak`, `Ramp & Extract`, `Taper Tail`), or discovered BLE device names (`BOOKOO_EM 997511`).

4. **`Sentence case` — Helper Copy, Condition Prose & Empty States**
   * Banners, subtitles, alerts & inline rule prose: `"Profile overrides apply locally. Profile JSON file on disk remains untouched."`, `Exit: Weight ≥ 4g • Time ≥ 10s`, `Limit ≤ 1.5 ml/s`
   * Empty / fallback states: `No exit trigger`, `No limit active`, `No exit triggers active`, `Standby — no active profile`

---

## 2. Domain Terminology

* **Profile**: The OEPF extraction definition (avoid *Recipe*, *Template*).
* **Dose**: Weight of ground coffee in the portafilter (`g`).
* **Final Weight**: Target output weight in the cup (OEPF `final_weight`, `g`)—also used consistently as the measured final weight pod label (`FINAL WEIGHT`) in `ShotHistoryBrowserView` and `ShotRecordView` to match on-machine terminology.
* **Temperature**: Brew water temperature (`°C`).
* **Pressure**: Water column force (`bar`).
* **Flow**: Volumetric/gravimetric extraction derivative (`ml/s`, avoid *Flow Rate* in UI labels).
* **Scale** & **Pressure Device**: Canonical BLE peripheral role names (avoid *Pressure Gauge* in UI copy).

---

## 3. Units, Clocks & Formatting (`DisplayFormatter`)

All formatted numbers, units, comparisons, and clocks MUST route through `LeverPilot/Theme/DisplayFormatter.swift` (`nonisolated Sendable`) and apply `.monospacedDigit()` on dynamic/tabular readouts:

* **Canonical Unit Tokens:** `g`, `s`, `bar`, `ml/s`, `°C`, `%`
  *(Never emit `gr`, `sec`, `mL/s`, `°c`, or uppercase `BAR`/`G`/`S` in the UI.)*
* **Condensed Inline Spacing:**
  * Single-glyph/symbol units (`g`, `s`, `°C`, `%`) attach tight: `18.0g`, `10.0s`, `90°C`, `100%`.
  * Word/compound units (`bar`, `ml/s`) take one space: `3.0 bar`, `1.5 ml/s`.
  * Symbolic `$variable` references always take a space before their unit: `$weight_EightyPercent g`.
  * Two-tone steppers and metric pods render value and muted unit as separate `Text` views in an `HStack(spacing: 2)`.
* **Decimal Precision:**
  * Profile specifications (Summary targets/limits/triggers/variables and Audit rows) use `compactDecimal` (`0 ➔ 3 bar`, `1 ➔ 2.2 ml/s`, `4g`, `10s`, `28g`).
  * Live telemetry, dose, and recorded shot metrics keep fixed `.1f` (or `.2f` on flow threshold / live pressure slot).
* **Clocks:**
  * Archived/post-shot durations use condensed `m:ss` with no leading zero and no trailing `s` (`0:26`).
  * Live HUD elapsed time uses fixed-width `paddedSeconds` (`00.0s`).
* **Comparison Operators:** Typographic `≥` and `≤` (avoid ASCII `>=` / `<=`).

---

## 4. Variable Representation by Context

* **`ProfileVariableOverridesView` (`Configure`):** Editor context shows `variable.name` (`TaperWeight`), technical subtitle (`Key: $weight_EightyPercent • WEIGHT`), and editable value (`28.0 g`).
* **`ProfileSummarySheet` (`Summary`):** Pre-flight context resolves `$variables` via `processProfileVariables`, marks variable-backed values with a trailing `*` (superscript `11pt .bold` at `baselineOffset: 7` on `20pt` target numbers; inline `*` on `8–9pt` limits/triggers), highlights overridden values in `Color.white`, and lists `variable.name: value` (`TaperWeight: 28g`) in the `VARIABLES` strip.
* **`ShotProfileAuditSheet` (`Profile`):** Read-only historical snapshot displays baked stage values (`Weight ≥ 28g`) and lists `variable.name: value` (`TaperWeight: 28g`) under `PROGRAMMED TARGETS`.

---

## 5. Visual Tokens & Button Hierarchy (`Theme.swift`)

* **Telemetry Tokens (`Theme.Telemetry`):**
  * `pressure`: `#22C55E` (`Color(red: 0.13, green: 0.77, blue: 0.51)`)
  * `flow`: `#0EA5E9` (`Color(red: 0.06, green: 0.65, blue: 0.91)`)
  * `power`: `#F97316` (`Color(red: 0.98, green: 0.45, blue: 0.09)`)
  * `weight`: `#F59E0B` (`Color(red: 0.96, green: 0.62, blue: 0.04)`)
  * `blondingAmber`: `Color(red: 0.90, green: 0.66, blue: 0.34)`
  * `warning` / `alert` / `inactive`
  * Active dial-in overrides: `Color.white`
* **Surfaces & Borders:** Always use `Theme.Surface.*` (`canvas`, `card`, `overlay`, `footer`, `well`, `wellSubtle`, `control`, `track`, `selected`, `pillHighlight`) and `Theme.Border.*` (`subtle`, `hair`, `active`, `glassGradient`) instead of raw `Color.white.opacity(...)` on cards/wells/controls. Use `.clipShape(RoundedRectangle(...))` rather than deprecated `.cornerRadius(...)`.
* **Button Shapes & Status Pills:**
  * Affirmative primary CTAs (`Apply (Session)`, `Connect`, `Open Settings`, post-shot `Done`): Filled `Color.white` `.capsule` with black text.
  * Sheet dismiss & console inspect actions (`Done` on Summary/Audit/Hardware, `Summary`, `Configure`): `.buttonStyle(.bordered)` + `.buttonBorderShape(.capsule)` + `.tint(.white.opacity(0.85))`.
  * Secondary utilities (`Cancel`, `Save & Apply`, `Revert to Profile Defaults`, `Refresh`, `Reset Defaults`, `Tare`): `.buttonStyle(.bordered)` rounded rect.
  * Status badges (`iCLOUD READY`, `READY`, `CONNECTED`, `SNAPSHOT`, `OVERRIDDEN`, `ABORTED`): `.clipShape(Capsule())`.
