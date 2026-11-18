//
//  ShotRecord+Meticulous.swift
//  LeverPilot
//

import Foundation
import MeticulousProfile

extension ShotRecord {
    /// Resolves the effective `MeticulousProfile.Profile` for Meticulous endpoints,
    /// preferring the immutable `profileSnapshot` (if it contains stages), then
    /// matching from the active `ProfileStore` catalog, or synthesizing a fallback.
    public nonisolated func resolvedMeticulousProfile(from catalog: [Profile] = []) -> Profile {
        if let snapshot = profileSnapshot, !snapshot.stages.isEmpty {
            return snapshot
        }
        if let matchedById = catalog.first(where: { $0.id.caseInsensitiveCompare(profileId) == .orderedSame }) {
            return matchedById.sanitizedForHistory()
        }
        if !profileName.isEmpty,
           let matchedByName = catalog.first(where: { $0.name.caseInsensitiveCompare(profileName) == .orderedSame }) {
            return matchedByName.sanitizedForHistory()
        }
        if let snapshot = profileSnapshot {
            return snapshot
        }
        return Profile(
            name: profileName.isEmpty ? "LeverPilot Profile" : profileName,
            id: profileId,
            author: "LeverPilot",
            authorId: "local",
            temperature: brewTemperature,
            finalWeight: targetWeight,
            variables: [],
            stages: []
        )
    }

    private nonisolated var cleanShotName: String {
        if !profileName.isEmpty {
            return profileName
        }
        if let snapshotName = profileSnapshot?.name, !snapshotName.isEmpty {
            return snapshotName
        }
        return "Extraction"
    }

    /// Canonical shot filename matching MeticAI's historyEntryFilename: `${id}.json`.
    private nonisolated var canonicalFilename: String {
        "\(id).json"
    }

    /// Calculates actual elapsed extraction duration in seconds from the recorded sample series.
    private nonisolated var calculatedDuration: Double {
        if let lastTimestamp = samples.last?.timestamp, lastTimestamp > 0 {
            return lastTimestamp
        }
        return 0.0
    }

    /// Maps a `ShotRecord` into a lightweight listing entry (data: nil) for `GET /api/v1/history?dump_data=false`.
    public nonisolated func toMeticulousListingEntry(
        dbKey: Int = 1,
        catalog: [Profile] = []
    ) -> MeticulousHistoryListingEntry {
        let resolvedProfile = resolvedMeticulousProfile(from: catalog)
        return MeticulousHistoryListingEntry(
            id: id,
            dbKey: dbKey,
            time: timestamp.timeIntervalSince1970,
            file: canonicalFilename,
            name: cleanShotName,
            duration: calculatedDuration,
            weight: finalWeight,
            temperature: brewTemperature,
            status: "extracted",
            pushToBrewTime: 0,
            profile: resolvedProfile
        )
    }

    /// Maps an immutable LeverPilot `ShotRecord` and its 10 Hz telemetry series
    /// into the canonical payload structure expected by Meticulous REST endpoints.
    public nonisolated func toMeticulousHistoryEntry(
        dbKey: Int = 1,
        catalog: [Profile] = []
    ) -> MeticulousHistoryEntry {
        let resolvedProfile = resolvedMeticulousProfile(from: catalog)
        let stages = resolvedProfile.stages
        let profileVariables = resolvedProfile.variables
        
        // Track the timestamp where each stage index first appears for stage-relative knot interpolation
        var stageStartTimes: [Int: Double] = [:]
        for sample in samples {
            if stageStartTimes[sample.stageIndex] == nil {
                stageStartTimes[sample.stageIndex] = sample.timestamp
            }
        }

        var telemetryPoints: [MeticulousDataPoint] = []
        telemetryPoints.reserveCapacity(samples.count)
        var lastNonRetractingMs = 0

        for sample in samples {
            let elapsedMs = Int((sample.timestamp * 1000.0).rounded())
            let stageStart = stageStartTimes[sample.stageIndex] ?? sample.timestamp
            let stageRelativeSec = max(0.0, sample.timestamp - stageStart)
            
            let stageStatus: String
            let targetSetpoints: (pressure: Double, flow: Double)
            
            if stages.indices.contains(sample.stageIndex) {
                let stage = stages[sample.stageIndex]
                stageStatus = stage.name
                targetSetpoints = resolveSetpoint(for: stage, at: stageRelativeSec, variables: profileVariables)
            } else if let firstStage = stages.first {
                stageStatus = firstStage.name
                targetSetpoints = resolveSetpoint(for: firstStage, at: stageRelativeSec, variables: profileVariables)
            } else {
                stageStatus = "extracting"
                targetSetpoints = (0.0, 0.0)
            }

            // INV-01: profile_time is monotonic shot-elapsed ms across all stages
            // (pausing only during "retracting"), never reset per stage.
            let profileTimeMs: Int
            if stageStatus.lowercased() == "retracting" {
                profileTimeMs = lastNonRetractingMs
            } else {
                profileTimeMs = elapsedMs
                lastNonRetractingMs = elapsedMs
            }
            
            let setpoints = MeticulousSetpointData(
                temperature: brewTemperature,
                flow: targetSetpoints.flow,
                pressure: targetSetpoints.pressure
            )
            
            let telemetry = MeticulousShotTelemetry(
                pressure: sample.pressure,
                flow: sample.flow,
                weight: sample.weight,
                temperature: brewTemperature,
                gravimetricFlow: sample.flow,
                setpoints: setpoints
            )
            
            let sensors = MeticulousDataPointSensors(
                temperature: brewTemperature,
                pressure: sample.pressure
            )
            
            telemetryPoints.append(
                MeticulousDataPoint(
                    time: elapsedMs,
                    profileTime: profileTimeMs,
                    status: stageStatus,
                    shot: telemetry,
                    sensors: sensors
                )
            )
        }

        return MeticulousHistoryEntry(
            id: id,
            dbKey: dbKey,
            time: timestamp.timeIntervalSince1970,
            file: canonicalFilename,
            name: cleanShotName,
            duration: calculatedDuration,
            weight: finalWeight,
            temperature: brewTemperature,
            status: "extracted",
            pushToBrewTime: 0,
            profile: resolvedProfile,
            data: telemetryPoints
        )
    }

    /// Resolves target knot setpoints from a stage's dynamics curve.
    private nonisolated func resolveSetpoint(
        for stage: Stage,
        at stageRelativeTime: Double,
        variables: [Variable]
    ) -> (pressure: Double, flow: Double) {
        let points = stage.dynamics.points
        guard !points.isEmpty else { return (0.0, 0.0) }
        
        let numericPoints: [(x: Double, y: Double)] = points.map { pt in
            (x: resolveNumericValue(pt.x, variables: variables),
             y: resolveNumericValue(pt.y, variables: variables))
        }
        
        // Single knot or time prior to first knot
        if numericPoints.count == 1 || stageRelativeTime <= numericPoints[0].x {
            let val = numericPoints[0].y
            return stage.type == .pressure ? (val, 0.0) : (0.0, val)
        }
        
        // Time past the final knot (flatline clamp)
        if let last = numericPoints.last, stageRelativeTime >= last.x {
            let val = last.y
            return stage.type == .pressure ? (val, 0.0) : (0.0, val)
        }
        
        // Linear interpolation between knots
        for i in 0..<(numericPoints.count - 1) {
            let p0 = numericPoints[i]
            let p1 = numericPoints[i + 1]
            if stageRelativeTime >= p0.x && stageRelativeTime <= p1.x {
                let span = p1.x - p0.x
                let frac = span > 0 ? (stageRelativeTime - p0.x) / span : 0.0
                let val = p0.y + frac * (p1.y - p0.y)
                return stage.type == .pressure ? (val, 0.0) : (0.0, val)
            }
        }
        
        let fallback = numericPoints[0].y
        return stage.type == .pressure ? (fallback, 0.0) : (0.0, fallback)
    }

    /// Resolves a VariableOrValue into a concrete Double.
    private nonisolated func resolveNumericValue(_ val: VariableOrValue, variables: [Variable]) -> Double {
        switch val {
        case .value(let d):
            return d
        case .variable(let key):
            if let matched = variables.first(where: { $0.key == key || $0.name == key }) {
                return matched.value
            }
            return 0.0
        }
    }
}
