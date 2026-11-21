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
        XCTAssertNil(json["preassure_sensor"])
        XCTAssertEqual(json["pressure_sensor"] as? Double, 6.2)
        XCTAssertEqual(json["motor_position"] as? Double, 100.0)
        XCTAssertEqual(json["water_status"] as? Bool, true)
        XCTAssertEqual(json.count, 25)
    }

    // MARK: - 3. ShotRecord Domain Transformation

    func test_toMeticulousListingEntry_omitsDataPayload_andGeneratesSequentialDbKey() throws {
        let record = makeFixtureShotRecord()
        let listing = record.toMeticulousListingEntry(dbKey: 42)

        XCTAssertEqual(listing.dbKey, 42)
        XCTAssertEqual(listing.id, record.id)
        XCTAssertNil(listing.data, "GET listing entry MUST have data: nil in Swift")
        XCTAssertTrue(listing.name.contains("Morning Pull"))

        let encoded = try JSONEncoder().encode(listing)
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: encoded) as? [String: Any])
        XCTAssertTrue(json["data"] is NSNull, "Serialized listing entry must emit 'data': null")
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
        XCTAssertEqual(p0?.sensors.pressureSensor, 2.0)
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
                    type: .flow,
                    dynamics: Dynamics(points: [Point(0, 2.0)], over: .time)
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

        let p0 = data[0]
        XCTAssertEqual(p0.status, "Soak")
        XCTAssertEqual(p0.time, 0)
        XCTAssertEqual(p0.profileTime, 0)
        XCTAssertEqual(p0.shot.setpoints.active, "pressure")
        XCTAssertEqual(p0.shot.setpoints.pressure, 3.0)
        XCTAssertNil(p0.shot.setpoints.flow)

        let p1 = data[1]
        XCTAssertEqual(p1.status, "Ramp & Extract")
        XCTAssertEqual(p1.time, 8000)
        XCTAssertEqual(p1.profileTime, 8000)
        XCTAssertEqual(p1.shot.setpoints.active, "flow")
        XCTAssertEqual(p1.shot.setpoints.flow, 2.0)
        XCTAssertNil(p1.shot.setpoints.pressure)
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

        // GET /api/v1/machine & subpath isolation
        let machineData = try await httpGet(path: "/api/v1/machine")
        let machineJson = try XCTUnwrap(JSONSerialization.jsonObject(with: machineData) as? [String: Any])
        XCTAssertEqual(machineJson["serial"] as? String, "LP-FLAIR-58")
        XCTAssertEqual(machineJson["state"] as? String, "idle")

        let backlightData = try await httpPost(path: "/api/v1/machine/backlight", body: #"{"brightness":0.5}"#)
        XCTAssertEqual(backlightData.1, 200)
        let backlightJson = try XCTUnwrap(JSONSerialization.jsonObject(with: backlightData.0) as? [String: Any])
        XCTAssertNil(backlightJson["serial"], "/machine/backlight must not be shadowed by /machine")

        // GET /api/v1/settings & single-key lookup
        let settingsData = try await httpGet(path: "/api/v1/settings")
        let settingsJson = try XCTUnwrap(JSONSerialization.jsonObject(with: settingsData) as? [String: Any])
        XCTAssertEqual(settingsJson["auto_start_shot"] as? Bool, true)

        let singleSettingData = try await httpGet(path: "/api/v1/settings/auto_start_shot")
        let singleSettingJson = try XCTUnwrap(JSONSerialization.jsonObject(with: singleSettingData) as? [String: Any])
        XCTAssertEqual(Array(singleSettingJson.keys), ["auto_start_shot"])

        let (_, missingSettingStatus) = try await httpRequest(path: "/api/v1/settings/nope")
        XCTAssertEqual(missingSettingStatus, 404)

        // GET /api/v1/profile/list & /profile/last
        let profileListData = try await httpGet(path: "/api/v1/profile/list")
        let profileList = try XCTUnwrap(JSONSerialization.jsonObject(with: profileListData) as? [[String: Any]])
        XCTAssertFalse(profileList.isEmpty)
        XCTAssertEqual(profileList.first?["name"] as? String, "Server Test Profile")

        let lastProfileData = try await httpGet(path: "/api/v1/profile/last")
        let lastProfileJson = try XCTUnwrap(JSONSerialization.jsonObject(with: lastProfileData) as? [String: Any])
        XCTAssertNotNil(lastProfileJson["load_time"])
        let embeddedProfile = try XCTUnwrap(lastProfileJson["profile"] as? [String: Any])
        XCTAssertEqual(embeddedProfile["name"] as? String, "Server Test Profile")

        // Valid vs invalid action
        let actionData = try await httpGet(path: "/api/v1/action/start")
        let actionJson = try XCTUnwrap(JSONSerialization.jsonObject(with: actionData) as? [String: Any])
        XCTAssertEqual(actionJson["status"] as? String, "ok")
        XCTAssertEqual(actionJson["action"] as? String, "start")

        let (badActionData, badActionStatus) = try await httpRequest(path: "/api/v1/action/nonexistent_action")
        XCTAssertEqual(badActionStatus, 400)
        let badActionJson = try XCTUnwrap(JSONSerialization.jsonObject(with: badActionData) as? [String: Any])
        XCTAssertNotNil(badActionJson["allowed_actions"] as? [String])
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

        let data = try await httpGet(path: "/api/v1/history")
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        let historyArray = try XCTUnwrap(json["history"] as? [[String: Any]])

        XCTAssertEqual(historyArray.count, 1)
        let firstEntry = historyArray[0]
        let telemetryPoints = try XCTUnwrap(firstEntry["data"] as? [[String: Any]])
        XCTAssertFalse(telemetryPoints.isEmpty, "Canonical default GET /history must return telemetry points")
    }

    func test_server_history_get_dumpDataFalse_returnsLightweightListingWithNullData() async throws {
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

        let data = try await httpGet(path: "/api/v1/history?dump_data=false")
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        let historyArray = try XCTUnwrap(json["history"] as? [[String: Any]])

        XCTAssertEqual(historyArray.count, 1)
        let firstEntry = historyArray[0]
        XCTAssertTrue(firstEntry["data"] is NSNull, "dump_data=false must serialize 'data': null")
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

        let (data, status) = try await httpPost(path: "/api/v1/history", body: #"{"ids":[2],"dump_data":true}"#)
        XCTAssertEqual(status, 200)
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        let history = try XCTUnwrap(json["history"] as? [[String: Any]])
        XCTAssertEqual(history.count, 1)
        XCTAssertEqual(history.first?["id"] as? String, "shot-beta")
        XCTAssertNotNil(history.first?["data"] as? [[String: Any]])
    }

    func test_server_history_post_dumpDataFalse_strictlyReturnsNullData() async throws {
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

        let (data, status) = try await httpPost(path: "/api/v1/history", body: #"{"max_results":1000,"dump_data":false}"#)
        XCTAssertEqual(status, 200)
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        let history = try XCTUnwrap(json["history"] as? [[String: Any]])
        XCTAssertEqual(history.count, 1)
        XCTAssertTrue(history.first?["data"] is NSNull)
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

    func test_server_history_validationErrorMatrix_400And422() async throws {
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

        let (_, malformedStatus) = try await httpPost(path: "/api/v1/history", body: "{not-valid-json")
        XCTAssertEqual(malformedStatus, 400)

        let (_, emptyStatus) = try await httpPost(path: "/api/v1/history", body: "")
        XCTAssertEqual(emptyStatus, 400)

        let (_, arrayStatus) = try await httpPost(path: "/api/v1/history", body: "[]")
        XCTAssertEqual(arrayStatus, 422)

        let (_, meticStatus) = try await httpPost(
            path: "/api/v1/history",
            body: #"{"query":"","ids":[],"start_date":"","end_date":"","order_by":["date"],"sort":"desc","max_results":1000,"dump_data":false}"#
        )
        XCTAssertEqual(meticStatus, 422)

        let (_, badPostParamsStatus) = try await httpPost(
            path: "/api/v1/history",
            body: #"{"sort":"sideways","max_results":"x"}"#
        )
        XCTAssertEqual(badPostParamsStatus, 422)

        let (_, badGetSortStatus) = try await httpRequest(path: "/api/v1/history?sort=sideways")
        XCTAssertEqual(badGetSortStatus, 422)

        let (_, badGetMaxStatus) = try await httpRequest(path: "/api/v1/history?max_results=many")
        XCTAssertEqual(badGetMaxStatus, 422)
    }

    func test_server_history_filesAndRating_returnValidSingleShotOrQuotedJson() async throws {
        let server = MeticulousServer.shared
        let record = makeFixtureShotRecord(id: "22AD2EBC-7D09-4BE0-A872-DF93658FA593")
        await server.configure(
            port: Int(testPort),
            isEnabled: true,
            isTraceLoggingEnabled: false,
            shotProvider: { [record] }
        )
        try await Task.sleep(nanoseconds: 150_000_000)
        defer { Task { await server.stop() } }

        let (fileData, fileStatus) = try await httpRequest(path: "/api/v1/history/files/22AD2EBC-7D09-4BE0-A872-DF93658FA593.json")
        XCTAssertEqual(fileStatus, 200)
        let fileJson = try XCTUnwrap(JSONSerialization.jsonObject(with: fileData) as? [String: Any])
        XCTAssertEqual(fileJson["id"] as? String, "22AD2EBC-7D09-4BE0-A872-DF93658FA593")
        XCTAssertNil(fileJson["history"])

        let (_, missingFileStatus) = try await httpRequest(path: "/api/v1/history/files/2026-01-01/missing.json")
        XCTAssertEqual(missingFileStatus, 404)

        let (ratingData, ratingStatus) = try await httpRequest(path: "/api/v1/history/rating/22AD2EBC-7D09-4BE0-A872-DF93658FA593")
        XCTAssertEqual(ratingStatus, 200)
        let ratingJson = try XCTUnwrap(JSONSerialization.jsonObject(with: ratingData) as? [String: Any])
        XCTAssertEqual(ratingJson["shot_id"] as? String, "22AD2EBC-7D09-4BE0-A872-DF93658FA593")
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

    func test_server_profile_load_missingIdAndMethodSplit_returns404And405() async throws {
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

        let (_, missingStatus) = try await httpRequest(path: "/api/v1/profile/load/unknown-uuid")
        XCTAssertEqual(missingStatus, 404)

        let (_, wrongGetStatus) = try await httpRequest(path: "/api/v1/profile/load")
        XCTAssertEqual(wrongGetStatus, 405)

        let (_, wrongPostStatus) = try await httpPost(path: "/api/v1/profile/load/prof-a", body: "{}")
        XCTAssertEqual(wrongPostStatus, 405)
    }

    func test_server_profile_lastAndSelected_whenEmpty_return204() async throws {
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

        let (_, lastStatus) = try await httpRequest(path: "/api/v1/profile/last")
        XCTAssertEqual(lastStatus, 204)

        let (_, selectedStatus) = try await httpRequest(path: "/api/v1/profile/selected")
        XCTAssertEqual(selectedStatus, 204)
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

        XCTAssertEqual(json["pingInterval"] as? Int, 10000)
        XCTAssertEqual(json["pingTimeout"] as? Int, 60000)
        XCTAssertEqual(json["maxPayload"] as? Int, 100000)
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

        let (_, status) = try await httpPost(path: "/socket.io/?EIO=4&transport=polling&sid=\(sid)", body: "40")
        XCTAssertEqual(status, 200)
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

        let (_, status) = try await httpPost(path: "/socket.io/?EIO=4&transport=polling&sid=active-session", body: "3")
        XCTAssertEqual(status, 200)
    }

    // MARK: - Machine Actions ("Do No Harm") Tests

    func test_server_action_tare_returnsOk() async throws {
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

        let (data, status) = try await httpPost(path: "/api/v1/action/tare", body: "")
        XCTAssertEqual(status, 200)

        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        XCTAssertEqual(json["status"] as? String, "ok")
        XCTAssertEqual(json["action"] as? String, "tare")
    }

    // MARK: - Test Helpers

    private func httpRequest(path: String) async throws -> (Data, Int) {
        let url = URL(string: "http://127.0.0.1:\(testPort)\(path)")!
        var request = URLRequest(url: url)
        request.timeoutInterval = 2.0
        let (data, response) = try await URLSession.shared.data(for: request)
        let httpResponse = try XCTUnwrap(response as? HTTPURLResponse)
        return (data, httpResponse.statusCode)
    }

    private func httpGet(path: String) async throws -> Data {
        let (data, status) = try await httpRequest(path: path)
        XCTAssertEqual(status, 200, "Route \(path) should respond with HTTP 200")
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
