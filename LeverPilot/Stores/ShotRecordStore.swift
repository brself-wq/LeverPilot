//
//  ShotRecordStore.swift
//  LeverPilot
//

import Foundation
import Observation

/// Helper box that isolates legacy Foundation tokens and query lifecycle,
/// guaranteeing clean un-isolated deallocation in Swift 6.
private final class StorageObserverBox {
    var metadataQuery: NSMetadataQuery?
    var tokens: [NSObjectProtocol] = []
    
    deinit {
        tokens.forEach { NotificationCenter.default.removeObserver($0) }
        metadataQuery?.stop()
    }
}

@Observable
@MainActor
public final class ShotRecordStore {
    public enum StorageMode: Sendable {
        case disk(directory: URL? = nil)
        case inMemory
    }
    
    /// Real historical shot logs recorded from completed pulls.
    public var shotRecords: [ShotRecord] = []
    
    /// Bundled mock test fixtures reserved exclusively for simulator / desk debugging.
    /// In RELEASE builds, this is guaranteed to remain empty.
    public var mockScenarios: [ShotRecord] = []
    
    private let mode: StorageMode
    private let fileManager = FileManager.default
    private var shotLogsDirectory: URL?
    
    /// Tracks filenames currently loaded to avoid re-decoding existing files during metadata notifications.
    private var loadedFilenames = Set<String>()
    
    /// 1-to-1 map of on-disk filenames to ShotRecord IDs for robust external deletion pruning.
    private var filenameToRecordID: [String: String] = [:]
    
    /// Encapsulated notification tokens and metadata query.
    @ObservationIgnored
    private let observerBox = StorageObserverBox()

    public init(mode: StorageMode = .disk(), bundle: Bundle = .main) {
        self.mode = mode
        
        switch mode {
        case .disk(let customURL):
            if let customURL {
                // Unit tests / explicit custom directory remain synchronous
                self.shotLogsDirectory = customURL
                ensureDirectoryExists()
                loadAllScenarios(bundle: bundle)
                setupExternalObservers()
            } else {
                // Production launch: never block @MainActor on iCloud ubiquity resolution or disk I/O
                self.shotLogsDirectory = ShotStorageLocator.localShotLogsDirectory
                #if DEBUG
                loadDebugMockScenarios(bundle: bundle)
                #endif
                setupExternalObservers()
                Task { [weak self] in
                    await self?.bootstrapProductionStorage(resetExisting: false)
                }
            }
            
        case .inMemory:
            self.shotLogsDirectory = nil
            loadBundledOnly(bundle: bundle)
        }
    }
    
    // MARK: - Write Operations
    
    public func recordCompletedShot(_ shot: ShotRecord) throws {
        // Immediate @MainActor memory insert keeps HUD responsive
        shotRecords.insert(shot, at: 0)
        
        guard case .disk = mode, let dir = shotLogsDirectory else { return }
        
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withYear, .withMonth, .withDay, .withTime, .withDashSeparatorInDate]
        let dateString = formatter.string(from: shot.timestamp).replacingOccurrences(of: ":", with: "-")
        
        // Canonical ground truth format: .shotlog
        let filename = "shot_\(dateString)_\(shot.id.prefix(8)).shotlog"
        let fileURL = dir.appendingPathComponent(filename)
        
        loadedFilenames.insert(filename)
        filenameToRecordID[filename] = shot.id
        
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        
        let data = try encoder.encode(shot)
        
        // Synchronous coordinated atomic write guarantees deterministic persistence for tests and HUD
        let coordinator = NSFileCoordinator(filePresenter: nil)
        var coordError: NSError?
        var writeError: Error?
        
        coordinator.coordinate(writingItemAt: fileURL, options: .forReplacing, error: &coordError) { targetURL in
            do {
                try data.write(to: targetURL, options: .atomic)
            } catch {
                writeError = error
            }
        }
        
        if let writeError { throw writeError }
        if let coordError { throw coordError }
    }
    
    public func clearAllHistory() throws {
        shotRecords.removeAll()
        loadedFilenames.removeAll()
        filenameToRecordID.removeAll()
        guard case .disk = mode, let dir = shotLogsDirectory else { return }
        if fileManager.fileExists(atPath: dir.path()) {
            try fileManager.removeItem(at: dir)
            ensureDirectoryExists()
        }
    }
    
    public func deleteShot(withID id: String) throws {
        shotRecords.removeAll(where: { $0.id == id })
        guard case .disk = mode, let dir = shotLogsDirectory else { return }
        
        if let fileURLs = try? fileManager.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil) {
            for url in fileURLs where url.lastPathComponent.contains(id.prefix(8)) {
                let filename = url.lastPathComponent
                loadedFilenames.remove(filename)
                filenameToRecordID.removeValue(forKey: filename)
                
                let coordinator = NSFileCoordinator(filePresenter: nil)
                var coordError: NSError?
                coordinator.coordinate(writingItemAt: url, options: .forDeleting, error: &coordError) { targetURL in
                    try? FileManager.default.removeItem(at: targetURL)
                }
            }
        }
    }
    
    // MARK: - Initial Disk Loading
    
    public func loadAllScenarios(bundle: Bundle = .main) {
        // 1. Bundle Scenarios (Isolated for DEBUG simulation only)
        #if DEBUG
        loadDebugMockScenarios(bundle: bundle)
        #else
        self.mockScenarios = []
        #endif
        
        // 2. Real User Shot Logs from Active Directory (Dual-Reader: .shotlog + legacy .json)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        
        var recorded: [ShotRecord] = []
        var filenames = Set<String>()
        var idMap: [String: String] = [:]
        
        if case .disk = mode, let dir = shotLogsDirectory,
           let logURLs = try? fileManager.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil) {
            for url in logURLs where url.lastPathComponent.hasPrefix("shot_") {
                let ext = url.pathExtension.lowercased()
                guard ext == "shotlog" || ext == "json" else { continue }
                
                if let values = try? url.resourceValues(forKeys: [.isUbiquitousItemKey, .ubiquitousItemDownloadingStatusKey]),
                   values.isUbiquitousItem == true,
                   values.ubiquitousItemDownloadingStatus == .notDownloaded {
                    try? fileManager.startDownloadingUbiquitousItem(at: url)
                    continue
                }
                
                if let data = try? Data(contentsOf: url),
                   let raw = try? decoder.decode(ShotRecord.self, from: data) {
                    recorded.append(raw)
                    filenames.insert(url.lastPathComponent)
                    idMap[url.lastPathComponent] = raw.id
                }
            }
        }
        
        self.loadedFilenames = filenames
        self.filenameToRecordID = idMap
        self.shotRecords = recorded.sorted { $0.timestamp > $1.timestamp }
    }
    
    private func loadBundledOnly(bundle: Bundle) {
        loadAllScenarios(bundle: bundle)
    }
    
    #if DEBUG
    private func loadDebugMockScenarios(bundle: Bundle) {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        var bundled: [ShotRecord] = []
        if let urls = bundle.urls(forResourcesWithExtension: "json", subdirectory: nil) {
            for url in urls {
                if let data = try? Data(contentsOf: url),
                   let raw = try? decoder.decode(ShotRecord.self, from: data) {
                    let continuous = Self.expandKeyframesTo10Hz(samples: raw.samples)
                    bundled.append(raw.updatingSamples(continuous))
                }
            }
        }
        self.mockScenarios = bundled
    }
    #endif
    
    private func bootstrapProductionStorage(resetExisting: Bool) async {
        let result = await Task.detached(priority: .userInitiated) { () -> (dir: URL, records: [ShotRecord], filenames: Set<String>, idMap: [String: String]) in
            let fm = FileManager()
            
            // Legacy silent migration: Application Support -> Documents/ShotLogs
            if let legacyAppSupport = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first {
                let oldDir = legacyAppSupport.appendingPathComponent("ShotLogs", isDirectory: true)
                let targetLocal = ShotStorageLocator.localShotLogsDirectory
                if fm.fileExists(atPath: oldDir.path()) && !fm.fileExists(atPath: targetLocal.path()) {
                    try? fm.moveItem(at: oldDir, to: targetLocal)
                }
            }
            
            let activeDir = ShotStorageLocator.activeDirectory()
            ShotStorageLocator.ensureDirectoryExists(at: activeDir)
            
            if let ubiquitousDir = ShotStorageLocator.ubiquitousShotLogsDirectory,
               activeDir.path() == ubiquitousDir.path() {
                Self.reconcileUnion(from: ShotStorageLocator.localShotLogsDirectory, to: activeDir, using: fm)
            }
            
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            var recorded: [ShotRecord] = []
            var filenames = Set<String>()
            var idMap: [String: String] = [:]
            
            if let logURLs = try? fm.contentsOfDirectory(
                at: activeDir,
                includingPropertiesForKeys: [.isUbiquitousItemKey, .ubiquitousItemDownloadingStatusKey]
            ) {
                for url in logURLs where url.lastPathComponent.hasPrefix("shot_") {
                    let ext = url.pathExtension.lowercased()
                    guard ext == "shotlog" || ext == "json" else { continue }
                    
                    // Never block read() on an un-downloaded iCloud stub; let NSMetadataQuery ingest once downloaded
                    if let values = try? url.resourceValues(forKeys: [.isUbiquitousItemKey, .ubiquitousItemDownloadingStatusKey]),
                       values.isUbiquitousItem == true,
                       values.ubiquitousItemDownloadingStatus == .notDownloaded {
                        try? fm.startDownloadingUbiquitousItem(at: url)
                        continue
                    }
                    
                    if let data = try? Data(contentsOf: url),
                       let raw = try? decoder.decode(ShotRecord.self, from: data) {
                        recorded.append(raw)
                        filenames.insert(url.lastPathComponent)
                        idMap[url.lastPathComponent] = raw.id
                    }
                }
            }
            
            return (activeDir, recorded, filenames, idMap)
        }.value
        
        self.shotLogsDirectory = result.dir
        
        if resetExisting {
            self.loadedFilenames = result.filenames
            self.filenameToRecordID = result.idMap
            self.shotRecords = result.records.sorted { $0.timestamp > $1.timestamp }
        } else {
            for filename in result.filenames {
                self.loadedFilenames.insert(filename)
            }
            for (filename, id) in result.idMap {
                self.filenameToRecordID[filename] = id
            }
            for record in result.records where !self.shotRecords.contains(where: { $0.id == record.id }) {
                self.shotRecords.append(record)
            }
            self.shotRecords.sort { $0.timestamp > $1.timestamp }
        }
        
        setupUbiquitousQueryIfNeeded()
    }
    
    private func ensureDirectoryExists() {
        guard let dir = shotLogsDirectory else { return }
        ShotStorageLocator.ensureDirectoryExists(at: dir)
    }
    
    // MARK: - Reactive Ubiquity Ingestion & Pruning
    
    private func setupUbiquitousQueryIfNeeded() {
        guard case .disk(let customURL) = mode, customURL == nil,
              let ubiquitousDir = ShotStorageLocator.ubiquitousShotLogsDirectory,
              let currentDir = shotLogsDirectory,
              currentDir.path() == ubiquitousDir.path() else {
            observerBox.metadataQuery?.stop()
            observerBox.metadataQuery = nil
            return
        }
        
        guard observerBox.metadataQuery == nil else { return }
        
        let query = NSMetadataQuery()
        query.searchScopes = [NSMetadataQueryUbiquitousDocumentsScope]
        
        let key = NSMetadataItemFSNameKey
        query.predicate = NSPredicate(
            format: "(%K LIKE 'shot_*.shotlog') OR (%K LIKE '*shot_*.shotlog.icloud') OR (%K LIKE 'shot_*.json') OR (%K LIKE '*shot_*.json.icloud')",
            key, key, key, key
        )
        query.operationQueue = .main
        
        let didFinish = NotificationCenter.default.addObserver(
            forName: .NSMetadataQueryDidFinishGathering,
            object: query,
            queue: .main
        ) { [weak self] note in
            MainActor.assumeIsolated {
                self?.handleMetadataQueryResults(notification: note)
            }
        }
        
        let didUpdate = NotificationCenter.default.addObserver(
            forName: .NSMetadataQueryDidUpdate,
            object: query,
            queue: .main
        ) { [weak self] note in
            MainActor.assumeIsolated {
                self?.handleMetadataQueryResults(notification: note)
            }
        }
        
        observerBox.tokens.append(contentsOf: [didFinish, didUpdate])
        observerBox.metadataQuery = query
        query.start()
    }
    
    private func handleMetadataQueryResults(notification: Notification? = nil) {
        guard let query = observerBox.metadataQuery else { return }
        query.disableUpdates()
        defer { query.enableUpdates() }
        
        // 1. Reactive Pruning: Handle external deletions (Files.app / Finder)
        if let removedItems = notification?.userInfo?[NSMetadataQueryUpdateRemovedItemsKey] as? [NSMetadataItem] {
            var removedIDs = Set<String>()
            for item in removedItems {
                if let url = item.value(forAttribute: NSMetadataItemURLKey) as? URL {
                    let filename = url.lastPathComponent
                    loadedFilenames.remove(filename)
                    if let recordID = filenameToRecordID[filename] {
                        removedIDs.insert(recordID)
                        filenameToRecordID.removeValue(forKey: filename)
                    }
                }
            }
            if !removedIDs.isEmpty {
                self.shotRecords.removeAll { record in
                    removedIDs.contains(record.id)
                }
            }
        }
        
        // 2. Hydration & Candidate Collection
        guard let items = query.results as? [NSMetadataItem] else { return }
        var candidateURLs: [URL] = []
        
        for item in items {
            guard let url = item.value(forAttribute: NSMetadataItemURLKey) as? URL else { continue }
            let filename = url.lastPathComponent
            
            // macOS/iOS Dataless Stub Defense: Hydrate placeholders instead of blocking read()
            if filename.hasSuffix(".icloud") || filename.hasPrefix(".") {
                try? fileManager.startDownloadingUbiquitousItem(at: url)
                continue
            }
            
            if let values = try? url.resourceValues(forKeys: [.isUbiquitousItemKey, .ubiquitousItemDownloadingStatusKey]),
               values.isUbiquitousItem == true,
               values.ubiquitousItemDownloadingStatus == .notDownloaded {
                try? fileManager.startDownloadingUbiquitousItem(at: url)
                continue
            }
            
            let ext = url.pathExtension.lowercased()
            if (ext == "shotlog" || ext == "json"),
               filename.hasPrefix("shot_"),
               !loadedFilenames.contains(filename) {
                candidateURLs.append(url)
            }
        }
        
        guard !candidateURLs.isEmpty else { return }
        
        // 3. Batched Background Decode (Protects 10 Hz telemetry HUD from hitching)
        Task.detached(priority: .utility) {
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            
            var newRecords: [ShotRecord] = []
            var ingestedMap: [String: String] = [:]
            
            for url in candidateURLs {
                if let data = try? Data(contentsOf: url),
                   let record = try? decoder.decode(ShotRecord.self, from: data) {
                    newRecords.append(record)
                    ingestedMap[url.lastPathComponent] = record.id
                }
            }
            
            guard !newRecords.isEmpty else { return }
            
            // Freeze immutable Sendable copies before sending across isolation boundary
            let frozenRecords = newRecords
            let frozenMap = ingestedMap
            
            await MainActor.run { [weak self] in
                guard let self = self else { return }
                for (filename, recordID) in frozenMap {
                    self.loadedFilenames.insert(filename)
                    self.filenameToRecordID[filename] = recordID
                }
                for record in frozenRecords {
                    if !self.shotRecords.contains(where: { $0.id == record.id }) {
                        self.shotRecords.append(record)
                    }
                }
                // Sort ONCE across the entire batch
                self.shotRecords.sort { $0.timestamp > $1.timestamp }
            }
        }
    }
    
    // MARK: - Dynamic Configuration & Identity Observers
    
    private func setupExternalObservers() {
        guard case .disk(let customURL) = mode, customURL == nil else { return }
        
        let settingsObserver = NotificationCenter.default.addObserver(
            forName: UserDefaults.didChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.evaluateStorageDestination()
            }
        }
        
        let identityObserver = NotificationCenter.default.addObserver(
            forName: NSNotification.Name.NSUbiquityIdentityDidChange,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.evaluateStorageDestination()
            }
        }
        
        observerBox.tokens.append(contentsOf: [settingsObserver, identityObserver])
    }
    
    private func evaluateStorageDestination() {
        guard case .disk(let customURL) = mode, customURL == nil else { return }
        
        Task { [weak self] in
            let targetDir = await Task.detached(priority: .utility) {
                ShotStorageLocator.activeDirectory()
            }.value
            
            guard let self, targetDir.path() != self.shotLogsDirectory?.path() else { return }
            
            self.observerBox.tokens.removeAll()
            self.observerBox.metadataQuery?.stop()
            self.observerBox.metadataQuery = nil
            await self.bootstrapProductionStorage(resetExisting: true)
            self.setupExternalObservers()
        }
    }
    
    // MARK: - Non-Destructive Union Reconciliation
    
    private nonisolated static func reconcileUnion(from sourceDir: URL, to destinationDir: URL, using fm: FileManager) {
        guard let localFiles = try? fm.contentsOfDirectory(at: sourceDir, includingPropertiesForKeys: nil) else {
            return
        }
        
        for file in localFiles where file.lastPathComponent.hasPrefix("shot_") {
            let ext = file.pathExtension.lowercased()
            guard ext == "shotlog" || ext == "json" else { continue }
            
            let destFile = destinationDir.appendingPathComponent(file.lastPathComponent)
            if !fm.fileExists(atPath: destFile.path()) {
                let coordinator = NSFileCoordinator(filePresenter: nil)
                var error: NSError?
                coordinator.coordinate(writingItemAt: destFile, options: .forReplacing, error: &error) { writeURL in
                    try? fm.copyItem(at: file, to: writeURL)
                }
            }
        }
    }
    
    // MARK: - Simulation Utilities
    
    public static func expandKeyframesTo10Hz(samples: [ShotSample]) -> [ShotSample] {
        guard samples.count > 1 else { return samples }
        var continuous: [ShotSample] = []
        for i in 0..<(samples.count - 1) {
            let s0 = samples[i]
            let s1 = samples[i + 1]
            let dt = s1.timestamp - s0.timestamp
            if dt <= 0.15 {
                continuous.append(s0)
            } else {
                let steps = max(1, Int((dt / 0.1).rounded()))
                for step in 0..<steps {
                    let progress = Double(step) / Double(steps)
                    let rawTime = s0.timestamp + (progress * dt)
                    let t = (rawTime * 10).rounded() / 10
                    let p = s0.pressure + progress * (s1.pressure - s0.pressure)
                    let f = s0.flow + progress * (s1.flow - s0.flow)
                    let w = s0.weight + progress * (s1.weight - s0.weight)
                    continuous.append(ShotSample(timestamp: t, pressure: p, flow: f, weight: w, targetPressure: s0.targetPressure, targetFlow: s0.targetFlow, stageIndex: s0.stageIndex))
                }
            }
        }
        if let last = samples.last { continuous.append(last) }
        return continuous
    }
}

private extension ShotRecord {
    func updatingSamples(_ newSamples: [ShotSample]) -> ShotRecord {
        ShotRecord(
            id: self.id,
            profileId: self.profileId,
            profileName: self.profileName,
            profileSnapshot: self.profileSnapshot,
            timestamp: self.timestamp,
            duration: self.duration,
            finalWeight: self.finalWeight,
            doseWeight: self.doseWeight,
            targetWeight: self.targetWeight,
            brewTemperature: self.brewTemperature,
            isAborted: self.isAborted,
            samples: newSamples
        )
    }
}
