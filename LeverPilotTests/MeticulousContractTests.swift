//
//  MeticulousContractTests.swift
//  LeverPilotTests
//

import XCTest
import MeticulousProfile
@testable import LeverPilot

final class MeticulousContractTests: XCTestCase {

    // MARK: - 1. Numeric Sanitization Safety

    func test_sanitizedTelemetry_clampsNonFiniteNumbersToZero() {
        XCTAssertEqual(Double.nan.sanitizedTelemetry, 0.0)
        XCTAssertEqual(Double.infinity.sanitizedTelemetry, 0.0)
        XCTAssertEqual((-Double.infinity).sanitizedTelemetry, 0.0)
    }

    func test_sanitizedTelemetry_roundsToTenthsPrecision() {
        XCTAssertEqual(9.2458.sanitizedTelemetry, 9.2)
        XCTAssertEqual(2.189.sanitizedTelemetry, 2.2)
        XCTAssertEqual((-0.93).sanitizedTelemetry, -0.9)
    }

    func test_sanitizedTelemetry_normalizesNegativeZeroToPositiveZero() throws {
        let sanitized = (-0.04).sanitizedTelemetry
        XCTAssertEqual(sanitized.bitPattern, (0.0).bitPattern, "INV-07: -0.0 must normalize to +0.0")

        let telemetry = MeticulousShotTelemetry(
            pressure: 1.0,
            flow: -0.04,
            weight: 0.0,
            temperature: 90.0,
            gravimetricFlow: -0.02
        )
        let data = try JSONEncoder().encode(telemetry)
        let jsonStr = try XCTUnwrap(String(data: data, encoding: .utf8))
        XCTAssertFalse(jsonStr.contains("-0"), "INV-07: Encoded JSON must not emit -0: \(jsonStr)")
    }

    // MARK: - 2. Listing vs History Payload Invariants

    func test_toMeticulousListingEntry_explicitlyEncodesNullData() throws {
        let record = makeFixtureShotRecord()
        let listing = record.toMeticulousListingEntry(dbKey: 1)

        XCTAssertNil(listing.data, "Listing entries MUST have data: nil in Swift")

        let encoded = try JSONEncoder().encode(listing)
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: encoded) as? [String: Any])

        // Contract v0.4: 'data' key must be explicitly serialized as JSON null
        XCTAssertTrue(json.keys.contains("data"), "Listing entry must serialize 'data' key explicitly")
        XCTAssertTrue(json["data"] is NSNull, "Expected 'data' to be JSON null, got \(String(describing: json["data"]))")
    }

    func test_toMeticulousHistoryEntry_populatesTelemetryWithMatchingStages() {
        let profile = Profile(
            name: "Two-Stage Lever",
            id: "prof-lever",
            author: "Tester",
            authorId: "local",
            temperature: 93.0,
            finalWeight: 36.0,
            stages: [
                Stage(name: "Pre-infusion", key: "s1", type: .pressure, dynamics: Dynamics(points: [], over: .time)),
                Stage(name: "Extraction", key: "s2", type: .pressure, dynamics: Dynamics(points: [], over: .time))
            ]
        )

        let record = ShotRecord(
            id: "shot-multi-stage",
            profileId: "prof-lever",
            profileName: "Two-Stage Lever",
            finalWeight: 36.0,
            targetWeight: 36.0,
            brewTemperature: 93.0,
            samples: [
                ShotSample(timestamp: 0.0, pressure: 2.0, flow: 1.0, weight: 0.0, stageIndex: 0),
                ShotSample(timestamp: 8.0, pressure: 8.5, flow: 2.2, weight: 12.0, stageIndex: 1)
            ]
        )

        let entry = record.toMeticulousHistoryEntry(dbKey: 1, catalog: [profile])
        let dataPoints = entry.data
        XCTAssertNotNil(dataPoints)
        XCTAssertEqual(dataPoints?.count, 2)

        XCTAssertEqual(dataPoints?[0].status, "Pre-infusion")
        XCTAssertEqual(dataPoints?[0].time, 0)
        XCTAssertEqual(dataPoints?[0].profileTime, 0)

        XCTAssertEqual(dataPoints?[1].status, "Extraction")
        XCTAssertEqual(dataPoints?[1].time, 8000)
        XCTAssertEqual(dataPoints?[1].profileTime, 8000, "INV-01: profile_time must be monotonic shot-elapsed ms, not reset per stage")
    }

    func test_toMeticulousHistoryEntry_threeStageProfileTimeMonotonic() throws {
        let profile = Profile(
            name: "Three-Stage",
            id: "prof-3",
            author: "Tester",
            authorId: "local",
            temperature: 90.0,
            finalWeight: 40.0,
            stages: [
                Stage(name: "Soak", key: "s1", type: .pressure, dynamics: Dynamics(points: [Point(0, 3.0)], over: .time)),
                Stage(name: "Ramp", key: "s2", type: .flow, dynamics: Dynamics(points: [Point(0, 2.0)], over: .time)),
                Stage(name: "Taper", key: "s3", type: .flow, dynamics: Dynamics(points: [Point(0, 1.0)], over: .time))
            ]
        )
        let record = ShotRecord(
            id: "shot-3-stage",
            profileId: "prof-3",
            profileName: "Three-Stage",
            finalWeight: 40.0,
            targetWeight: 40.0,
            brewTemperature: 90.0,
            samples: [
                ShotSample(timestamp: 0.0, pressure: 1.0, flow: 0.0, weight: 0.0, stageIndex: 0),
                ShotSample(timestamp: 10.0, pressure: 3.0, flow: 0.5, weight: 1.7, stageIndex: 0),
                ShotSample(timestamp: 10.1, pressure: 3.2, flow: 0.7, weight: 1.8, stageIndex: 1),
                ShotSample(timestamp: 27.7, pressure: 6.7, flow: 2.0, weight: 32.0, stageIndex: 1),
                ShotSample(timestamp: 27.8, pressure: 6.9, flow: 2.2, weight: 32.4, stageIndex: 2),
                ShotSample(timestamp: 33.4, pressure: 0.0, flow: 0.1, weight: 40.0, stageIndex: 2)
            ]
        )
        let points = try XCTUnwrap(record.toMeticulousHistoryEntry(dbKey: 1, catalog: [profile]).data)
        XCTAssertEqual(points.map(\.profileTime), [0, 10000, 10100, 27700, 27800, 33400])
        XCTAssertEqual(points[0].shot.setpoints.active, "pressure")
        XCTAssertEqual(points[2].shot.setpoints.active, "flow")
    }

    func test_setpointData_encodesStatusSetpointsContract() throws {
        let idleData = try JSONEncoder().encode(MeticulousSetpointData())
        let idleDict = try XCTUnwrap(JSONSerialization.jsonObject(with: idleData) as? [String: Any])
        XCTAssertTrue(idleDict["active"] is NSNull)
        XCTAssertNil(idleDict["pressure"])
        XCTAssertNil(idleDict["flow"])

        let flowData = try JSONEncoder().encode(MeticulousSetpointData(active: "flow", flow: 2.0))
        let flowDict = try XCTUnwrap(JSONSerialization.jsonObject(with: flowData) as? [String: Any])
        XCTAssertEqual(flowDict["active"] as? String, "flow")
        XCTAssertEqual(flowDict["flow"] as? Double, 2.0)
        XCTAssertNil(flowDict["pressure"])
    }

    // MARK: - 3. Query Parameter Decoding (Contract v0.4)

    func test_historyQueryParams_decodesStandardJsonObjectAndMixedIDs() throws {
        let json = """
        {
            "ids": [1, "shot-uuid-2"],
            "start_date": 1700000000.5,
            "dump_data": false,
            "max_results": 20,
            "sort": "desc"
        }
        """.data(using: .utf8)!

        let params = try JSONDecoder().decode(MeticulousHistoryQueryParams.self, from: json)
        XCTAssertEqual(params.ids, [.int(1), .string("shot-uuid-2")])
        XCTAssertEqual(params.startDate, 1700000000.5)
        XCTAssertEqual(params.dumpData, false)
        XCTAssertEqual(params.maxResults, 20)
        XCTAssertEqual(params.sort, "desc")
    }

    func test_historyQueryParams_rejectsEmptyStringDatesAndTopLevelArray() {
        // MeticAI sends start_date: "" / end_date: "" — must fail Double? decoding so server returns 422
        let meticPayload = Data(#"{"start_date":"","end_date":"","dump_data":false}"#.utf8)
        XCTAssertThrowsError(try JSONDecoder().decode(MeticulousHistoryQueryParams.self, from: meticPayload))

        // Canonical backend rejects top-level JSON arrays with 422
        let rawArrayPayload = Data(#"["shot-uuid-1","shot-uuid-2"]"#.utf8)
        XCTAssertThrowsError(try JSONDecoder().decode(MeticulousHistoryQueryParams.self, from: rawArrayPayload))
    }

    // MARK: - Test Helpers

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
}
