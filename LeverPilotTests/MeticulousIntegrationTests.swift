//
//  MeticulousIntegrationTests.swift
//  LeverPilotTests
//

import XCTest
import MeticulousProfile
@testable import LeverPilot

final class MeticulousIntegrationTests: XCTestCase {
    
    private let testPort: UInt16 = 8089
    
    // MARK: - 1. Telemetry Math & Sanitization Invariants
    
    func test_sanitizedTelemetry_clampsNonFiniteNumbersToZero() {
        let nanValue = Double.nan
        let posInf = Double.infinity
        let negInf = -Double.infinity
        
        XCTAssertEqual(nanValue.sanitizedTelemetry, 0.0, "NaN must sanitize to 0.0")
        XCTAssertEqual(posInf.sanitizedTelemetry, 0.0, "+Infinity must sanitize to 0.0")
        XCTAssertEqual(negInf.sanitizedTelemetry, 0.0, "-Infinity must sanitize to 0.0")
    }
    
    func test_sanitizedTelemetry_roundsToTenthsPrecision() {
        let rawPressure = 9.2458
        let rawFlow = 2.189
        
        XCTAssertEqual(rawPressure.sanitizedTelemetry, 9.2)
        XCTAssertEqual(rawFlow.sanitizedTelemetry, 2.2)
    }
    
    // MARK: - 2. DTO Contract Conformance
    
    func test_deviceInfo_encodesCanonicalContractKeys() throws {
        let info = MeticulousDeviceInfo()
        let data = try JSONEncoder().encode(info)
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        
        XCTAssertEqual(json["serial"] as? String, "LP-FLAIR-58")
        XCTAssertEqual(json["firmware"] as? String, "2.0.0")
        XCTAssertEqual(json["state"] as? String, "idle")
        XCTAssertEqual(json["status"] as? String, "ready")
        XCTAssertEqual(json["mainVoltage"] as? Int, 120)
        XCTAssertEqual(json["tare_behavior_supported"] as? Bool, true)
        XCTAssertEqual(json["batch_number"] as? String, "LP-PROD-01")
    }
    
    func test_settings_encodesAllRequiredCompanionKeys() throws {
        let settings = MeticulousSettings()
        let data = try JSONEncoder().encode(settings)
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        
        XCTAssertEqual(json["auto_start_shot"] as? Bool, true)
        XCTAssertEqual(json["disallow_firmware_flashing"] as? Bool, true)
        XCTAssertEqual(json["tare_behavior"] as? String, "before_retraction")
        XCTAssertEqual(json["debug_shot_data_retention_days"] as? Int, 30)
        XCTAssertEqual(json["idle_screen"] as? String, "blank")
    }
    
    func test_dataPointSensors_encodesCompleteSyntheticDictionary() throws {
        let sensors = MeticulousDataPointSensors(temperature: 93.0, pressure: 6.2)
        let data = try JSONEncoder().encode(sensors)
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        
        XCTAssertEqual(json["external_1"] as? Double, 93.0)
        XCTAssertEqual(json["bar_up"] as? Double, 93.0)
        XCTAssertEqual(json["bar_mid_up"] as? Double, 93.0)
        XCTAssertEqual(json["bar_mid_down"] as? Double, 93.0)
        XCTAssertEqual(json["bar_down"] as? Double, 93.0)
        XCTAssertEqual(json["preassure_sensor"] as? Double, 6.2)
        XCTAssertEqual(json["motor_position"] as? Double, 100.0)
        XCTAssertEqual(json["water_status"] as? Bool, true)
    }
    
    // MARK: - 3. ShotRecord Domain Transformation
    
    func test_toMeticulousListingEntry_omitsDataPayload_andGeneratesSequentialDbKey() {
        let record = makeFixtureShotRecord()
        let listing = record.toMeticulousListingEntry(dbKey: 42)
        
        XCTAssertEqual(listing.dbKey, 42)
        XCTAssertEqual(listing.id, record.id)
        XCTAssertNil(listing.data, "GET listing entry MUST have data: nil")
        XCTAssertTrue(listing.name.contains("Morning Pull"))
    }
    
    func test_toMeticulousHistoryEntry_populatesTelemetryWithSyntheticSensors() {
        let record = makeFixtureShotRecord()
        let entry = record.toMeticulousHistoryEntry(dbKey: 1)
        
        XCTAssertEqual(entry.dbKey, 1)
        let dataPoints = try? XCTUnwrap(entry.data)
        XCTAssertEqual(dataPoints?.count, 2)
        
        let p0 = dataPoints?[0]
        XCTAssertEqual(p0?.time, 0)
        XCTAssertEqual(p0?.shot.pressure, 2.0)
        XCTAssertEqual(p0?.shot.flow, 1.0)
        XCTAssertEqual(p0?.shot.gravimetricFlow, 1.0)
        XCTAssertEqual(p0?.sensors.preassureSensor, 2.0)
        XCTAssertEqual(p0?.sensors.waterStatus, true)
        
        let p1 = dataPoints?[1]
        XCTAssertEqual(p1?.time, 5000, "5.0s timestamp must convert to 5000ms integer")
        XCTAssertEqual(p1?.shot.pressure, 9.0)
        XCTAssertEqual(p1?.shot.weight, 38.2)
    }
    
    // MARK: - 4. MeticulousServer Loopback Integration Suite
    
    func test_serverLoopback_verifiesCoreRoutes() async throws {
        let server = MeticulousServer.shared
        
        let testProfile = Profile(
            name: "Server Test Profile",
            id: "server-prof-1",
            author: "Tester",
            authorId: "local",
            temperature: 92.5,
            finalWeight: 38.0,
            stages: []
        )
        
        // 1. Configure and start server on isolated test port
        await server.configure(
            port: Int(testPort),
            isEnabled: true,
            isTraceLoggingEnabled: false,
            profileProvider: { [testProfile] },
            shotProvider: { [] }
        )
        
        // Allow brief loopback listener bind
        try await Task.sleep(nanoseconds: 150_000_000)
        
        defer {
            Task { await server.stop() }
        }
        
        // 2. Test GET /api/v1/machine
        let machineData = try await httpGet(path: "/api/v1/machine")
        let machineJson = try XCTUnwrap(JSONSerialization.jsonObject(with: machineData) as? [String: Any])
        XCTAssertEqual(machineJson["serial"] as? String, "LP-FLAIR-58")
        XCTAssertEqual(machineJson["state"] as? String, "idle")
        
        // 3. Test GET /api/v1/settings
        let settingsData = try await httpGet(path: "/api/v1/settings")
        let settingsJson = try XCTUnwrap(JSONSerialization.jsonObject(with: settingsData) as? [String: Any])
        XCTAssertEqual(settingsJson["auto_start_shot"] as? Bool, true)
        
        // 4. Test GET /api/v1/profile/list
        let profileListData = try await httpGet(path: "/api/v1/profile/list")
        let profileList = try XCTUnwrap(JSONSerialization.jsonObject(with: profileListData) as? [[String: Any]])
        XCTAssertFalse(profileList.isEmpty)
        XCTAssertEqual(profileList.first?["name"] as? String, "Server Test Profile")
        
        // 5. Test GET /api/v1/profile/last
        let lastProfileData = try await httpGet(path: "/api/v1/profile/last")
        let lastProfileJson = try XCTUnwrap(JSONSerialization.jsonObject(with: lastProfileData) as? [String: Any])
        XCTAssertNotNil(lastProfileJson["load_time"])
        let embeddedProfile = try XCTUnwrap(lastProfileJson["profile"] as? [String: Any])
        XCTAssertEqual(embeddedProfile["name"] as? String, "Server Test Profile")
        
        // 6. Test Safe No-Op Stubs
        let actionData = try await httpGet(path: "/api/v1/action/start")
        let actionJson = try XCTUnwrap(JSONSerialization.jsonObject(with: actionData) as? [String: Any])
        XCTAssertEqual(actionJson["status"] as? String, "ok")
    }
    
    // MARK: - Test Helpers
    
    private func httpGet(path: String) async throws -> Data {
        let url = URL(string: "http://127.0.0.1:\(testPort)\(path)")!
        var request = URLRequest(url: url)
        request.timeoutInterval = 2.0
        let (data, response) = try await URLSession.shared.data(for: request)
        let httpResponse = try XCTUnwrap(response as? HTTPURLResponse)
        XCTAssertEqual(httpResponse.statusCode, 200, "Route \(path) should respond with HTTP 200")
        return data
    }
    
    private func makeFixtureShotRecord() -> ShotRecord {
        ShotRecord(
            id: "fixture-shot-123",
            profileId: "profile-morning",
            profileName: "Morning Pull",
            finalWeight: 38.2,
            targetWeight: 36.0,
            brewTemperature: 93.0,
            samples: [
                ShotSample(timestamp: 0.0, pressure: 2.0, flow: 1.0, weight: 0.0),
                ShotSample(timestamp: 5.0, pressure: 9.0, flow: 2.0, weight: 38.2)
            ]
        )
    }
    
    // MARK: - History Route Invariant Tests (Slice 1 Red Tests)
    
    func test_server_history_get_dumpDataFalse_returnsLightweightListingWithoutTelemetry() async throws {
        let server = MeticulousServer.shared
        let record = makeFixtureShotRecord()
        
        await server.configure(
            port: Int(testPort),
            isEnabled: true,
            isTraceLoggingEnabled: false,
            shotProvider: { [record] }
        )
        try await Task.sleep(nanoseconds: 150_000_000)
        defer { Task { await server.stop() } }
        
        // Beanconqueror style sync: GET with dump_data=false
        let data = try await httpGet(path: "/api/v1/history?dump_data=false")
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        let historyArray = try XCTUnwrap(json["history"] as? [[String: Any]])
        
        XCTAssertEqual(historyArray.count, 1)
        let firstEntry = historyArray[0]
        XCTAssertNil(firstEntry["data"], "dump_data=false must not include the data array in response items")
    }
    
    func test_server_history_get_dumpDataTrue_returnsFullTelemetry() async throws {
        let server = MeticulousServer.shared
        let record = makeFixtureShotRecord()
        
        await server.configure(
            port: Int(testPort),
            isEnabled: true,
            isTraceLoggingEnabled: false,
            shotProvider: { [record] }
        )
        try await Task.sleep(nanoseconds: 150_000_000)
        defer { Task { await server.stop() } }
        
        // Beanconqueror single curve import: GET with dump_data=true
        // THIS CURRENTLY FAILS: MeticulousServer GET handler completely ignores dump_data=true!
        let data = try await httpGet(path: "/api/v1/history?dump_data=true")
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        let historyArray = try XCTUnwrap(json["history"] as? [[String: Any]])
        
        XCTAssertEqual(historyArray.count, 1)
        let firstEntry = historyArray[0]
        let telemetryPoints = try XCTUnwrap(firstEntry["data"] as? [[String: Any]], "dump_data=true MUST return data points")
        XCTAssertFalse(telemetryPoints.isEmpty)
    }
    
    func test_server_history_post_emptyBody_returnsSummariesWithDefaultLimit() async throws {
        let server = MeticulousServer.shared
        let records = (1...25).map { i in
            ShotRecord(
                id: "shot-\(i)",
                profileId: "prof",
                profileName: "Shot \(i)",
                finalWeight: 36.0,
                targetWeight: 36.0,
                brewTemperature: 93.0,
                samples: [ShotSample(timestamp: 0.0, pressure: 2.0, flow: 1.0, weight: 0.0)]
            )
        }
        
        await server.configure(
            port: Int(testPort),
            isEnabled: true,
            isTraceLoggingEnabled: false,
            shotProvider: { records }
        )
        try await Task.sleep(nanoseconds: 150_000_000)
        defer { Task { await server.stop() } }
        
        // Metic browsing history: POST with empty body {}
        // THIS CURRENTLY FAILS: MeticulousServer currently serves full telemetry for all 25 records!
        let url = URL(string: "http://127.0.0.1:\(testPort)/api/v1/history")!
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.httpBody = "{}".data(using: .utf8)
        
        let (data, _) = try await URLSession.shared.data(for: request)
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        let historyArray = try XCTUnwrap(json["history"] as? [[String: Any]])
        
        // Invariant: empty POST is a listing query capped at default 20, with NO telemetry arrays
        XCTAssertEqual(historyArray.count, 20, "Default listing must cap at 20")
        XCTAssertNil(historyArray.first?["data"], "Summary listing must omit data array")
    }
    
    // MARK: - Profile Lifecycle Contract Tests (Slice 2 Red Tests)
    
    func test_server_profile_list_fullFalse_returnsLightweightDescriptorsWithoutStages() async throws {
        let server = MeticulousServer.shared
        let fullProfile = makeFixtureMultiStageProfile(id: "prof-stages-1", name: "Multi-Stage Test")
        
        await server.configure(
            port: Int(testPort),
            isEnabled: true,
            isTraceLoggingEnabled: false,
            profileProvider: { [fullProfile] },
            shotProvider: { [] }
        )
        try await Task.sleep(nanoseconds: 150_000_000)
        defer { Task { await server.stop() } }
        
        // Browsing picker: GET /api/v1/profile/list?full=false
        let data = try await httpGet(path: "/api/v1/profile/list?full=false")
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [[String: Any]])
        
        XCTAssertEqual(json.count, 1)
        let first = json[0]
        XCTAssertEqual(first["name"] as? String, "Multi-Stage Test")
        XCTAssertEqual(first["id"] as? String, "prof-stages-1")
        
        // Invariant: full=false MUST NOT include the heavy stages array
        XCTAssertNil(first["stages"], "full=false descriptor must omit the stages array")
    }
    
    func test_server_profile_list_fullTrue_returnsCompleteStages() async throws {
        let server = MeticulousServer.shared
        let fullProfile = makeFixtureMultiStageProfile(id: "prof-stages-2", name: "Multi-Stage Full")
        
        await server.configure(
            port: Int(testPort),
            isEnabled: true,
            isTraceLoggingEnabled: false,
            profileProvider: { [fullProfile] },
            shotProvider: { [] }
        )
        try await Task.sleep(nanoseconds: 150_000_000)
        defer { Task { await server.stop() } }
        
        // Offline cache sync: GET /api/v1/profile/list?full=true
        let data = try await httpGet(path: "/api/v1/profile/list?full=true")
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [[String: Any]])
        
        XCTAssertEqual(json.count, 1)
        let stages = try XCTUnwrap(json[0]["stages"] as? [[String: Any]], "full=true must include stages array")
        XCTAssertEqual(stages.count, 2, "Expected 2 stages in full profile")
    }
    
    func test_server_profile_load_validId_armsProfileForProfileLast() async throws {
        let server = MeticulousServer.shared
        let profA = makeFixtureMultiStageProfile(id: "prof-a", name: "Profile A")
        let profB = makeFixtureMultiStageProfile(id: "prof-b", name: "Profile B")
        
        await server.configure(
            port: Int(testPort),
            isEnabled: true,
            isTraceLoggingEnabled: false,
            profileProvider: { [profA, profB] },
            shotProvider: { [] }
        )
        try await Task.sleep(nanoseconds: 150_000_000)
        defer { Task { await server.stop() } }
        
        // 1. Initially, /profile/last returns the first catalog profile (Profile A)
        let initialData = try await httpGet(path: "/api/v1/profile/last")
        let initialJson = try XCTUnwrap(JSONSerialization.jsonObject(with: initialData) as? [String: Any])
        let initialProfile = try XCTUnwrap(initialJson["profile"] as? [String: Any])
        XCTAssertEqual(initialProfile["id"] as? String, "prof-a")
        
        // 2. Client selects Profile B via /profile/load/prof-b
        let loadData = try await httpGet(path: "/api/v1/profile/load/prof-b")
        let loadJson = try XCTUnwrap(JSONSerialization.jsonObject(with: loadData) as? [String: Any])
        XCTAssertEqual(loadJson["id"] as? String, "prof-b")
        
        // 3. Invariant: subsequent /profile/last calls must now return Profile B
        let afterData = try await httpGet(path: "/api/v1/profile/last")
        let afterJson = try XCTUnwrap(JSONSerialization.jsonObject(with: afterData) as? [String: Any])
        let activeProfile = try XCTUnwrap(afterJson["profile"] as? [String: Any])
        XCTAssertEqual(activeProfile["id"] as? String, "prof-b", "Active profile pointer must switch to Profile B")
    }
    
    func test_server_profile_load_missingId_returns404NotFound() async throws {
        let server = MeticulousServer.shared
        let profA = makeFixtureMultiStageProfile(id: "prof-a", name: "Profile A")
        
        await server.configure(
            port: Int(testPort),
            isEnabled: true,
            isTraceLoggingEnabled: false,
            profileProvider: { [profA] },
            shotProvider: { [] }
        )
        try await Task.sleep(nanoseconds: 150_000_000)
        defer { Task { await server.stop() } }
        
        // Attempting to load non-existent UUID
        let url = URL(string: "http://127.0.0.1:\(testPort)/api/v1/profile/load/unknown-uuid")!
        let (_, response) = try await URLSession.shared.data(for: URLRequest(url: url))
        let httpResponse = try XCTUnwrap(response as? HTTPURLResponse)
        
        // THIS WILL FAIL (Red): Currently MeticulousServer falls back to loadedProfiles.first and returns 200!
        XCTAssertEqual(httpResponse.statusCode, 404, "Unknown profile ID must return 404 Not Found")
    }
    
    // MARK: - Fixture Helper for Slice 2
    
    private func makeFixtureMultiStageProfile(id: String, name: String) -> Profile {
        Profile(
            name: name,
            id: id,
            author: "Tester",
            authorId: "local",
            temperature: 93.0,
            finalWeight: 36.0,
            stages: [
                Stage(name: "Pre-infusion", key: "s1", type: .pressure, dynamics: Dynamics(points: [], over: .time)),
                Stage(name: "Extraction", key: "s2", type: .pressure, dynamics: Dynamics(points: [], over: .time))
            ]
        )
    }
    
    // MARK: - Engine.IO / Socket.IO Transport Tests (Slice 3 Red Tests)
    
    func test_server_socketio_handshake_returnsEngineIO4OpenPacket() async throws {
        let server = MeticulousServer.shared
        await server.configure(
            port: Int(testPort),
            isEnabled: true,
            isTraceLoggingEnabled: false,
            profileProvider: { [] },
            shotProvider: { [] }
        )
        try await Task.sleep(nanoseconds: 150_000_000)
        defer { Task { await server.stop() } }
        
        // Initial handshake: GET /socket.io/?EIO=4&transport=polling
        let data = try await httpGet(path: "/socket.io/?EIO=4&transport=polling")
        let responseString = try XCTUnwrap(String(data: data, encoding: .utf8))
        
        // Invariant: Must start with Engine.IO Open packet code '0'
        XCTAssertTrue(responseString.hasPrefix("0"), "Handshake response must begin with packet code '0'")
        
        let jsonPayload = String(responseString.dropFirst())
        let json = try XCTUnwrap(
            JSONSerialization.jsonObject(with: Data(jsonPayload.utf8)) as? [String: Any],
            "Payload following '0' must be valid JSON"
        )
        
        let sid = try XCTUnwrap(json["sid"] as? String)
        XCTAssertFalse(sid.isEmpty)
        
        let upgrades = try XCTUnwrap(json["upgrades"] as? [String])
        XCTAssertTrue(upgrades.isEmpty, "Upgrades must be empty array to force polling")
        
        // THIS WILL FAIL (Red): Current code returns 25000 / 20000 instead of contract 10000 / 5000
        XCTAssertEqual(json["pingInterval"] as? Int, 10000, "pingInterval must be 10000ms")
        XCTAssertEqual(json["pingTimeout"] as? Int, 5000, "pingTimeout must be 5000ms")
    }
    
    func test_server_socketio_postNamespaceConnect_acknowledgesSuccessfully() async throws {
        let server = MeticulousServer.shared
        await server.configure(
            port: Int(testPort),
            isEnabled: true,
            isTraceLoggingEnabled: false,
            profileProvider: { [] },
            shotProvider: { [] }
        )
        try await Task.sleep(nanoseconds: 150_000_000)
        defer { Task { await server.stop() } }
        
        // 1. Handshake to get a session
        let handshakeData = try await httpGet(path: "/socket.io/?EIO=4&transport=polling")
        let handshakeStr = try XCTUnwrap(String(data: handshakeData, encoding: .utf8))
        let jsonPayload = String(handshakeStr.dropFirst())
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(jsonPayload.utf8)) as? [String: Any])
        let sid = try XCTUnwrap(json["sid"] as? String)
        
        // 2. Client joins namespace with body "40"
        let url = URL(string: "http://127.0.0.1:\(testPort)/socket.io/?EIO=4&transport=polling&sid=\(sid)")!
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.httpBody = "40".data(using: .utf8)
        
        let (data, response) = try await URLSession.shared.data(for: request)
        let httpResponse = try XCTUnwrap(response as? HTTPURLResponse)
        XCTAssertEqual(httpResponse.statusCode, 200)
        
        let responseBody = String(data: data, encoding: .utf8) ?? ""
        XCTAssertTrue(responseBody == "ok" || responseBody.hasPrefix("40"), "Connect ACK must be 'ok' or '40...'")
    }
    
    func test_server_socketio_clientPong_returns200OK() async throws {
        let server = MeticulousServer.shared
        await server.configure(
            port: Int(testPort),
            isEnabled: true,
            isTraceLoggingEnabled: false,
            profileProvider: { [] },
            shotProvider: { [] }
        )
        try await Task.sleep(nanoseconds: 150_000_000)
        defer { Task { await server.stop() } }
        
        // Client sends pong packet "3" via POST
        let url = URL(string: "http://127.0.0.1:\(testPort)/socket.io/?EIO=4&transport=polling&sid=active-session")!
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.httpBody = "3".data(using: .utf8)
        
        let (_, response) = try await URLSession.shared.data(for: request)
        let httpResponse = try XCTUnwrap(response as? HTTPURLResponse)
        XCTAssertEqual(httpResponse.statusCode, 200, "Client pong packet '3' must be acknowledged with HTTP 200")
    }
    
    // MARK: - Machine & Action Contract Tests (Slice 4 Red Tests)
    
    func test_server_action_tare_returnsSuccessTrue() async throws {
        let server = MeticulousServer.shared
        await server.configure(
            port: Int(testPort),
            isEnabled: true,
            isTraceLoggingEnabled: false,
            profileProvider: { [] },
            shotProvider: { [] }
        )
        try await Task.sleep(nanoseconds: 150_000_000)
        defer { Task { await server.stop() } }
        
        // Client taps "Tare Scale": POST /api/v1/action/tare
        let url = URL(string: "http://127.0.0.1:\(testPort)/api/v1/action/tare")!
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        
        let (data, response) = try await URLSession.shared.data(for: request)
        let httpResponse = try XCTUnwrap(response as? HTTPURLResponse)
        XCTAssertEqual(httpResponse.statusCode, 200)
        
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        // THIS WILL FAIL (Red): Currently returns {"status":"ok"} without "success": true
        XCTAssertEqual(json["success"] as? Bool, true, "Action endpoints must acknowledge with success: true")
    }
    
    func test_server_action_preheat_safelyNoOpsWithSuccessTrue() async throws {
        let server = MeticulousServer.shared
        await server.configure(
            port: Int(testPort),
            isEnabled: true,
            isTraceLoggingEnabled: false,
            profileProvider: { [] },
            shotProvider: { [] }
        )
        try await Task.sleep(nanoseconds: 150_000_000)
        defer { Task { await server.stop() } }
        
        // Client taps "Preheat": POST /api/v1/action/preheat
        let url = URL(string: "http://127.0.0.1:\(testPort)/api/v1/action/preheat")!
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        
        let (data, response) = try await URLSession.shared.data(for: request)
        let httpResponse = try XCTUnwrap(response as? HTTPURLResponse)
        XCTAssertEqual(httpResponse.statusCode, 200)
        
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        // THIS WILL FAIL (Red): Expected success: true
        XCTAssertEqual(json["success"] as? Bool, true)
    }
    
    func test_server_action_stop_safelyAcknowledges() async throws {
        let server = MeticulousServer.shared
        await server.configure(
            port: Int(testPort),
            isEnabled: true,
            isTraceLoggingEnabled: false,
            profileProvider: { [] },
            shotProvider: { [] }
        )
        try await Task.sleep(nanoseconds: 150_000_000)
        defer { Task { await server.stop() } }
        
        let url = URL(string: "http://127.0.0.1:\(testPort)/api/v1/action/stop")!
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        
        let (data, response) = try await URLSession.shared.data(for: request)
        let httpResponse = try XCTUnwrap(response as? HTTPURLResponse)
        XCTAssertEqual(httpResponse.statusCode, 200)
        
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        XCTAssertEqual(json["success"] as? Bool, true)
    }
}
