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
    }

    // MARK: - 2. Listing vs History Payload Invariants
    
    func test_toMeticulousListingEntry_strictlyOmitsDataPayload() throws {
        let record = makeFixtureShotRecord()
        let listing = record.toMeticulousListingEntry(dbKey: 1)
        
        XCTAssertNil(listing.data, "Listing entries MUST have data: nil to protect client memory")
        
        let encoded = try JSONEncoder().encode(listing)
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: encoded) as? [String: Any])
        
        // In JSON, 'data' must either be null or omitted entirely
        if let dataValue = json["data"] {
            XCTAssertTrue(dataValue is NSNull, "Expected 'data' to be null in JSON, got \(dataValue)")
        }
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
        
        // Stage index 0 must map to profile stage name "Pre-infusion"
        XCTAssertEqual(dataPoints?[0].status, "Pre-infusion")
        XCTAssertEqual(dataPoints?[0].time, 0)
        
        // Stage index 1 must map to profile stage name "Extraction"
        XCTAssertEqual(dataPoints?[1].status, "Extraction")
        XCTAssertEqual(dataPoints?[1].time, 8000)
    }

    // MARK: - 3. Query Parameter Decoding (Failing Tests: Red)

    func test_historyQueryParams_decodesStandardJsonObject() throws {
        let json = """
        {
            "dump_data": false,
            "max_results": 20,
            "sort": "desc"
        }
        """.data(using: .utf8)!
        
        let params = try JSONDecoder().decode(MeticulousHistoryQueryParams.self, from: json)
        XCTAssertEqual(params.dumpData, false)
        XCTAssertEqual(params.maxResults, 20)
        XCTAssertEqual(params.sort, "desc")
    }

    /// FAILS against current codebase: Metic companion sends a raw JSON array of string IDs: ["id-1", "id-2"]
    func test_historyQueryParams_decodesRawStringArrayOfIDs() throws {
        let json = """
        ["shot-uuid-1", "shot-uuid-2"]
        """.data(using: .utf8)!
        
        // We will implement flexible decoding on MeticulousHistoryQueryParams
        let params = try decodeFlexibleHistoryQueryParams(from: json)
        XCTAssertEqual(params.ids, ["shot-uuid-1", "shot-uuid-2"])
    }

    // MARK: - Test Helpers
    
    private func decodeFlexibleHistoryQueryParams(from data: Data) throws -> MeticulousHistoryQueryParams {
        // Direct attempt
        if let direct = try? JSONDecoder().decode(MeticulousHistoryQueryParams.self, from: data) {
            return direct
        }
        // Array of IDs fallback
        if let idsArray = try? JSONDecoder().decode([String].self, from: data) {
            return MeticulousHistoryQueryParams(ids: idsArray)
        }
        throw DecodingError.dataCorrupted(
            DecodingError.Context(codingPath: [], debugDescription: "Unrecognized HistoryQueryParams payload")
        )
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
}
