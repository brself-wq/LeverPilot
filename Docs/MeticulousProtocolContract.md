# LeverPilot — Meticulous Protocol Contract Specification (v0.3)

## 1. Architectural Philosophy & Scope
LeverPilot is an Open Espresso Profile Format (OEPF) guidance cockpit for manual lever espresso machines (e.g. Flair 58). It emulates a Meticulous espresso machine on TCP port 8080 to support external ecosystem tools (Beanconqueror, Metic, MeticAI).

### 1.1 Operating Posture
- Observability & Guidance Only: LeverPilot is a human-in-the-loop brewing platform. It possesses no motor actuators, internal heating boilers, or motorized valves.
- Read-Only Data Integrity: Telemetry and profile data served to external clients must be faithful to the OEPF standard and client schema expectations.
- "Do No Harm" Action Policy: Actuator endpoints or physical machine control requests must acknowledge gracefully (200 OK) without erroring or attempting invalid hardware operations.
- Deprioritized Live Streaming: Real-time 20 Hz external telemetry streaming is deferred. External client engagement focuses on profile lifecycle, historical shot analysis, and lightweight connection heartbeats.

---

## 2. Transport Layer (Engine.IO v4 & Socket.IO)

- Transport Mode: HTTP Long-Polling (transport=polling). WebSocket upgrades are disabled (upgrades: []).
- Base Route: /socket.io/

### 2.1 Handshake (GET /socket.io/?EIO=4&transport=polling&...)
Returns an Engine.IO v4 open packet (0):

    HTTP/1.1 200 OK
    Content-Type: text/plain; charset=UTF-8

    0{"sid":"<SESSION_UUID>","upgrades":[],"pingInterval":10000,"pingTimeout":5000}

### 2.2 Namespace Connection (POST /socket.io/?EIO=4&transport=polling&sid=<SESSION_UUID>)
- Inbound body: 40
- Response: 200 OK (acknowledging connection to /).

### 2.3 Keep-Alive Heartbeat
- Every pingInterval (10,000 ms), LeverPilot delivers packet 2 (Ping).
- Client returns packet 3 (Pong) via POST. LeverPilot responds 200 OK.
- If client sends packet 2 (Ping), LeverPilot immediately returns packet 3 (Pong).

### 2.4 State Broadcast (42["status", ...])
When polled during idle or standby, LeverPilot emits:

    42["status",{"name":"Ready","state":"idle","extracting":false,"time":0.0,"profile_time":0.0,"sensors":{"p":0.0,"f":0.0,"w":0.0,"t":93.0,"g":0.0}}]

---

## 3. Profile Lifecycle Endpoints

### 3.1 GET /api/v1/profile/last
Returns the active recipe, or the recipe used for the most recent .shotlog.
- Response: 200 OK
- Body: Complete OEPF Profile JSON (id, name, author, temperature, stages).

### 3.2 GET /api/v1/profile/get/:id
Returns a specific profile by UUID.
- Response: 200 OK if found, 404 Not Found if missing.
- Body: Complete OEPF Profile JSON.

### 3.3 GET /api/v1/profile/list
Returns available profiles.
- Query Parameter full=true: Returns an array of full profile JSON objects.
- Query Parameter full=false (or omitted): Returns an array of metadata descriptors (id, name, author, temperature).
- Response: 200 OK

### 3.4 GET or POST /api/v1/profile/load/:id
Selects and arms the profile as the active recipe for subsequent lever pulls.
- Response: 200 OK {"success": true, "id": ":id"}

---

## 4. Shot History Endpoints (/api/v1/history)

MeticulousServer accepts both GET and POST methods on /api/v1/history. It strictly separates Summary Listing from Detail Telemetry to protect client memory and parser performance.

### 4.1 Summary Listing Mode (Lightweight)
Triggered when browsing or synchronizing historical shot logs without rendering deep curves.
- Triggers:
    1. GET /api/v1/history?dump_data=false (Beanconqueror default listing)
    2. GET /api/v1/history (without explicit ids[] and without dump_data=true)
    3. POST /api/v1/history with empty body {} or pagination filter { "limit": 20 }
- Default Limit: 20 records (prevents multi-megabyte payloads over WiFi).
- Payload Shape: Array of metadata objects, telemetry data array is strictly omitted:

    [
      {
        "id": "7f8b9a10-2345-4a6b-8c9d-0123456789ab",
        "profile_id": "e4b6d370-13f8-4e89-8d7b-4d4b1a13b520",
        "profile_name": "Standard Lever 1:2.5",
        "date": "2026-03-31T08:15:30.000Z",
        "duration": 32.4,
        "weight": 36.2,
        "status": "extracted",
        "peak_pressure": 8.4,
        "peak_flow": 2.6
      }
    ]

### 4.2 Detail Telemetry Mode (Deep Graph Data)
Triggered when a client inspects a specific shot or opens the analysis chart.
- Triggers:
    1. GET /api/v1/history/:id
    2. GET /api/v1/history?dump_data=true (Beanconqueror curve import)
    3. GET /api/v1/history?ids[]=<UUID>
    4. POST /api/v1/history with body ["<UUID>"] or {"ids": ["<UUID>"]}
- Payload Shape: Array of full shot objects including time-series samples:

    [
      {
        "id": "7f8b9a10-2345-4a6b-8c9d-0123456789ab",
        "profile_id": "e4b6d370-13f8-4e89-8d7b-4d4b1a13b520",
        "profile_name": "Standard Lever 1:2.5",
        "date": "2026-03-31T08:15:30.000Z",
        "duration": 32.4,
        "weight": 36.2,
        "status": "extracted",
        "telemetry": [
          {
            "time": 0.0,
            "p": 0.0,
            "f": 0.0,
            "w": 0.0,
            "t": 93.0,
            "stageIndex": 0,
            "stage": "Pre-infusion"
          },
          {
            "time": 0.5,
            "p": 2.1,
            "f": 0.4,
            "w": 0.2,
            "t": 93.0,
            "stageIndex": 0,
            "stage": "Pre-infusion"
          }
        ]
      }
    ]

### 4.3 History Invariants
1. Terminal Status: Historical records must never report status: "extracting". Status must resolve to "extracted" (normal exit condition reached) or "aborted" (cut off early by barista).
2. Stage Consistency: stageIndex must be an integer (0, 1, 2, ...) mapping to the stage sequence in the associated profile. stage must match the profile stage name. Unguided shots use stageIndex: 0 and stage: "Manual Extraction".
3. Stream Accumulation: Large detail payloads must be buffered and dispatched with an accurate Content-Length header.

---

## 5. Machine & Action Contract

### 5.1 GET /api/v1/machine
Provides identity and virtualized capabilities.
- Response: 200 OK

    {
      "name": "LeverPilot (Flair 58)",
      "serial": "LP-F58-0001",
      "firmware": "0.3.0-leverpilot",
      "model": "manual_lever",
      "capabilities": {
        "motor": false,
        "boiler": false,
        "scale": true,
        "pressure_transducer": true
      }
    }

### 5.2 POST /api/v1/action/:actionName
Graceful actuator handling ("Do No Harm"):
- tare: Issues tare to connected BLE scale -> 200 OK {"success": true}.
- start: Arms LeverPilot HUD for live extraction -> 200 OK {"success": true}.
- stop / abort: Concludes current live extraction -> 200 OK {"success": true}.
- preheat, purge, home: Safe no-op -> 200 OK {"success": true, "message": "manual_lever"}.
