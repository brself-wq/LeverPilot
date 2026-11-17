# Milestone 6 — Track 4 Gap Analysis: Shot Telemetry & Charting

- **Baseline:** LeverPilot v0.3.0 (`main`)
- **Client Under Test:** Metic / MeticAI `v3.0.0-beta.11` (`hessius/MeticAI` tag `v3.0.0-beta.11`)
- **Canonical Reference:** `MeticulousHome/meticulous-backend` (`shot_manager.py`, `shot_database.py`, `api/history.py`)
- **Posture:** Strict objective compliance; zero client-specific band-aids, zero `.shotlog` mutation, zero telemetry falsification.

---

## Executive Summary

AI diagnostics (`POST /api/shots/analyze`, `analyze-llm`) succeeded while shot charting (`GET /api/shots/data/{date}/{filename}`) and summary metrics (`total_time`) failed or misrendered because the two MeticAI code paths consume different fields and endpoints:

1. **AI Diagnostics** (`packages/core/src/routes/shots.ts` -> `computeRichLocalAnalysis` in `shotAnalysis.ts`) fetches `GET /api/v1/history` (defaulting `dump_data = true`) and computes stage durations from `pt.time / 1000`.
2. **Shot Charting & Metrics** (`packages/core/src/routes/shotsRead.ts` -> `historyStore.ts` + `machineHistory.ts`) fetches `POST /api/v1/history` with `dump_data: false` and builds chart X-axes from `pt.profile_time / 1000`.

| ID | Component | Severity | Root Cause | Action |
|---|---|---|---|---|
| INV-01 | `ShotRecord+Meticulous.swift` | Critical | `profile_time` resets to `0` per stage instead of monotonic shot-elapsed ms | Fix in LeverPilot |
| INV-02 | `MeticulousPayload.swift` / `Server` | High | `SearchParams.ids` rejects integer `db_key`s (`[1]`) and silently drops POST body | Fix in LeverPilot |
| INV-03 | Upstream `MeticAI v3.0.0-beta.11` | Critical | `historyStore.ts` sends `dump_data: false`; `shotsRead.ts` reads `entry.data` (`null`) | Upstream defect (NO band-aid) |
| INV-04 | `MeticulousServer.swift` | High | `max_results <= 0` (unlimited in `shot_database.py`) returns 0 / traps `prefix()` | Fix in LeverPilot |
| INV-05 | `Docs/MeticulousProtocolContract.md` | Medium | Contract §4.3 `sensors` keys drift from `shot_manager.py` and `MeticulousPayload.swift` | Fix Contract Doc |
| INV-06 | `MeticulousServer.swift` (Socket.IO) | Medium | Static idle `status` and wrong schema on `"sensors"` event (`Temperatures` vs `SensorData`) | Scope / Fix in LeverPilot |
| INV-07 | `MeticulousPayload.swift` | Low | `Double.sanitizedTelemetry` serializes IEEE 754 `-0.0` as `-0` | Fix in LeverPilot |

---

## Discrete Invariant Specifications

### INV-01: `profile_time` Must Be Monotonic Shot-Elapsed Milliseconds

#### Root Cause Analysis
- **MeticAI & Canonical Backend:**
  - `shot_manager.py` (`formated_data`): emits `"time": shotData.time` and `"profile_time": shotData.profile_time if shotData.profile_time is not None else shotData.time`.
  - `packages/core/test/contract/shots.test.ts` (`ENTRY.data`): Stage `"Bloom Soak"` emits `profile_time: 0, 4000`; subsequent stage `"Extraction"` continues monotonically at `profile_time: 10000, 15000`.
  - `packages/core/src/routes/shotsRead.ts`: uses `pt.profile_time ?? pt.time ?? 0` for all non-retracting samples (switching to `pt.time` only when `status.toLowerCase() === "retracting"`), dividing by `1000` for chart X-axis coordinates.
  - `packages/core/src/logic/machineHistory.ts` (`historyMetrics`): computes `total_time` from `lastPoint?.profile_time ?? lastPoint?.time`.
  - `apps/web/src/hooks/useMachineTelemetry.ts`: computes live `shot_timer` from `data.profile_time / 1000`.
- **LeverPilot Defect (`ShotRecord+Meticulous.swift`):**
  Computes `profileTimeMs` from `sample.timestamp - stageStart`, resetting `profile_time` to `0` at every stage transition. On the verified `Slinky` capture (`33.367s` total), `profile_time` folds backward twice (`0 -> 10048 -> 0 -> 17566 -> 0 -> 5547`), overlapping all stages on the chart and reporting `total_time = 5.547s`.

#### Expected vs. Actual JSON Diff
    // Stage 1 ("Soak") ends at t=10.048s -> Stage 2 ("Ramp & Extract") begins at t=10.151s:
     {
    -  "profile_time": 0,
    +  "profile_time": 10151,
       "time": 10151,
       "status": "Ramp & Extract"
     }

    // Final sample of Stage 3 ("Taper Tail") at t=33.367s:
     {
    -  "profile_time": 5547,
    +  "profile_time": 33367,
       "time": 33367,
       "status": "Taper Tail"
     }

#### Proposed Fix
Keep `stageRelativeSec` strictly local for `resolveSetpoint(for:at:variables:)` knot interpolation; set `profileTime: elapsedMs` on `MeticulousDataPoint` (freezing only if `status.lowercased() == "retracting"`).

#### Proposed Test Assertion
    let entry = multiStageRecord.toMeticulousHistoryEntry()
    let points = try XCTUnwrap(entry.data)
    XCTAssertEqual(points.first?.profileTime, 0)
    for i in 1..<points.count {
        XCTAssertGreaterThanOrEqual(points[i].profileTime, points[i - 1].profileTime)
    }
    XCTAssertEqual(points.last?.profileTime, points.last?.time)

---

### INV-02: `SearchParams.ids` Must Support Mixed `(String | Int)` Identifiers

#### Root Cause Analysis
- **Canonical Backend (`shot_database.py`):** `ids: List[str | int] = Field(default_factory=list)`, matched against `history_table.c.id` (integer `db_key`), `history_table.c.uuid` (string UUID), and `profile_table.c.id`.
- **MeticAI (`DirectShotDataService.ts` `getShotData`):** passes `ids: [shotId]` where `shotId` may be a `number` or `string`.
- **LeverPilot Defect (`MeticulousPayload.swift` & `MeticulousServer.swift`):** `MeticulousHistoryQueryParams.ids` is `[String]?`, and `MeticulousServer.swift` decodes with `try? JSONDecoder().decode(...)`. Sending `ids: [1]` throws `typeMismatch`, which `try?` swallows, silently ignoring the entire POST body (`ids`, `dump_data`, `max_results`, `sort`).

#### Expected vs. Actual Behavior Diff
    Request: POST /api/v1/history  {"ids": [1], "dump_data": true}

    - Actual: JSONDecoder fails on ids:[1]; returns up to 20 latest shots unfiltered.
    + Expected: Decodes integer db_key 1 and returns only the matching HistoryEntry (db_key == 1).

#### Proposed Fix
Introduce a polymorphic `MeticulousQueryID: Codable, Sendable` enum (`.string(String)` / `.int(Int)`), match `.int(k)` against `stableKey`, and return HTTP `400`/`422` on malformed JSON/validation errors matching `api/history.py`.

#### Proposed Test Assertion
    let body = #"{"ids":[1,"abc"],"dump_data":true}"#.data(using: .utf8)!
    let params = try JSONDecoder().decode(MeticulousHistoryQueryParams.self, from: body)
    XCTAssertEqual(params.ids, [.int(1), .string("abc")])

---

### INV-03: Upstream `MeticAI v3.0.0-beta.11` Defect — `dump_data: false` in `historyStore.ts`

#### Root Cause Analysis
- **Canonical Backend (`shot_database.py` & `api/history.py`):** `search_history()` sets `data = None` unless `params.dump_data` is true.
- **MeticAI (`v3.0.0-beta.11` and `v3.0.0`):**
  - `packages/core/src/logic/historyStore.ts` (`loadMachineHistory`) queries `POST /api/v1/history` with `dump_data: false`.
  - `packages/core/src/routes/shotsRead.ts` (`GET /api/shots/data/{date}/{filename}`) calls `loadVisibleHistory(platform)` and reads `entry.data ?? []`.
  - `packages/core/src/logic/machineHistory.ts` (`historyMetrics`) reads `entry.data` for `total_time` and `final_weight`.
  - `packages/core/test/contract/shotsRead.test.ts` masks this defect because `scriptedMachine` ignores the POST body `dump_data: false` and always returns full `SHOTS`.
- **LeverPilot Compliance:** `MeticulousServer.swift` returns `data: null` when `dump_data == false`, which is 100% compliant with `shot_database.py`.

#### Expected vs. Actual JSON Diff
    Request: POST /api/v1/history  {"max_results": 1000, "dump_data": false}

    LeverPilot Response (Canonical):
      { "history": [{ "id": "...", "data": null }] }

    - MeticAI shotsRead.ts assumption: entry.data is populated despite dump_data: false.
    + Canonical contract: Telemetry consumers must pass dump_data: true (or call GET /api/v1/history).

#### Compliance Ruling
Do **not** alter LeverPilot to return `data` when `dump_data == false`. Track this as an upstream `hessius/MeticAI` issue (`shotsRead.ts` needs a `dump_data: true` lookup by shot `id` rather than reusing `loadVisibleHistory`).

---

### INV-04: `max_results <= 0` Unlimited Semantics in `SearchParams`

#### Root Cause Analysis
- **Canonical Backend (`shot_database.py` & `api/history.py`):**
  - `SearchParams.max_results` defaults to `20` on both `GET` and `POST /api/v1/history`.
  - `if params.max_results > 0: stmt = stmt.limit(params.max_results)` — values `<= 0` disable the limit and return all matching records.
- **LeverPilot Defect (`MeticulousServer.swift`):**
  - `let ceiling = maxResultsParam ?? 20` followed by `candidates.prefix(ceiling)`: passing `max_results=0` returns zero entries, and `max_results=-1` triggers a Swift runtime precondition trap in `Array.prefix(-1)`.

#### Expected vs. Actual Behavior Diff
    Request: POST /api/v1/history  {"max_results": 0}   (or -1)

    - Actual: Returns 0 entries (max_results=0) or traps in prefix(-1) (max_results=-1).
    + Expected: No limit applied; returns all matching shots.

#### Proposed Test Assertion
    // With >0 shots stored:
    // POST /api/v1/history {"max_results": 0} -> 200 OK with all shots
    // POST /api/v1/history {"max_results": -1} -> 200 OK with all shots (no crash)

---

### INV-05: Contract Doc §4.3 `sensors` & `shot` Schema Drift

#### Root Cause Analysis
- **Canonical Backend (`shot_manager.py` `formated_data`):**
  Emits `"shot": {"pressure", "flow", "weight", "gravimetric_flow", "setpoints"}`, `"time"`, `"profile_time"`, `"status"`. It does **not** emit a `"sensors"` dictionary on shot history datapoints (detailed hardware channels live in `shot_debug_manager.py`).
- **MeticAI (`packages/core/src/routes/shotsRead.ts`):**
  Reads `pt.sensors?.external_1 ?? 0` for the optional historical `temperature` array.
- **Contract Doc Drift (`Docs/MeticulousProtocolContract.md` §4.3):**
  Currently documents `"sensors": {"p", "t_ext_1", "t_bar_up", "t_bar_md", "t_bar_mu", "t_bar_down", "t_tube", "w_stat"}`—keys that match neither `shot_manager.py` nor `MeticulousPayload.swift` (`external_1`, `bar_up`, etc.) nor `shotsRead.ts` (`sensors.external_1`).

#### Proposed Fix
Update `Docs/MeticulousProtocolContract.md` §4.3 to distinguish the canonical `shot_manager.py` fields from the optional extended `sensors` (`external_1`, `bar_up`, etc.) and `shot.temperature` fields emitted by LeverPilot (noting `shotsRead.ts` reads `sensors.external_1`).

---

### INV-06: Socket.IO Live Telemetry & `"sensors"` Event Schema

#### Root Cause Analysis
- **MeticAI (`useMachineTelemetry.ts` & `shotTelemetryRecorder.ts`):**
  - Live shot charting buffers samples **only** when `extracting == true` in `42["status", ...]`.
  - `onTemperatures` subscribes to `42["sensors", ...]` expecting `t_bar_down` (brew head) and `t_bar_up` (boiler), not `{p, f, w, t, g}` (which belong inside `status.sensors`).
- **LeverPilot Actual (`MeticulousServer.swift`):**
  Alternates every 2.5s between static idle `MeticulousStatusData()` (`extracting: false`, `time: 0`, `profileTime: 0`) and `42["sensors", {"p":0,"f":0,"w":0,"t":93,"g":0}]`.

#### Proposed Fix
Either explicitly declare live Socket.IO extraction streaming out-of-scope in `Docs/MeticulousProtocolContract.md` §1.1/§2.4, or wire active pull state (`extracting: true`, monotonic `profile_time`, live `sensors: {p,f,w,t,g}`) into `42["status", ...]` and emit `Temperatures` (`t_bar_down`, `t_bar_up`, etc.) on `42["sensors", ...]`.

---

### INV-07: Negative Zero (`-0`) Serialization in `Double.sanitizedTelemetry`

#### Root Cause Analysis
`MeticulousPayload.swift` `sanitizedTelemetry` rounds small negative scale noise (e.g. `-0.04`) to IEEE 754 `-0.0`, serializing as `"flow": -0, "gravimetric_flow": -0` in the `Slinky` capture.

#### Proposed Fix
    public nonisolated var sanitizedTelemetry: Double {
        if self.isNaN || self.isInfinite { return 0.0 }
        let rounded = (self * 10.0).rounded() / 10.0
        return rounded == 0.0 ? 0.0 : rounded
    }
