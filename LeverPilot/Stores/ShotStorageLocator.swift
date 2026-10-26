//
//  ShotStorageLocator.swift
//  LeverPilot
//

import Foundation

public enum ShotStorageLocator: Sendable {
    public nonisolated static let subpath = "ShotLogs"
    private nonisolated static let kICloudSyncEnabled = "settings.isICloudSyncEnabled"

    public nonisolated static var isUbiquityAvailable: Bool {
        FileManager.default.ubiquityIdentityToken != nil
    }

    public nonisolated static var localShotLogsDirectory: URL {
        guard let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first else {
            fatalError("CRITICAL: Documents directory is unavailable.")
        }
        return docs.appendingPathComponent(subpath, isDirectory: true)
    }

    public nonisolated static var ubiquitousShotLogsDirectory: URL? {
        guard let containerURL = FileManager.default.url(forUbiquityContainerIdentifier: nil) else {
            return nil
        }
        return containerURL
            .appendingPathComponent("Documents", isDirectory: true)
            .appendingPathComponent(subpath, isDirectory: true)
    }

    public nonisolated static func activeDirectory(isICloudSyncEnabled: Bool? = nil) -> URL {
        let isEnabled: Bool
        if let explicit = isICloudSyncEnabled {
            isEnabled = explicit
        } else {
            isEnabled = UserDefaults.standard.object(forKey: kICloudSyncEnabled) as? Bool ?? true
        }

        if isEnabled && isUbiquityAvailable, let cloudURL = ubiquitousShotLogsDirectory {
            ensureDirectoryExists(at: cloudURL)
            return cloudURL
        }

        let localURL = localShotLogsDirectory
        ensureDirectoryExists(at: localURL)
        return localURL
    }

    public nonisolated static func ensureDirectoryExists(at url: URL) {
        if !FileManager.default.fileExists(atPath: url.path()) {
            try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        }
    }
}
