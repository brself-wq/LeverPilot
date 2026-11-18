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
        XCTAssertEqual(p1?.time, 5000)
        XCTAssertEqual(p1?.shot.pressure, 9.0)
        XCTAssertEqual(p1?.shot.weight, 38.2)
    }

    func test_toMeticulousHistoryEntry_encodesProfileTimeAndTargetSetpoints() throws {
        let profile = Profile(
            name: "Slinky Test",
            id: "slinky-test-1",
            author: "Tester",
            authorId: "local",
            temperature: 88.0,
            finalWeight: 36.0,
            stages: [
                Stage(
                    name: "Soak",
                    key: "s1",
                    type: .pressure,
                    dynamics: Dynamics(points: [Point(0, 3.0)], over: .time)
                ),
                Stage(
                    name: "Ramp & Extract",
                    key: "s2",
                    type: .pressure,
                    dynamics: Dynamics(points: [Point(0, 6.0)], over: .time)
                )
            ]
        )

        let record = ShotRecord(
            id: "shot-setpoint-test",
            profileId: "slinky-test-1",
            profileName: "Slinky Test",
            finalWeight: 36.0,
            targetWeight: 36.0,
            brewTemperature: 88.0,
            samples: [
                ShotSample(timestamp: 0.0, pressure: 2.0, flow: 1.0, weight: 0.0, stageIndex: 0),
                ShotSample(timestamp: 8.0, pressure: 5.8, flow: 2.1, weight: 14.0, stageIndex: 1)
            ]
        )

        let entry = record.toMeticulousHistoryEntry(dbKey: 1, catalog: [profile])
        let data = try XCTUnwrap(entry.data)
        XCTAssertEqual(data.count, 2)

        // Point 0 (Soak):
        let p0 = data[0]
        XCTAssertEqual(p0.status, "Soak")
        XCTAssertEqual(p0.time, 0)
        XCTAssertEqual(p0.profileTime, 0)
        XCTAssertEqual(p0.shot.setpoints.pressure, 3.0)
        XCTAssertEqual(p0.shot.setpoints.temperature, 88.0)

        // Point 1 (Ramp & Extract):
        let p1 = data[1]
        XCTAssertEqual(p1.status, "Ramp & Extract")
        XCTAssertEqual(p1.time, 8000)
        XCTAssertEqual(p1.profileTime, 8000)
        XCTAssertEqual(p1.shot.setpoints.pressure, 6.0)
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
        
        await server.configure(
            port: Int(testPort),
            isEnabled: true,
            isTraceLoggingEnabled: false,
            profileProvider: { [testProfile] },
            shotProvider: { [] }
        )
        
        try await Task.sleep(nanoseconds: 150_000_000)
        defer { Task { await server.stop() } }
        
        // GET /api/v1/machine
        let machineData = try await httpGet(path: "/api/v1/machine")
        let machineJson = try XCTUnwrap(JSONSerialization.jsonObject(with: machineData) as? [String: Any])
        XCTAssertEqual(machineJson["serial"] as? String, "LP-FLAIR-58")
        XCTAssertEqual(machineJson["state"] as? String, "idle")
        
        // GET /api/v1/settings
        let settingsData = try await httpGet(path: "/api/v1/settings")
        let settingsJson = try XCTUnwrap(JSONSerialization.jsonObject(with: settingsData) as? [String: Any])
        XCTAssertEqual(settingsJson["auto_start_shot"] as? Bool, true)
        
        // GET /api/v1/profile/list
        let profileListData = try await httpGet(path: "/api/v1/profile/list")
        let profileList = try XCTUnwrap(JSONSerialization.jsonObject(with: profileListData) as? [[String: Any]])
        XCTAssertFalse(profileList.isEmpty)
        XCTAssertEqual(profileList.first?["name"] as? String, "Server Test Profile")
        
        // GET /api/v1/profile/last
        let lastProfileData = try await httpGet(path: "/api/v1/profile/last")
        let lastProfileJson = try XCTUnwrap(JSONSerialization.jsonObject(with: lastProfileData) as? [String: Any])
        XCTAssertNotNil(lastProfileJson["load_time"])
        let embeddedProfile = try XCTUnwrap(lastProfileJson["profile"] as? [String: Any])
        XCTAssertEqual(embeddedProfile["name"] as? String, "Server Test Profile")
        
        // Safe No-Op Stubs
        let actionData = try await httpGet(path: "/api/v1/action/start")
        let actionJson = try XCTUnwrap(JSONSerialization.jsonObject(with: actionData) as? [String: Any])
        XCTAssertEqual(actionJson["status"] as? String, "ok")
        XCTAssertEqual(actionJson["success"] as? Bool, true)
    }

    // MARK: - History Route Invariant Tests

    func test_server_history_get_default_returnsFullTelemetry() async throws {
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
        
        // Canonical default: GET /api/v1/history without parameters returns full telemetry (matching MeticAI loadHistory)
        let data = try await httpGet(path: "/api/v1/history")
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        let historyArray = try XCTUnwrap(json["history"] as? [[String: Any]])
        
        XCTAssertEqual(historyArray.count, 1)
        let firstEntry = historyArray[0]
        let telemetryPoints = try XCTUnwrap(firstEntry["data"] as? [[String: Any]])
        XCTAssertFalse(telemetryPoints.isEmpty, "Canonical default GET /history must return telemetry points")
    }
    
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
        XCTAssertNil(firstEntry["data"], "dump_data=false must not include the data array")
    }

    func test_server_history_post_integerIds_returnsMatchingShot() async throws {
        let server = MeticulousServer.shared
        let s1 = makeFixtureShotRecord(id: "shot-alpha")
        let s2 = makeFixtureShotRecord(id: "shot-beta")
        
        await server.configure(
            port: Int(testPort),
            isEnabled: true,
            isTraceLoggingEnabled: false,
            shotProvider: { [s1, s2] }
        )
        try await Task.sleep(nanoseconds: 150_000_000)
        defer { Task { await server.stop() } }
        
        // dbKey 2 corresponds to s2 ("shot-beta")
        let (data, status) = try await httpPost(path: "/api/v1/history", body: #"{"ids":[2],"dump_data":true}"#)
        XCTAssertEqual(status, 200)
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        let history = try XCTUnwrap(json["history"] as? [[String: Any]])
        XCTAssertEqual(history.count, 1)
        XCTAssertEqual(history.first?["id"] as? String, "shot-beta")
        XCTAssertNotNil(history.first?["data"] as? [[String: Any]])
    }

    func test_server_history_post_dumpDataFalse_strictlyOmitsData() async throws {
        let server = MeticulousServer.shared
        let s1 = makeFixtureShotRecord(id: "shot-alpha")
        
        await server.configure(
            port: Int(testPort),
            isEnabled: true,
            isTraceLoggingEnabled: false,
            shotProvider: { [s1] }
        )
        try await Task.sleep(nanoseconds: 150_000_000)
        defer { Task { await server.stop() } }
        
        // INV-03 guardrail: never band-aid dump_data:false by returning data
        let (data, status) = try await httpPost(path: "/api/v1/history", body: #"{"max_results":1000,"dump_data":false}"#)
        XCTAssertEqual(status, 200)
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        let history = try XCTUnwrap(json["history"] as? [[String: Any]])
        XCTAssertEqual(history.count, 1)
        XCTAssertNil(history.first?["data"])
    }

    func test_server_history_post_maxResultsZeroAndNegative_returnsAllShots() async throws {
        let server = MeticulousServer.shared
        let shots = (1...25).map { makeFixtureShotRecord(id: "shot-\($0)") }
        
        await server.configure(
            port: Int(testPort),
            isEnabled: true,
            isTraceLoggingEnabled: false,
            shotProvider: { shots }
        )
        try await Task.sleep(nanoseconds: 150_000_000)
        defer { Task { await server.stop() } }
        
        for limit in [0, -1] {
            let (data, status) = try await httpPost(path: "/api/v1/history", body: #"{"max_results":\#(limit),"dump_data":false}"#)
            XCTAssertEqual(status, 200)
            let json = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
            let history = try XCTUnwrap(json["history"] as? [[String: Any]])
            XCTAssertEqual(history.count, 25, "INV-04: max_results=\(limit) must return all 25 shots")
        }
    }

    func test_server_history_post_malformedJson_returns400() async throws {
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
        
        let (_, status) = try await httpPost(path: "/api/v1/history", body: "{not-valid-json")
        XCTAssertEqual(status, 400)
    }

    // MARK: - Profile Lifecycle Tests

    func test_server_profile_list_fullFalse_omitsStages() async throws {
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
        
        // Default list / full=false omits stages (matching api/profiles.py line 41)
        let data = try await httpGet(path: "/api/v1/profile/list?full=false")
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [[String: Any]])
        
        XCTAssertEqual(json.count, 1)
        let first = json[0]
        XCTAssertEqual(first["name"] as? String, "Multi-Stage Test")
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
        
        let data = try await httpGet(path: "/api/v1/profile/list?full=true")
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [[String: Any]])
        
        XCTAssertEqual(json.count, 1)
        let stages = try XCTUnwrap(json[0]["stages"] as? [[String: Any]])
        XCTAssertEqual(stages.count, 2)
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
        
        let loadData = try await httpGet(path: "/api/v1/profile/load/prof-b")
        let loadJson = try XCTUnwrap(JSONSerialization.jsonObject(with: loadData) as? [String: Any])
        XCTAssertEqual(loadJson["id"] as? String, "prof-b")
        
        let afterData = try await httpGet(path: "/api/v1/profile/last")
        let afterJson = try XCTUnwrap(JSONSerialization.jsonObject(with: afterData) as? [String: Any])
        let activeProfile = try XCTUnwrap(afterJson["profile"] as? [String: Any])
        XCTAssertEqual(activeProfile["id"] as? String, "prof-b")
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
        
        let url = URL(string: "http://127.0.0.1:\(testPort)/api/v1/profile/load/unknown-uuid")!
        let (_, response) = try await URLSession.shared.data(for: URLRequest(url: url))
        let httpResponse = try XCTUnwrap(response as? HTTPURLResponse)
        XCTAssertEqual(httpResponse.statusCode, 404)
    }

    // MARK: - Engine.IO / Socket.IO Transport Tests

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

        let data = try await httpGet(path: "/socket.io/?EIO=4&transport=polling")
        let responseString = try XCTUnwrap(String(data: data, encoding: .utf8))

        XCTAssertTrue(responseString.hasPrefix("0"))

        let jsonPayload = String(responseString.dropFirst())
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(jsonPayload.utf8)) as? [String: Any])

        let sid = try XCTUnwrap(json["sid"] as? String)
        XCTAssertFalse(sid.isEmpty)
        
        let upgrades = try XCTUnwrap(json["upgrades"] as? [String])
        XCTAssertTrue(upgrades.isEmpty)
        
        XCTAssertEqual(json["pingInterval"] as? Int, 25000, "pingInterval must be 25000ms")
        XCTAssertEqual(json["pingTimeout"] as? Int, 20000, "pingTimeout must be 20000ms")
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

        let handshakeData = try await httpGet(path: "/socket.io/?EIO=4&transport=polling")
        let handshakeStr = try XCTUnwrap(String(data: handshakeData, encoding: .utf8))
        let jsonPayload = String(handshakeStr.dropFirst())
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(jsonPayload.utf8)) as? [String: Any])
        let sid = try XCTUnwrap(json["sid"] as? String)

        let url = URL(string: "http://127.0.0.1:\(testPort)/socket.io/?EIO=4&transport=polling&sid=\(sid)")!
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.httpBody = "40".data(using: .utf8)

        let (data, response) = try await URLSession.shared.data(for: request)
        let httpResponse = try XCTUnwrap(response as? HTTPURLResponse)
        XCTAssertEqual(httpResponse.statusCode, 200)

        let responseBody = String(data: data, encoding: .utf8) ?? ""
        XCTAssertTrue(responseBody == "ok" || responseBody.hasPrefix("40"))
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

        let url = URL(string: "http://127.0.0.1:\(testPort)/socket.io/?EIO=4&transport=polling&sid=active-session")!
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.httpBody = "3".data(using: .utf8)

        let (_, response) = try await URLSession.shared.data(for: request)
        let httpResponse = try XCTUnwrap(response as? HTTPURLResponse)
        XCTAssertEqual(httpResponse.statusCode, 200)
    }

    // MARK: - Machine Actions ("Do No Harm") Tests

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

        let url = URL(string: "http://127.0.0.1:\(testPort)/api/v1/action/tare")!
        var request = URLRequest(url: url)
        request.httpMethod = "POST"

        let (data, response) = try await URLSession.shared.data(for: request)
        let httpResponse = try XCTUnwrap(response as? HTTPURLResponse)
        XCTAssertEqual(httpResponse.statusCode, 200)

        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        XCTAssertEqual(json["success"] as? Bool, true)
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

    private func httpPost(path: String, body: String) async throws -> (Data, Int) {
        let url = URL(string: "http://127.0.0.1:\(testPort)\(path)")!
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = body.data(using: .utf8)
        request.timeoutInterval = 2.0
        let (data, response) = try await URLSession.shared.data(for: request)
        let httpResponse = try XCTUnwrap(response as? HTTPURLResponse)
        return (data, httpResponse.statusCode)
    }
    
    private func makeFixtureShotRecord(id: String = "fixture-shot-123") -> ShotRecord {
        ShotRecord(
            id: id,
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
}
