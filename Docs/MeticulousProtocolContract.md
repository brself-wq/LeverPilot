# LeverPilot — Meticulous Protocol Contract Specification (v0.4)

Canonical contract derived from `MeticulousHome/meticulous-backend` (`stable`: `crates/backend/src/api/*`, `crates/history/src/search.rs`, `bindings/socketio.d.ts`) and empirically verified against the live Docker emulation oracle (`probe-contract.py`: 36/36 pass).

---

## 1. First Principles, Scope & Compliance Boundary

LeverPilot is an Open Espresso Profile Format (OEPF) guidance cockpit for BLE-instrumented manual lever espresso (Flair 58 / 59). It emulates a Meticulous espresso machine on TCP port 8080 strictly to allow ecosystem tools (Metic/MeticAI, Beanconqueror, `meticulous-web-ui`) to perform **forensic shot and profile analysis** against LeverPilot's shot archive.

### 1.1 Architectural Posture
- **Guidance Cockpit, Not a Machine Clone:** LeverPilot is *not* an alternative realtime Meticulous streaming engine. Its core value lives in its own live BLE HUD and `.shotlog` flight recorder.
- **Read-Only Archive ("Do No Harm"):** LeverPilot possesses no motor actuators, boilers, or motorized valves. Mutating/actuating endpoints are stubbed cleanly without altering archive state or attempting hardware actions.
- **Strict Parity Where Forensic Analysis Depends On It:** Read-only history queries, telemetry schemas, profile catalog/load semantics, and HTTP error codes (`400`, `404`, `405`, `422`) MUST match `meticulous-backend` so external clients' parsing and fallback state machines work identically to physical hardware.
- **Route-Matching Precedence:** Subpaths and exact routes MUST be evaluated before parent prefixes (e.g., `/api/v1/history/files/*` and `/api/v1/machine/*` MUST NOT be swallowed by `/api/v1/history` or `/api/v1/machine`).

### 1.2 Supported API Tiers
- **Tier 1 — Strict Forensic & Read Parity:** `/api/v1/history`, `/api/v1/history/last`, `/api/v1/history/current`, `/api/v1/history/stats`, `/api/v1/history/search`, `/api/v1/history/files/*`, `/api/v1/profile/list`, `/api/v1/profile/get/*`, `/api/v1/profile/last`, `/api/v1/profile/selected`, `/api/v1/profile/load*`, `/api/v1/machine`, `/api/v1/settings`, `/api/v1/settings/*`, Socket.IO polling handshake & idle status.
- **Tier 2 — Valid-JSON "Do No Harm" Read-Only Stubs:** `/api/v1/action/*` (valid actions `200`; unknown actions `400`), `/api/v1/history/rating/*` (valid quoted JSON), `POST /api/v1/settings` (no-op ack), `POST /api/v1/profile/save`, `GET|DELETE /api/v1/profile/delete/*`, `/api/v1/machine/backlight`, `/api/v1/machine/time`, `/api/v1/notifications`, `/api/v1/sounds`, `/api/v1/update`, `/api/v1/wifi`.
- **Tier 3 — Explicitly Out of Scope:** Live realtime extraction streaming over Socket.IO, hardware settings mutation validation (`partial_retraction` mm bounds, `nmcli` Wi-Fi, BlueZ GATT, `ssh_enabled`, `timezone_sync`), OTA firmware flashing, factory reset, manufacturing calibration, bug-report collection/upload, Pour Over history writes.

---

## 2. Transport Layer (Engine.IO v4 & Socket.IO)

- **Reference Oracle Behavior:** `upgrades: ["websocket"]`, `pingInterval: 10000`, `pingTimeout: 60000`, `maxPayload: 100000`.
- **LeverPilot Polling-Only Boundary:** LeverPilot intentionally implements HTTP Long-Polling only (`transport=polling`) without RFC 6455 WebSocket upgrades. It MUST advertise `upgrades: []` so clients stay cleanly on polling. `pingTimeout: 60000` is recommended for mobile resilience (`pingInterval: 10000` or `20000`).
- **Base Route:** `/socket.io/`

### 2.1 Handshake (`GET /socket.io/?EIO=4&transport=polling&...`)
Returns an Engine.IO v4 open packet (`0`):

    HTTP/1.1 200 OK
    Content-Type: text/plain; charset=UTF-8

    0{"sid":"<SESSION_ID>","upgrades":[],"pingInterval":10000,"pingTimeout":60000,"maxPayload":100000}

### 2.2 Namespace Connection (`POST /socket.io/?EIO=4&transport=polling&sid=<SESSION_ID>`)
- Inbound body: `40`
- Response: `200 OK` (`ok`), followed by `40{"sid":"<SESSION_ID>"}` on initial poll.

### 2.3 Keep-Alive Heartbeat
- Server periodically emits packet `2` (Ping) on a poll response; client replies with packet `3` (Pong) via `POST` (`200 OK`).
- If client sends packet `2` (Ping), server immediately returns packet `3` (Pong).

### 2.4 State & Sensor Broadcasts (`bindings/socketio.d.ts`)
LeverPilot emits lightweight idle/armed-profile broadcasts for connection stability (live extraction streaming is Tier 3 out-of-scope).

**`42["status", StatusPayload]`**

    42["status",{
      "name": "Idle",
      "profile": "Slinky",
      "loaded_profile": "Slinky",
      "id": "profile-uuid",
      "state": "idle",
      "extracting": false,
      "time": 0,
      "profile_time": 0,
      "setpoints": {
        "active": null
      },
      "sensors": {
        "p": 0.0,
        "f": 0.0,
        "w": 0.0,
        "t": 93.0,
        "g": 0.0
      }
    }]

- `state`: `"idle" | "purge" | "home" | "brewing"`
- `setpoints`: `StatusSetpoints` (`{"active": "pressure" | "flow" | "piston" | "power" | "temperature" | null, ...}`).

**`42["sensors", SensorsPayload]`**
Uses the **short** `SensorsPayload` keys from `bindings/socketio.d.ts` (distinct from `StatusSensors` `{p,f,w,t,g}` and historical datapoint `sensors` long keys in §4.4):
`t_ext_1`, `t_ext_2`, `t_bar_up`, `t_bar_mu`, `t_bar_md`, `t_bar_down`, `t_tube`, `t_motor_temp`, `lam_temp`, `p`, `a_0`, `a_1`, `a_2`, `a_3`, `m_pos`, `m_spd`, `m_pwr`, `m_cur`, `bh_pwr`, `bh_cur`, `w_stat`, `motor_temp`, `weight_pred`, `weight_kalman`, `weight_pred_kalman`.

---

## 3. Profile Lifecycle Endpoints (`api/profiles.rs`)

### 3.1 `GET /api/v1/profile/list`
- **Default (`full` omitted or `false`):** Returns JSON array of lightweight descriptors with `"stages"` omitted; excludes any profile where `"manual": true`.
- **`?full=true` (case-insensitive):** Returns JSON array of full OEPF profile objects including `"stages"`.
- **Response:** `200 OK`

### 3.2 `GET /api/v1/profile/last`
- **Available:** `200 OK` `{"load_time": <epoch_ms_or_float_sec>, "profile": <OEPF_Profile>}` (optionally includes `Last-Modified` header).
- **None Available:** `204 No Content` (empty body; NOT `404`).

### 3.3 `GET /api/v1/profile/selected`
- **Available:** `200 OK` (Profile JSON).
- **None Available:** `204 No Content` (empty body; NOT `404`).

### 3.4 `GET /api/v1/profile/get/:id`
- **Found:** `200 OK` (full OEPF Profile JSON).
- **Missing:** `404 Not Found` `{"status": "error", "error": "profile not found", "id": ":id"}`.

### 3.5 Profile Load Method Split
- **`GET /api/v1/profile/load/:id`** (arm saved profile by UUID):
  - `200 OK` `{"name": "<name>", "id": "<id>"}` if found
  - `404 Not Found` if missing
  - **`POST /api/v1/profile/load/:id` MUST return `405 Method Not Allowed`.**
- **`POST /api/v1/profile/load`** (inline profile JSON body — Tier 2 read-only ack / `400` on invalid JSON):
  - **`GET /api/v1/profile/load` MUST return `405 Method Not Allowed`.**

### 3.6 `GET /api/v1/profile/defaults` & Tier 2 Write Stubs
- `GET /api/v1/profile/defaults`: `200 OK` `{"default": [...], "community": [...]}`
- `POST /api/v1/profile/save`: Tier 2 stub `200 OK` `{"change_id": "<uuid>"}`
- `GET` or `DELETE /api/v1/profile/delete/:id`: Tier 2 stub `200 OK` `{"status": "ok"}`

---

## 4. Shot History & Telemetry Endpoints (`api/history.rs`, `crates/history/src/search.rs`)

### 4.1 Search Parameters (`GET /api/v1/history` & `POST /api/v1/history`)

| Parameter | Type | Default | Semantics & Validation |
|---|---|---|---|
| `query` | `String \| null` | `null` | Case-insensitive match on profile name / shot ID |
| `ids` | `Array<String \| Int>` | `[]` | Mixed shot UUIDs, profile IDs, or integer `db_key`s |
| `start_date` | `Float \| null` | `null` | Unix epoch seconds (`f64`). Non-numeric strings (including `""`) MUST fail with `422` |
| `end_date` | `Float \| null` | `null` | Unix epoch seconds (`f64`). Non-numeric strings (including `""`) MUST fail with `422` |
| `order_by` | `Array<"date" \| "profile">` | `["date"]` | Unknown enum values fail with `422` |
| `sort` | `"asc" \| "desc"` | `"desc"` | Unknown values fail with `422` |
| `max_results` | `Int` | `20` | Values `<= 0` disable the cap and return all matches. Non-integers fail with `422` |
| `dump_data` | `Bool` | `true` | `false` forces `data: null` on every entry; `true` includes telemetry series |

*Unknown keys inside a valid `POST` JSON object are ignored.*

### 4.2 History Search Status & Error Matrix (`GET` & `POST /api/v1/history`)
- **`200 OK`:** Valid query returns `{"history": [...]}`.
- **`400 Bad Request`:** `POST` with empty body `""` or malformed JSON (`{"error": "Invalid JSON", ...}`).
- **`422 Unprocessable Entity`:**
  - `POST` with valid JSON that is not a JSON object (e.g., `[]`, `"abc"`, `123`).
  - `POST` or `GET` failing `SearchParams` type/enum validation (e.g., `start_date: ""`, `end_date: ""`, `sort: "sideways"`, `max_results: "many"`).
  - *(Critical: MeticAI's `historyStore.ts` sends `start_date: ""`, `end_date: ""`, `dump_data: false` on `POST /api/v1/history` and relies on `422` to trigger its `GET /api/v1/history` fallback.)*

### 4.3 Top-Level History Entry Schema

    {
      "id": "7f8a3c82-3d82-47be-aa0c-3ba70c73a787",
      "db_key": 1,
      "time": 1795210951.762124,
      "file": "7f8a3c82-3d82-47be-aa0c-3ba70c73a787.json",
      "name": "Slinky",
      "push_to_brew_time": 0,
      "profile": { ... },
      "data": [ ... ]
    }

**Invariants:**
- `time`: Unix epoch seconds (`Double`).
- `file`: Non-empty string (`"<id>.json"` or `"<YYYY-MM-DD>/<file>"`).
- `dump_data == false`: `"data"` MUST serialize explicitly as JSON `null` (`encodeNil(forKey: .data)`), never omitted.
- `dump_data == true`: `"data"` is an array of monotonic `HistoryDataPoint` objects.
- *LeverPilot Summary Extensions (optional extra keys):* LeverPilot may include `duration`, `weight`, `final_weight`, `temperature`, and `status` on history entries for lightweight summary consumers.

### 4.4 Telemetry Data Point Schema (`data[]`)

    {
      "time": 10151,
      "profile_time": 10151,
      "status": "Ramp & Extract",
      "shot": {
        "pressure": 3.2,
        "flow": 0.7,
        "weight": 1.8,
        "gravimetric_flow": 0.7,
        "setpoints": {
          "active": "pressure",
          "pressure": 9.0
        }
      },
      "sensors": {
        "external_1": 90.0,
        "external_2": 90.0,
        "bar_up": 90.0,
        "bar_mid_up": 90.0,
        "bar_mid_down": 90.0,
        "bar_down": 90.0,
        "tube": 90.0,
        "motor_temp": 30.0,
        "lam_temp": 33.0,
        "motor_position": 100.0,
        "motor_speed": 0.0,
        "motor_power": 0.0,
        "motor_current": 0.0,
        "bandheater_power": 0.0,
        "bandheater_current": 0.0,
        "pressure_sensor": 3.2,
        "adc_0": 0.0,
        "adc_1": 0.0,
        "adc_2": 0.0,
        "adc_3": 0.0,
        "water_status": true,
        "motor_thermistor": 0.0,
        "weight_prediction": 0.0,
        "kalman_weight": 0.0,
        "predicted_kalman_weight": 0.0
      }
    }

**Invariants:**
- **Timebase (`time` & `profile_time`):** Integer milliseconds relative to shot start (`t_0 = 0`), monotonically non-decreasing across all stages (`INV-01`). `profile_time` freezes only while `status.lowercased() == "retracting"`, while `time` continues monotonically.
- **`shot.setpoints`:** Uses `{"active": "pressure" | "flow" | ... | null}` matching `StatusSetpoints` (`{"active": null}` when no stage controller target is active, e.g. outside profile stages or before first knot).
- **Numeric Safety (`INV-07`):** All serialized floats MUST be finite (no `NaN`, `Infinity`, or `-Infinity`); LeverPilot clamps `-0.0` to `0.0`.
- **Extended `sensors`:** Uses long hardware key names (notably `"pressure_sensor"`, not `"preassure_sensor"`, and `"external_1"` read by MeticAI `shotsRead.ts` for temperature traces).

### 4.5 Secondary History & Shot File Endpoints
- **`GET /api/v1/history/last`:** `200 OK` single `HistoryEntry` (with full `data`), or `200 OK` `null` when empty.
- **`GET /api/v1/history/current`:** `200 OK` `null` (idle / read-only archive).
- **`GET /api/v1/history/stats`:** `200 OK` `{"totalSavedShots": Int, "byProfile": [{"name": Str, "count": Int, "profileVersions": Int}]}`.
- **`GET /api/v1/history/search`:** `200 OK` `{"profiles": [...]}` or matching entries for `query` param.
- **`GET /api/v1/history/files/<path>`:**
  - Must be matched *before* `/api/v1/history`.
  - Resolves `<path>` against shot records (`entry.file`, `<id>.json`, or `<id>`); returns `200 OK` (`Content-Type: application/json`) with the **single `HistoryEntry` object** (`"id"` root, NOT `{"history": [...]}`).
  - Missing file: `404 Not Found` `{"status": "error", "error": "history entry not found", "path": "<path>"}`.
  - Path traversal (`..`): `403 Forbidden`.
- **`GET /api/v1/history/rating/:shotId`:** Tier 2 stub `200 OK` returning **valid JSON** `{"shot_id": "<shotId>", "rating": null}` (string ID MUST be quoted).
- **`POST /api/v1/history/rating/:shotId`:** Tier 2 stub `200 OK` `{"status": "ok", "shot_id": "<shotId>", "rating": null}` (or `400`/`404` if invalid/missing).

---

## 5. Machine, Settings & Action Contracts

### 5.1 `GET /api/v1/machine` (`api/machine.rs`)
Exact path match `/api/v1/machine` (MUST NOT shadow `/api/v1/machine/backlight` or `/api/v1/machine/time`).
- **Response:** `200 OK`
- **Oracle Keys:** `name`, `hostname`, `firmware`, `serial`, `color`, `batch_number`, `build_date`, `tare_behavior_supported`, `pour_over_profiles_supported`, `pour_over_profile_schema_version`, `mainVoltage`, `software_version`, `image_build_channel`, `image_version`, `manufacturing`, `upgrade_first_boot`, `version_history`, `repository_info`.

### 5.2 `GET /api/v1/settings` & `GET /api/v1/settings/:name` (`api/settings.rs`)
- **`GET /api/v1/settings`:** Exact/base route returns `200 OK` with full settings JSON object (MUST include boolean `auto_start_shot`).
- **`GET /api/v1/settings/:name`:** Returns `200 OK` `{"<name>": <value>}` if key exists; `404 Not Found` `{"status": "error", "error": "setting not found", "setting": "<name>"}` if absent.
- **`POST /api/v1/settings`:** Tier 2 read-only `"Do No Harm"` stub (no hardware settings mutation).

### 5.3 `GET` or `POST /api/v1/action/:actionName` (`api/action.rs`)
- **Valid `allowed_actions`:** `reset`, `abort`, `start`, `stop`, `tare`, `scale_master_calibration`, `preheat`, `continue`, `finish`, `home`, `purge`.
  - Under LeverPilot's `"Do No Harm"` posture: `abort` returns empty `200 OK`; all other valid actions return `200 OK` `{"action": ":actionName", "status": "ok"}`.
- **Unknown Action:** MUST return `400 Bad Request` `{"status": "error", "action": ":actionName", "allowed_actions": [...]}`.

---

## 6. Verification Layers

1. **`MeticulousProtocolHarness/scripts/probe-contract.py` (CLI Smoke Probe):** Fast (<150 ms), neutral-client verification of HTTP routes, schemas, and `400`/`404`/`405`/`422` error matrices against both the Docker Oracle and LeverPilot.
2. **`MeticulousProtocolHarness` (SwiftUI Rig):** Full client-persona diagnostic runner (`MeticPersona`, `BeanconquerorPersona`) with per-step latency and payload diagnostics.
3. **LeverPilot `XCTest` Suite:** In-process unit verification of `ShotRecord+Meticulous`, `MeticulousPayload` encoding (`setpoints.active`, `"pressure_sensor"`, `"data": null`, `INV-01`, `INV-07`), `SearchParams` validation, and `MeticulousServer` route precedence.
