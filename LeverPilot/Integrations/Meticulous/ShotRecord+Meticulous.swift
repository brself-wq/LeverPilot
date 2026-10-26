//
//  ShotRecord+Meticulous.swift
//  LeverPilot
//

import Foundation
import MeticulousProfile

extension ShotRecord {
    /// Resolves the effective `MeticulousProfile.Profile` for Meticulous endpoints,
    /// preferring the immutable `profileSnapshot` captured during the shot,
    /// or synthesizing a compliant fallback.
    private nonisolated var resolvedMeticulousProfile: Profile {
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

    /// Formats the card title expected by companion apps (e.g. "Slinky • 36.2g (07:05 AM)").
    private nonisolated var formattedDisplayTitle: String {
        let timeFormatter = DateFormatter()
        timeFormatter.dateStyle = .none
        timeFormatter.timeStyle = .short
        let timeStr = timeFormatter.string(from: timestamp)
        return "\(profileName.isEmpty ? "Extraction" : profileName) • \(String(format: "%.1fg", finalWeight)) (\(timeStr))"
    }

    /// Maps a `ShotRecord` into a lightweight listing entry (data: nil) for `GET /api/v1/history`.
    public nonisolated func toMeticulousListingEntry(dbKey: Int = 1) -> MeticulousHistoryListingEntry {
        MeticulousHistoryListingEntry(
            id: id,
            dbKey: dbKey,
            time: Int64(timestamp.timeIntervalSince1970),
            name: formattedDisplayTitle,
            profile: resolvedMeticulousProfile
        )
    }

    /// Maps an immutable LeverPilot `ShotRecord` and its 10 Hz telemetry series
    /// into the canonical payload structure expected by Meticulous REST endpoints (`POST /api/v1/history`).
    public nonisolated func toMeticulousHistoryEntry(dbKey: Int = 1) -> MeticulousHistoryEntry {
        let telemetryPoints: [MeticulousDataPoint] = samples.map { sample in
            let elapsedMs = Int((sample.timestamp * 1000.0).rounded())
            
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
                status: "extracting",
                shot: telemetry,
                sensors: sensors
            )
        }

        return MeticulousHistoryEntry(
            id: id,
            dbKey: dbKey,
            // Strictly standard Unix epoch seconds (preserves 2026 date parity)
            time: Int64(timestamp.timeIntervalSince1970),
            name: formattedDisplayTitle,
            profile: resolvedMeticulousProfile,
            data: telemetryPoints
        )
    }
}
