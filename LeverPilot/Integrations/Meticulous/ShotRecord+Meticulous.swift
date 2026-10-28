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

    /// Clean, spec-compliant shot name matching the profile name.
    private nonisolated var cleanShotName: String {
        if !profileName.isEmpty {
            return profileName
        }
        if let snapshotName = profileSnapshot?.name, !snapshotName.isEmpty {
            return snapshotName
        }
        return "Extraction"
    }

    /// Maps a `ShotRecord` into a lightweight listing entry (data: nil) for `GET /api/v1/history`.
    public nonisolated func toMeticulousListingEntry(
        dbKey: Int = 1,
        catalog: [Profile] = []
    ) -> MeticulousHistoryListingEntry {
        let resolvedProfile = resolvedMeticulousProfile(from: catalog)
        return MeticulousHistoryListingEntry(
            id: id,
            dbKey: dbKey,
            time: Int64(timestamp.timeIntervalSince1970),
            name: cleanShotName,
            profile: resolvedProfile
        )
    }

    /// Maps an immutable LeverPilot `ShotRecord` and its 10 Hz telemetry series
    /// into the canonical payload structure expected by Meticulous REST endpoints (`POST /api/v1/history`).
    public nonisolated func toMeticulousHistoryEntry(
        dbKey: Int = 1,
        catalog: [Profile] = []
    ) -> MeticulousHistoryEntry {
        let resolvedProfile = resolvedMeticulousProfile(from: catalog)
        let stages = resolvedProfile.stages
        
        let telemetryPoints: [MeticulousDataPoint] = samples.map { sample in
            let elapsedMs = Int((sample.timestamp * 1000.0).rounded())
            
            let stageStatus: String
            if stages.indices.contains(sample.stageIndex) {
                stageStatus = stages[sample.stageIndex].name
            } else if let firstStage = stages.first {
                stageStatus = firstStage.name
            } else {
                stageStatus = "extracting"
            }
            
            let telemetry = MeticulousShotTelemetry(
                pressure: sample.pressure,
                flow: sample.flow,
                weight: sample.weight,
                temperature: brewTemperature,
                gravimetricFlow: sample.flow
            )
            
            let sensors = MeticulousDataPointSensors(
                temperature: brewTemperature,
                pressure: sample.pressure
            )
            
            return MeticulousDataPoint(
                time: elapsedMs,
                status: stageStatus,
                shot: telemetry,
                sensors: sensors
            )
        }

        return MeticulousHistoryEntry(
            id: id,
            dbKey: dbKey,
            // Strictly standard Unix epoch seconds (preserves 2026 date parity)
            time: Int64(timestamp.timeIntervalSince1970),
            name: cleanShotName,
            profile: resolvedProfile,
            data: telemetryPoints
        )
    }
}
