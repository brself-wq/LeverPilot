//
//  MeticulousServer.swift
//  LeverPilot
//

import Foundation
import Network
import MeticulousProfile

/// Actor-isolated HTTP & Socket.IO loopback/LAN server emulating the Meticulous machine API.
/// Serves shot history and profiles directly from memory or disk with strict read-only protection.
public actor MeticulousServer {
    public static let shared = MeticulousServer()

    public typealias ProfileProvider = @Sendable () async -> [Profile]
    public typealias ShotProvider = @Sendable () async -> [ShotRecord]

    public private(set) var isRunning: Bool = false
    public private(set) var serverPort: UInt16 = 8080

    private var isStarting: Bool = false
    private var listener: NWListener?
    private var activeSessionId: String = "bb123"
    private var hasAckedSocketIONamespace: Bool = false
    private var socketIOPollCount: Int = 0
    private var explicitlyLoadedProfileId: String? = nil
    private var profileProvider: ProfileProvider?
    private var shotProvider: ShotProvider?

    private init() {}

    // MARK: - Configuration & Lifecycle

    public func configure(
        port: Int,
        isEnabled: Bool,
        isTraceLoggingEnabled: Bool,
        profileProvider: ProfileProvider? = nil,
        shotProvider: ShotProvider? = nil
    ) {
        MeticulousTraceLogger.isEnabled = isTraceLoggingEnabled
        self.profileProvider = profileProvider
        self.shotProvider = shotProvider
        let targetPort = UInt16(clamping: port)
        
        guard isEnabled else {
            self.isStarting = false
            if isRunning || listener != nil {
                stop()
            }
            Task { @MainActor in
                MeticulousTransponder.shared.setDisabled()
            }
            return
        }

        if serverPort == targetPort && (isRunning || isStarting) {
            MeticulousTraceLogger.log("[Server] configure ignored: already \(isRunning ? "running" : "starting") on port \(port)")
            return
        }

        MeticulousTraceLogger.log("[Server] configure(port: \(port), enabled: \(isEnabled)) - starting listener")
        self.isStarting = true
        start(port: targetPort)
    }

    public func start(port: UInt16 = 8080) {
        stop()
        self.isStarting = true
        self.serverPort = port
        self.hasAckedSocketIONamespace = false
        self.socketIOPollCount = 0
        self.explicitlyLoadedProfileId = nil
        MeticulousTraceLogger.log("[Server] Starting listener on port \(port)...")

        do {
            let nwPort = NWEndpoint.Port(rawValue: port)!
            let params = NWParameters.tcp
            params.allowLocalEndpointReuse = true

            let newListener = try NWListener(using: params, on: nwPort)
            
            newListener.stateUpdateHandler = { [weak self] state in
                Task { [weak self] in
                    await self?.handleStateUpdate(state, port: port)
                }
            }

            newListener.newConnectionHandler = { [weak self] connection in
                Task { [weak self] in
                    await self?.handleNewConnection(connection)
                }
            }

            newListener.start(queue: .global(qos: .userInteractive))
            self.listener = newListener
            
            Task { @MainActor in
                MeticulousTransponder.shared.setStandby()
            }
        } catch {
            self.isStarting = false
            self.isRunning = false
            MeticulousTraceLogger.log("[Server] ERROR: Failed to bind NWListener on \(port): \(error)")
        }
    }

    public func stop() {
        self.isStarting = false
        MeticulousTraceLogger.log("[Server] Stopping listener (was running: \(isRunning))...")
        listener?.cancel()
        listener = nil
        isRunning = false
        hasAckedSocketIONamespace = false
        socketIOPollCount = 0
        explicitlyLoadedProfileId = nil
        Task { @MainActor in
            MeticulousTransponder.shared.setDisabled()
        }
    }

    #if DEBUG
    public func simulateClientActivity() {
        Task { @MainActor in
            MeticulousTransponder.shared.recordActivity()
        }
    }
    #endif

    // MARK: - Internal Connection Handling

    private func handleStateUpdate(_ state: NWListener.State, port: UInt16) {
        switch state {
        case .ready:
            self.isStarting = false
            self.isRunning = true
            MeticulousTraceLogger.log("[Server] NWListener READY on 127.0.0.1:\(port)")
            Task { @MainActor in
                MeticulousTransponder.shared.setStandby()
            }
        case .waiting(let error):
            self.isStarting = false
            self.isRunning = false
            MeticulousTraceLogger.log("[Server] NWListener WAITING: \(error)")
        case .failed(let error):
            self.isStarting = false
            self.isRunning = false
            self.listener = nil
            MeticulousTraceLogger.log("[Server] NWListener FAILED: \(error)")
            Task { @MainActor in
                MeticulousTransponder.shared.setDisabled()
            }
        case .cancelled:
            self.isStarting = false
            self.isRunning = false
            self.listener = nil
            MeticulousTraceLogger.log("[Server] NWListener CANCELLED")
            Task { @MainActor in
                MeticulousTransponder.shared.setDisabled()
            }
        default:
            self.isStarting = false
            self.isRunning = false
        }
    }

    private func handleNewConnection(_ connection: NWConnection) {
        let endpoint = "\(connection.endpoint)"
        MeticulousTraceLogger.log("[Connection] Client knocked: accepted from \(endpoint)")

        connection.stateUpdateHandler = { state in
            switch state {
            case .ready:
                MeticulousTraceLogger.log("[Connection \(endpoint)] State -> READY")
            case .waiting(let error):
                MeticulousTraceLogger.log("[Connection \(endpoint)] State -> WAITING: \(error)")
            case .failed(let error):
                MeticulousTraceLogger.log("[Connection \(endpoint)] State -> FAILED: \(error)")
            case .cancelled:
                MeticulousTraceLogger.log("[Connection \(endpoint)] State -> CANCELLED")
            default:
                break
            }
        }

        connection.start(queue: .global(qos: .userInteractive))
        accumulateRequestData(connection: connection, endpoint: endpoint, buffer: Data())
    }

    private nonisolated func accumulateRequestData(connection: NWConnection, endpoint: String, buffer: Data) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 65536) { [weak self] newData, _, isComplete, error in
            Task { [weak self] in
                guard let self = self else { return }

                var currentBuffer = buffer
                if let newData = newData, !newData.isEmpty {
                    currentBuffer.append(newData)
                }

                if let error = error {
                    MeticulousTraceLogger.log("[Connection \(endpoint)] Read error: \(error)")
                    connection.cancel()
                    return
                }

                guard let requestString = String(data: currentBuffer, encoding: .utf8) else {
                    if isComplete {
                        connection.cancel()
                    }
                    return
                }

                if let delimiterRange = requestString.range(of: "\r\n\r\n") {
                    let headerString = String(requestString[..<delimiterRange.lowerBound])
                    let expectedBodyLength = self.parseContentLength(from: headerString)
                    
                    let bodyStartIndex = delimiterRange.upperBound
                    let receivedBodyLength = requestString[bodyStartIndex...].utf8.count

                    if receivedBodyLength >= expectedBodyLength || isComplete {
                        await self.processIncomingRequest(
                            connection: connection,
                            endpoint: endpoint,
                            requestString: requestString
                        )
                        return
                    }
                }

                if isComplete {
                    await self.processIncomingRequest(
                        connection: connection,
                        endpoint: endpoint,
                        requestString: requestString
                    )
                } else {
                    self.accumulateRequestData(connection: connection, endpoint: endpoint, buffer: currentBuffer)
                }
            }
        }
    }

    private nonisolated func parseContentLength(from headers: String) -> Int {
        for line in headers.components(separatedBy: "\r\n") {
            let lower = line.lowercased()
            if lower.hasPrefix("content-length:") {
                let parts = line.components(separatedBy: ":")
                if parts.count >= 2,
                   let len = Int(parts[1].trimmingCharacters(in: .whitespacesAndNewlines)) {
                    return len
                }
            }
        }
        return 0
    }

    private func processIncomingRequest(connection: NWConnection, endpoint: String, requestString: String) async {
        let responseData = await route(request: requestString, endpoint: endpoint)
        
        connection.send(
            content: responseData,
            contentContext: .finalMessage,
            isComplete: true,
            completion: .contentProcessed({ sendError in
                if let sendError = sendError {
                    MeticulousTraceLogger.log("[Connection \(endpoint)] Send error: \(sendError)")
                    connection.cancel()
                } else {
                    MeticulousTraceLogger.log("[Connection \(endpoint)] Send finished cleanly (\(responseData.count) bytes)")
                }
            })
        )
    }

    // MARK: - HTTP & Socket.IO Routing

    private func route(request: String, endpoint: String) async -> Data {
        let lines = request.components(separatedBy: "\r\n")
        guard let firstLine = lines.first, !firstLine.isEmpty else {
            return httpResponse(statusCode: 400, text: "Bad Request")
        }

        let parts = firstLine.components(separatedBy: " ")
        guard parts.count >= 2 else {
            return httpResponse(statusCode: 400, text: "Bad Request")
        }

        let method = parts[0]
        let rawPath = parts[1]
        
        let urlComponents = URLComponents(string: "http://localhost" + rawPath)
        let path = urlComponents?.path ?? rawPath

        if method == "POST", let body = extractHttpBody(from: request), let bodyStr = String(data: body, encoding: .utf8) {
            MeticulousTraceLogger.log("[HTTP \(endpoint)] >>> \(firstLine) [Body: \(bodyStr.prefix(200))]")
        } else {
            MeticulousTraceLogger.log("[HTTP \(endpoint)] >>> \(firstLine)")
        }

        Task { @MainActor in
            MeticulousTransponder.shared.recordActivity()
        }

        // 1. CORS Preflight
        if method == "OPTIONS" {
            return corsPreflightResponse()
        }
        
        // 2. Engine.IO / Socket.IO Handshake & Heartbeat
        if path.hasPrefix("/socket.io/") {
            if method == "POST" {
                let body = extractHttpBody(from: request).flatMap { String(data: $0, encoding: .utf8) }
                if body == "2" {
                    return httpResponse(statusCode: 200, text: "3")
                }
                return httpResponse(statusCode: 200, text: "ok")
            }

            if !rawPath.contains("sid=") {
                self.activeSessionId = "bb\(Int.random(in: 1000...9999))"
                self.hasAckedSocketIONamespace = false
                self.socketIOPollCount = 0
                MeticulousTraceLogger.log("[HTTP \(endpoint)] <<< 200 Open Packet (sid=\(activeSessionId))")
                let openPacket = "0{\"sid\":\"\(activeSessionId)\",\"upgrades\":[],\"pingInterval\":25000,\"pingTimeout\":20000,\"maxPayload\":1000000}"
                return httpResponse(statusCode: 200, text: openPacket)
            }

            if !self.hasAckedSocketIONamespace {
                self.hasAckedSocketIONamespace = true
                MeticulousTraceLogger.log("[HTTP \(endpoint)] <<< 200 Socket.IO Connect (40)")
                return httpResponse(statusCode: 200, text: "40{\"sid\":\"\(activeSessionId)\"}")
            } else {
                try? await Task.sleep(nanoseconds: 2_500_000_000)
                self.socketIOPollCount += 1

                if self.socketIOPollCount % 8 == 0 {
                    MeticulousTraceLogger.log("[HTTP \(endpoint)] <<< 200 Delivering Heartbeat Ping (2)")
                    return httpResponse(statusCode: 200, text: "2")
                }

                if self.socketIOPollCount % 2 == 1 {
                    let lastProfile = await resolveLastActiveProfile()
                    let status = MeticulousStatusData(
                        profile: lastProfile?.name ?? "Default Profile",
                        loadedProfile: lastProfile?.name ?? "Default Profile",
                        id: lastProfile?.id ?? "default-lever-01"
                    )
                    if let data = try? JSONEncoder().encode(status),
                       let json = String(data: data, encoding: .utf8) {
                        return httpResponse(statusCode: 200, text: "42[\"status\",\(json)]")
                    }
                } else {
                    let sensors = MeticulousSensorData()
                    if let data = try? JSONEncoder().encode(sensors),
                       let json = String(data: data, encoding: .utf8) {
                        return httpResponse(statusCode: 200, text: "42[\"sensors\",\(json)]")
                    }
                }
                return httpResponse(statusCode: 200, text: "6")
            }
        }

        // 3. Machine State & Device Info
        if path.hasPrefix("/api/v1/machine") {
            let info = MeticulousDeviceInfo()
            if let encoded = try? JSONEncoder().encode(info),
               let jsonString = String(data: encoded, encoding: .utf8) {
                return httpResponse(statusCode: 200, json: jsonString)
            }
        }

        // 3b. Machine Settings Contract
        if path.hasPrefix("/api/v1/settings") {
            let settings = MeticulousSettings()
            if let encoded = try? JSONEncoder().encode(settings),
               let jsonString = String(data: encoded, encoding: .utf8) {
                return httpResponse(statusCode: 200, json: jsonString)
            }
        }
        
        // 4a. Live Current Extraction Introspection
        if path.hasPrefix("/api/v1/history/current") {
            return httpResponse(statusCode: 200, json: "null")
        }
        
        // 4b. Dynamic History Statistics
        if path.hasPrefix("/api/v1/history/stats") {
            let allShots = await resolveActiveShots()
            var countsByProfile: [String: Int] = [:]
            for s in allShots {
                countsByProfile[s.profileName, default: 0] += 1
            }
            let profileStats = countsByProfile.map { name, count in
                MeticulousProfileStat(name: name, count: count, profileVersions: 1)
            }.sorted { $0.count > $1.count }
            
            let stats = MeticulousHistoryStats(totalSavedShots: allShots.count, byProfile: profileStats)
            if let encoded = try? JSONEncoder().encode(stats),
               let jsonString = String(data: encoded, encoding: .utf8) {
                return httpResponse(statusCode: 200, json: jsonString)
            }
            return httpResponse(statusCode: 200, json: "{\"totalSavedShots\":0,\"byProfile\":[]}")
        }
        
        // 4c. Historical Text Search Endpoint
        if path.hasPrefix("/api/v1/history/search") {
            let searchFilter = urlComponents?.queryItems?.first(where: { $0.name == "query" })?.value?.lowercased() ?? ""
            let allShots = await resolveActiveShots()
            let catalog = await resolveActiveProfiles()
            let matched = allShots.filter { shot in
                if searchFilter.isEmpty { return true }
                return shot.profileName.lowercased().contains(searchFilter) || shot.id.lowercased().contains(searchFilter)
            }
            let listingEntries = matched.map { record in
                let stableKey = (allShots.firstIndex(where: { $0.id == record.id }) ?? 0) + 1
                return record.toMeticulousListingEntry(dbKey: stableKey, catalog: catalog)
            }
            let response = MeticulousHistoryListingResponse(history: listingEntries)
            if let encoded = try? JSONEncoder().encode(response),
               let jsonString = String(data: encoded, encoding: .utf8) {
                return httpResponse(statusCode: 200, json: jsonString)
            }
        }
        
        // 4d. Last Completed Shot
        if path.hasPrefix("/api/v1/history/last") {
            let allShots = await resolveActiveShots()
            let catalog = await resolveActiveProfiles()
            if let lastShot = allShots.first {
                let entry = lastShot.toMeticulousHistoryEntry(dbKey: 1, catalog: catalog)
                if let encoded = try? JSONEncoder().encode(entry),
                   let jsonString = String(data: encoded, encoding: .utf8) {
                    return httpResponse(statusCode: 200, json: jsonString)
                }
            }
            return httpResponse(statusCode: 200, json: "null")
        }
        
        // 4e. Shot Rating Safe No-Op Stubs
        if path.hasPrefix("/api/v1/history/rating") {
            let shotId = path.components(separatedBy: "/").last ?? "1"
            let stubResponse = "{\"status\":\"ok\",\"shot_id\":\(shotId),\"rating\":null}"
            return httpResponse(statusCode: 200, json: stubResponse)
        }
        
        // 4f. Full History Query & Ingestion Engine (Canonical shot_database.py & history.py)
        if path.hasPrefix("/api/v1/history") {
            let allShots = await resolveActiveShots()
            let catalog = await resolveActiveProfiles()
            let queryItems = urlComponents?.queryItems
            
            // Canonical Python SearchParams default is dump_data = True
            var dumpDataParam: Bool = true
            var maxResultsParam: Int? = nil
            var requestedIDs: [MeticulousQueryID]? = nil
            var startDateParam: String? = nil
            var endDateParam: String? = nil
            var textQueryParam: String? = nil
            var sortParam: String? = nil
            
            // Query parameters parse
            if let dd = queryItems?.first(where: { $0.name == "dump_data" })?.value {
                dumpDataParam = !(dd.lowercased() == "false" || dd == "0")
            }
            if let maxStr = queryItems?.first(where: { $0.name == "max_results" || $0.name == "limit" })?.value {
                maxResultsParam = Int(maxStr)
            }
            let urlIds = queryItems?.filter { $0.name == "ids[]" || $0.name == "ids" }.compactMap { $0.value }
            if let urlIds = urlIds, !urlIds.isEmpty {
                requestedIDs = urlIds.map { raw in
                    if let intId = Int(raw) { return .int(intId) }
                    return .string(raw)
                }
            }
            
            // Body parameters parse (POST)
            if method == "POST", let bodyData = extractHttpBody(from: request), !bodyData.isEmpty {
                if let rawIds = try? JSONDecoder().decode([MeticulousQueryID].self, from: bodyData) {
                    requestedIDs = rawIds
                } else if let params = try? JSONDecoder().decode(MeticulousHistoryQueryParams.self, from: bodyData) {
                    if let d = params.dumpData { dumpDataParam = d }
                    if let m = params.maxResults { maxResultsParam = m }
                    if let ids = params.ids { requestedIDs = ids }
                    if let s = params.startDate { startDateParam = s }
                    if let e = params.endDate { endDateParam = e }
                    if let q = params.query { textQueryParam = q }
                    if let st = params.sort { sortParam = st }
                } else {
                    let isValidJson = (try? JSONSerialization.jsonObject(with: bodyData)) != nil
                    let statusCode = isValidJson ? 422 : 400
                    let errorMsg = isValidJson ? "Validation error" : "Invalid JSON"
                    return httpResponse(statusCode: statusCode, json: "{\"error\":\"\(errorMsg)\"}")
                }
            }

            let stableKeyById: [String: Int] = Dictionary(
                allShots.enumerated().map { ($0.element.id, $0.offset + 1) },
                uniquingKeysWith: { first, _ in first }
            )
            var candidates = allShots
            
            if let ids = requestedIDs, !ids.isEmpty {
                let intSet = Set(ids.compactMap { id -> Int? in
                    if case .int(let k) = id { return k }
                    return nil
                })
                let strSet = Set(ids.compactMap { id -> String? in
                    if case .string(let s) = id { return s.lowercased() }
                    return nil
                })
                candidates = candidates.filter { record in
                    let stableKey = stableKeyById[record.id] ?? 0
                    if intSet.contains(stableKey) || intSet.contains(Int(record.id) ?? Int.min) {
                        return true
                    }
                    let lowerID = record.id.lowercased()
                    return strSet.contains(lowerID) || strSet.contains(String(lowerID.prefix(8)))
                }
            }
            if let startStr = startDateParam, let startDate = parseDateFilter(startStr) {
                candidates = candidates.filter { $0.timestamp >= startDate }
            }
            if let endStr = endDateParam, let endDate = parseDateFilter(endStr) {
                candidates = candidates.filter { $0.timestamp <= endDate }
            }
            if let textQuery = textQueryParam?.lowercased(), !textQuery.isEmpty {
                candidates = candidates.filter {
                    $0.profileName.lowercased().contains(textQuery) || $0.id.lowercased().contains(textQuery)
                }
            }
            
            if sortParam == "asc" {
                candidates.sort { $0.timestamp < $1.timestamp }
            } else {
                candidates.sort { $0.timestamp > $1.timestamp }
            }
            
            let finalSlice: ArraySlice<ShotRecord>
            if let maxResults = maxResultsParam {
                finalSlice = maxResults <= 0 ? candidates[...] : candidates.prefix(maxResults)
            } else {
                finalSlice = candidates.prefix(20)
            }
            
            if dumpDataParam {
                let detailed = finalSlice.map { record in
                    let stableKey = stableKeyById[record.id] ?? 1
                    return record.toMeticulousHistoryEntry(dbKey: stableKey, catalog: catalog)
                }
                let response = MeticulousHistoryResponse(history: detailed)
                if let encoded = try? JSONEncoder().encode(response),
                   let jsonString = String(data: encoded, encoding: .utf8) {
                    return httpResponse(statusCode: 200, json: jsonString)
                }
            } else {
                let summaries = finalSlice.map { record in
                    let stableKey = stableKeyById[record.id] ?? 1
                    return record.toMeticulousListingEntry(dbKey: stableKey, catalog: catalog)
                }
                let response = MeticulousHistoryListingResponse(history: summaries)
                if let encoded = try? JSONEncoder().encode(response),
                   let jsonString = String(data: encoded, encoding: .utf8) {
                    return httpResponse(statusCode: 200, json: jsonString)
                }
            }
            
            return httpResponse(statusCode: 200, json: "{\"history\":[]}")
        }
        
        // 5. Profile Catalog & Discovery Endpoints (Matching api/profiles.py)
        if path.hasPrefix("/api/v1/profile") {
            let loadedProfiles = await resolveActiveProfiles()
            
            // 5a. Profile Last
            if path.contains("/last") {
                if let lastProfile = await resolveLastActiveProfile() {
                    let allShots = await resolveActiveShots()
                    let lastShotEpochMs = allShots.first.map { Int($0.timestamp.timeIntervalSince1970 * 1000) }
                        ?? Int(Date().timeIntervalSince1970 * 1000)
                    let lastIdent = MeticulousLastProfileIdent(
                        loadTime: lastShotEpochMs,
                        profile: lastProfile
                    )
                    if let encoded = try? JSONEncoder().encode(lastIdent),
                       let jsonString = String(data: encoded, encoding: .utf8) {
                        return httpResponse(statusCode: 200, json: jsonString)
                    }
                }
                return httpResponse(statusCode: 404, text: "No Profiles Available")
            }

            // 5b. Selected Profile
            if path.contains("/selected") {
                if let selected = await resolveLastActiveProfile() {
                    if let encoded = try? JSONEncoder().encode(selected),
                       let jsonString = String(data: encoded, encoding: .utf8) {
                        return httpResponse(statusCode: 200, json: jsonString)
                    }
                }
                return httpResponse(statusCode: 404, text: "No Selected Profile")
            }
            
            // 5c. Default Presets Discovery
            if path.contains("/defaults") {
                let response = MeticulousDefaultProfilesResponse(defaultProfiles: loadedProfiles, communityProfiles: [])
                if let encoded = try? JSONEncoder().encode(response),
                   let jsonString = String(data: encoded, encoding: .utf8) {
                    return httpResponse(statusCode: 200, json: jsonString)
                }
            }

            // 5d. Profile List (api/profiles.py line 41: default full=false strips stages, full=true includes stages)
            if path.contains("/list") || path == "/api/v1/profile" || path == "/api/v1/profile/" {
                let isFull = urlComponents?.queryItems?.first(where: { $0.name == "full" })?.value?.lowercased() == "true"
                
                if isFull {
                    if let encoded = try? JSONEncoder().encode(loadedProfiles),
                       let jsonString = String(data: encoded, encoding: .utf8) {
                        return httpResponse(statusCode: 200, json: jsonString)
                    }
                } else {
                    let descriptors = loadedProfiles.map { MeticulousProfileDescriptor(profile: $0) }
                    if let encoded = try? JSONEncoder().encode(descriptors),
                       let jsonString = String(data: encoded, encoding: .utf8) {
                        return httpResponse(statusCode: 200, json: jsonString)
                    }
                }
            }
            
            // 5e. Load Profile Acknowledge
            if path.contains("/load") {
                let requestedId = path.components(separatedBy: "/").last ?? ""
                guard let targetProfile = loadedProfiles.first(where: { $0.id.caseInsensitiveCompare(requestedId) == .orderedSame }) else {
                    return httpResponse(statusCode: 404, json: "{\"error\":\"Profile not found\"}")
                }
                self.explicitlyLoadedProfileId = targetProfile.id
                let ident = MeticulousProfileShortIdent(name: targetProfile.name, id: targetProfile.id)
                if let encoded = try? JSONEncoder().encode(ident),
                   let jsonString = String(data: encoded, encoding: .utf8) {
                    return httpResponse(statusCode: 200, json: jsonString)
                }
            }
            
            // 5f. Profile Lookup by Exact ID
            let idComponent = path.components(separatedBy: "/").last ?? ""
            if let matchedProfile = loadedProfiles.first(where: { $0.id.caseInsensitiveCompare(idComponent) == .orderedSame }) {
                if let encoded = try? JSONEncoder().encode(matchedProfile),
                   let jsonString = String(data: encoded, encoding: .utf8) {
                    return httpResponse(statusCode: 200, json: jsonString)
                }
            } else if path.contains("/get/") {
                return httpResponse(statusCode: 404, json: "{\"error\":\"Profile not found\"}")
            }

            // 5g. Profile Safe Read-Only Stubs
            if method == "POST" && path.contains("/save") {
                let stubIdent = "{\"change_id\":\"\(UUID().uuidString)\"}"
                return httpResponse(statusCode: 200, json: stubIdent)
            }
            if method == "DELETE" {
                return httpResponse(statusCode: 200, json: "{\"status\":\"ok\"}")
            }
        }

        // 6. Action, Hardware, Update, Sound, and Cloud Safe No-Op Stubs
        if path.hasPrefix("/api/v1/action") {
            let actionName = path.components(separatedBy: "/").last ?? ""
            let json = "{\"status\":\"ok\",\"success\":true,\"action\":\"\(actionName)\",\"message\":\"manual_lever\"}"
            return httpResponse(statusCode: 200, json: json)
        }
        if path.hasPrefix("/api/v1/update") {
            return httpResponse(statusCode: 200, json: "{\"status\":\"ok\"}")
        }
        if path.hasPrefix("/api/v1/sounds") {
            return httpResponse(statusCode: 200, json: "{\"status\":\"ok\"}")
        }
        if path.hasPrefix("/api/v1/machine/backlight") {
            return httpResponse(statusCode: 200, json: "{\"status\":\"ok\"}")
        }
        if path.hasPrefix("/api/v1/machine/time") {
            return httpResponse(statusCode: 200, json: "{\"status\":\"ok\"}")
        }
        if path.hasPrefix("/api/v1/notifications") {
            return httpResponse(statusCode: 200, json: "[]")
        }
        if path.hasPrefix("/api/v1/wifi") {
            return httpResponse(statusCode: 200, json: "{\"status\":\"connected\"}")
        }

        MeticulousTraceLogger.log("[HTTP \(endpoint)] <<< 404 Not Handled: \(method) \(path)")
        return httpResponse(statusCode: 404, text: "Not Found")
    }

    // MARK: - Dual-Source Resolution (In-Memory + Disk Fallback)

    private func resolveActiveProfiles() async -> [Profile] {
        if let provider = profileProvider {
            let profiles = await provider()
            if !profiles.isEmpty {
                return profiles
            }
        }
        return []
    }

    private func resolveLastActiveProfile() async -> Profile? {
        let catalog = await resolveActiveProfiles()
        if let armedId = explicitlyLoadedProfileId,
           let armedProfile = catalog.first(where: { $0.id.caseInsensitiveCompare(armedId) == .orderedSame }) {
            return armedProfile
        }
        let shots = await resolveActiveShots()
        if let lastShot = shots.first {
            return lastShot.resolvedMeticulousProfile(from: catalog)
        }
        return catalog.first
    }

    private func resolveActiveShots() async -> [ShotRecord] {
        if let provider = shotProvider {
            return await provider()
        }
        return loadAllShotsFromDisk()
    }

    private func loadAllShotsFromDisk() -> [ShotRecord] {
        let shotLogsURL = ShotStorageLocator.activeDirectory()
        guard let fileURLs = try? FileManager.default.contentsOfDirectory(
            at: shotLogsURL,
            includingPropertiesForKeys: nil,
            options: .skipsHiddenFiles
        ) else {
            return []
        }

        let sorted = fileURLs
            .filter {
                let ext = $0.pathExtension.lowercased()
                return (ext == "shotlog" || ext == "json") && $0.lastPathComponent.hasPrefix("shot_")
            }
            .sorted { $0.lastPathComponent > $1.lastPathComponent }

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        var records: [ShotRecord] = []

        for url in sorted {
            if let data = try? Data(contentsOf: url),
               let record = try? decoder.decode(ShotRecord.self, from: data) {
                records.append(record)
            }
        }
        return records
    }

    // MARK: - Parsing Helpers

    private func extractHttpBody(from request: String) -> Data? {
        guard let range = request.range(of: "\r\n\r\n") else { return nil }
        let bodyString = String(request[range.upperBound...])
        guard !bodyString.isEmpty else { return nil }
        return bodyString.data(using: .utf8)
    }

    private func parseDateFilter(_ dateStr: String) -> Date? {
        if let epoch = Double(dateStr) {
            let seconds = epoch > 100_000_000_000 ? epoch / 1000.0 : epoch
            return Date(timeIntervalSince1970: seconds)
        }
        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let d = iso.date(from: dateStr) { return d }
        iso.formatOptions = [.withInternetDateTime]
        if let d = iso.date(from: dateStr) { return d }
        
        let simple = DateFormatter()
        simple.dateFormat = "yyyy-MM-dd"
        simple.locale = Locale(identifier: "en_US_POSIX")
        simple.timeZone = TimeZone(secondsFromGMT: 0)
        return simple.date(from: dateStr)
    }

    // MARK: - HTTP Encoders

    private func statusReason(for statusCode: Int) -> String {
        switch statusCode {
        case 200: return "OK"
        case 400: return "Bad Request"
        case 404: return "Not Found"
        case 422: return "Unprocessable Entity"
        default: return "OK"
        }
    }

    private func corsPreflightResponse() -> Data {
        let headers = [
            "HTTP/1.1 204 No Content",
            "Access-Control-Allow-Origin: *",
            "Access-Control-Allow-Methods: GET, POST, OPTIONS, DELETE",
            "Access-Control-Allow-Headers: *",
            "Connection: close"
        ].joined(separator: "\r\n") + "\r\n\r\n"
        
        return Data(headers.utf8)
    }

    private func httpResponse(statusCode: Int, json: String) -> Data {
        let headers = [
            "HTTP/1.1 \(statusCode) \(statusReason(for: statusCode))",
            "Content-Type: application/json",
            "Access-Control-Allow-Origin: *",
            "Access-Control-Allow-Methods: GET, POST, OPTIONS, DELETE",
            "Access-Control-Allow-Headers: *",
            "Connection: close",
            "Content-Length: \(json.utf8.count)"
        ].joined(separator: "\r\n") + "\r\n\r\n"
        
        return Data((headers + json).utf8)
    }
    
    private func httpResponse(statusCode: Int, text: String) -> Data {
        let headers = [
            "HTTP/1.1 \(statusCode) \(statusReason(for: statusCode))",
            "Content-Type: text/plain; charset=UTF-8",
            "Access-Control-Allow-Origin: *",
            "Access-Control-Allow-Methods: GET, POST, OPTIONS, DELETE",
            "Access-Control-Allow-Headers: *",
            "Connection: close",
            "Content-Length: \(text.utf8.count)"
        ].joined(separator: "\r\n") + "\r\n\r\n"
        
        return Data((headers + text).utf8)
    }
}
