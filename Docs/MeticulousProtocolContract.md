# LeverPilot — Meticulous Protocol Contract Specification (v0.3)

Derived directly from the canonical reference implementation (MeticulousHome/meticulous-backend).

## 1. Architectural Philosophy & Scope
LeverPilot is an Open Espresso Profile Format (OEPF) guidance cockpit for manual lever espresso machines (Flair 58). It emulates a Meticulous espresso machine on TCP port 8080 to support ecosystem tools (Beanconqueror, Metic, MeticAI).

### 1.1 Operating Posture
- Observability & Guidance Only: LeverPilot is a human-in-the-loop manual brewing platform. It possesses no motor actuators, heating boilers, or motorized valves.
- Canonical Data Integrity: Telemetry and profile data served to external clients strictly mirror the reference backend's schema (database_models.py, shot_manager.py, shot_database.py).
- "Do No Harm" Action Policy: Machine control endpoints acknowledge gracefully (200 OK) without attempting invalid hardware operations.
- External Telemetry: Ground truth telemetry series is served historically through /api/v1/history. Socket.IO maintains connection stability and machine status.

---

## 2. Transport Layer (Engine.IO v4 & Socket.IO)

- Transport Mode: HTTP Long-Polling (transport=polling). WebSocket upgrades are disabled (upgrades: []).
- Base Route: /socket.io/

### 2.1 Handshake (GET /socket.io/?EIO=4&transport=polling&...)
Returns an Engine.IO v4 open packet (0) matching python-socketio defaults:

    HTTP/1.1 200 OK
    Content-Type: text/plain; charset=UTF-8

    0{"sid":"<SESSION_UUID>","upgrades":[],"pingInterval":25000,"pingTimeout":20000,"maxPayload":1000000}

### 2.2 Namespace Connection (POST /socket.io/?EIO=4&transport=polling&sid=<SESSION_UUID>)
- Inbound body: 40
- Response: 200 OK (acknowledging connection to / with 40{"sid":"..."} or ok).

### 2.3 Keep-Alive Heartbeat
- Every ~20 seconds, LeverPilot delivers packet 2 (Ping) on a poll request.
- Client returns packet 3 (Pong) via POST. LeverPilot responds 200 OK.
- If client sends packet 2 (Ping), LeverPilot immediately returns packet 3 (Pong).

### 2.4 State Broadcast (42["status", ...])
Schema matches tests/contracts/socketio_payloads.json:

    42["status",{
      "name": "Slinky",
      "profile": "Slinky",
      "loaded_profile": "Slinky",
      "id": "profile-uuid",
      "state": "idle",
      "extracting": false,
      "time": 0,
      "profile_time": 0,
      "setpoints": {
        "pressure": 0.0,
        "flow": 0.0,
        "temperature": 93.0
      },
      "sensors": {
        "p": 0.0,
        "f": 0.0,
        "w": 0.0,
        "t": 93.0,
        "g": 0.0
      }
    }]

---

## 3. Profile Lifecycle Endpoints

### 3.1 GET /api/v1/profile/list
Returns all available profiles.
- Default Behavior: Returns an array of full OEPF Profile JSON objects (including stages).
- Query Parameter full=false or summary=true: Returns lightweight metadata descriptors (id, name, author, temperature).
- Response: 200 OK

### 3.2 GET /api/v1/profile/last
Returns the active/armed recipe, or the recipe used for the most recent shot.
- Response: 200 OK
- Body: {"load_time": <epoch_ms>, "profile": <OEPF_Profile>}

### 3.3 GET /api/v1/profile/selected
Returns the currently selected profile.
- Response: 200 OK (Profile JSON)

### 3.4 GET /api/v1/profile/get/:id
Returns a specific profile by UUID.
- Response: 200 OK if found, 404 Not Found if missing.

### 3.5 GET or POST /api/v1/profile/load/:id
Arms the profile as the active recipe for subsequent lever pulls.
- Response: 200 OK {"name": "<name>", "id": "<id>"} if found, 404 Not Found if missing.

---
## 4. Shot History Endpoints (/api/v1/history)

Matches SearchParams and search_history from shot_database.py and HistoryHandler from api/history.py. Both GET and POST are supported.

### 4.1 Search Parameters
- query: String (fuzzy search on profile name and stage name via FTS)
- ids: Array of String UUIDs or Integer DB keys (mixed types allowed; matches db_key, shot uuid, or profile id)
- start_date / end_date: Float Unix timestamp (seconds)
- order_by: ["date"] or ["profile"]
- sort: "desc" or "asc"
- max_results: Integer (default: 20; values <= 0 disable the limit and return all matching entries)
- dump_data: Boolean (default: true)
- Error Handling: Malformed JSON returns 400 Bad Request; schema validation errors return 422 Unprocessable Entity.

### 4.2 Top-Level History Entry Schema
Matches shot_database.py search_history:

    {
      "id": "15EC7617-A893-4B56-90ED-3ED88D8667BB",
      "db_key": 1,
      "time": 1730198010.0,
      "file": "15EC7617-A893-4B56-90ED-3ED88D8667BB.json",
      "name": "Slinky",
      "push_to_brew_time": 0,
      "profile": {
        "id": "prof-uuid",
        "name": "Slinky",
        "author": "Barista",
        "author_id": "local",
        "temperature": 88,
        "final_weight": 36,
        "stages": [ ... ]
      },
      "data": [ ... ]
    }

Invariants:
- time: Unix epoch seconds (Float).
- dump_data == false: data MUST be null (clients requiring telemetry series must request dump_data == true).
- dump_data == true: data is populated with monotonic time-series points.

### 4.3 Telemetry Data Point Schema (data)
Canonical core fields match formated_data from shot_manager.py; extended sensors fields match shot_debug_manager.py / MeticAI shotsRead.ts (sensors.external_1):

    {
      "time": 10151,
      "profile_time": 10151,
      "status": "Ramp & Extract",
      "shot": {
        "pressure": 3.2,
        "flow": 0.7,
        "weight": 1.8,
        "temperature": 90.0,
        "gravimetric_flow": 0.7,
        "setpoints": {
          "pressure": 0.0,
          "flow": 1.0,
          "temperature": 90.0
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
        "valve": 90.0,
        "motor_position": 100.0,
        "motor_speed": 0.0,
        "motor_power": 0.0,
        "motor_current": 0.0,
        "bandheater_power": 0.0,
        "preassure_sensor": 3.2,
        "adc_0": 0.0,
        "adc_1": 0.0,
        "adc_2": 0.0,
        "adc_3": 0.0,
        "water_status": true
      }
    }

Invariants:
- Timebase (time & profile_time): Both are integer milliseconds relative to shot start (t_0 = 0) and MUST be monotonically non-decreasing across all extraction stages (never reset per stage). profile_time pauses only during status == "retracting", while time continues monotonically.
- status: Must match the active profile stage.name (or "retracting" / "heating" / "extracting" when outside profile stages).
- Numeric safety: All floating-point fields must be finite (no NaN, Infinity, or -0).
---

## 5. Machine & Action Contract

### 5.1 GET /api/v1/machine
Matches get_machine_info() from api/machine.py.
- Response: 200 OK
- Keys: name, hostname, firmware, serial, color, batch_number, build_date, tare_behavior_supported, mainVoltage, state, status, manufacturing, version_history, repository_info.

### 5.2 POST /api/v1/action/:actionName
Matches api/action.py ExecuteActionHandler ("Do No Harm"):
- Acknowledges with 200 OK: {"status": "ok", "success": true, "action": ":actionName", "message": "manual_lever"}.
