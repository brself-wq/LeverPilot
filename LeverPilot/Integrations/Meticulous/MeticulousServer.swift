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

    private static let allowedActions: [String] = [
        "reset", "abort", "start", "stop", "tare",
        "scale_master_calibration", "preheat", "continue",
        "finish", "home", "purge"
    ]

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
            } else {
                Task { @MainActor in
                    MeticulousTransponder.shared.setDisabled()
                }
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
        internalStop(notifyTransponder: false)
        self.isStarting = true
        self.serverPort = port
        self.hasAckedSocketIONamespace = false
        self.socketIOPollCount = 0
        self.explicitlyLoadedProfileId = nil
        MeticulousTraceLogger.log("[Server] Starting listener on port \(port)...")

        guard let nwPort = NWEndpoint.Port(rawValue: port) else {
            self.isStarting = false
            self.isRunning = false
            MeticulousTraceLogger.log("[Server] ERROR: Invalid port \(port)")
            Task { @MainActor in
                MeticulousTransponder.shared.setDisabled()
            }
            return
        }

        do {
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
        } catch {
            self.isStarting = false
            self.isRunning = false
            MeticulousTraceLogger.log("[Server] ERROR: Failed to bind NWListener on \(port): \(error)")
            Task { @MainActor in
                MeticulousTransponder.shared.setDisabled()
            }
        }
    }

    public func stop() {
        internalStop(notifyTransponder: true)
    }

    private func internalStop(notifyTransponder: Bool) {
        self.isStarting = false
        MeticulousTraceLogger.log("[Server] Stopping listener (was running: \(isRunning))...")
        listener?.cancel()
        listener = nil
        isRunning = false
        hasAckedSocketIONamespace = false
        socketIOPollCount = 0
        explicitlyLoadedProfileId = nil
        if notifyTransponder {
            Task { @MainActor in
                MeticulousTransponder.shared.setDisabled()
            }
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
        case .setup:
            break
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

        // 2. Engine.IO / Socket.IO Handshake & Heartbeat (Polling-Only Boundary)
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
                let openPacket = "0{\"sid\":\"\(activeSessionId)\",\"upgrades\":[],\"pingInterval\":10000,\"pingTimeout\":60000,\"maxPayload\":100000}"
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
                    let sensors = MeticulousSensorsBroadcast()
                    if let data = try? JSONEncoder().encode(sensors),
                       let json = String(data: data, encoding: .utf8) {
                        return httpResponse(statusCode: 200, text: "42[\"sensors\",\(json)]")
                    }
                }
                return httpResponse(statusCode: 200, text: "6")
            }
        }

        // 3. Machine State & Device Info (exact path before subpaths)
        if path == "/api/v1/machine" || path == "/api/v1/machine/" {
            let info = MeticulousDeviceInfo()
            if let encoded = try? JSONEncoder().encode(info),
               let jsonString = String(data: encoded, encoding: .utf8) {
                return httpResponse(statusCode: 200, json: jsonString)
            }
        }
        if path == "/api/v1/machine/backlight" || path == "/api/v1/machine/time" {
            return httpResponse(statusCode: 200, json: "{\"status\":\"ok\"}")
        }

        // 3b. Machine Settings Contract (exact vs. single-key lookup)
        if path == "/api/v1/settings" || path == "/api/v1/settings/" {
            let settings = MeticulousSettings()
            if let encoded = try? JSONEncoder().encode(settings),
               let jsonString = String(data: encoded, encoding: .utf8) {
                return httpResponse(statusCode: 200, json: jsonString)
            }
        }
        if path.hasPrefix("/api/v1/settings/") {
            let key = String(path.dropFirst("/api/v1/settings/".count)).trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            let settings = MeticulousSettings()
            if let encoded = try? JSONEncoder().encode(settings),
               let dict = (try? JSONSerialization.jsonObject(with: encoded)) as? [String: Any],
               let value = dict[key],
               let singleData = try? JSONSerialization.data(withJSONObject: [key: value]),
               let singleJson = String(data: singleData, encoding: .utf8) {
                return httpResponse(statusCode: 200, json: singleJson)
            }
            return encodeJsonError(statusCode: 404, payload: [
                "status": "error",
                "error": "setting not found",
                "setting": key
            ])
        }

        // 4a. Live Current Extraction Introspection
        if path == "/api/v1/history/current" {
            return httpResponse(statusCode: 200, json: "null")
        }

        // 4b. Dynamic History Statistics
        if path == "/api/v1/history/stats" {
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
        if path == "/api/v1/history/search" {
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
        if path == "/api/v1/history/last" {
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

        // 4e. Shot Rating Safe No-Op Stubs (valid quoted JSON)
        if path.hasPrefix("/api/v1/history/rating") {
            let shotId = path.components(separatedBy: "/").last ?? ""
            var payload: [String: Any] = ["shot_id": shotId, "rating": NSNull()]
            if method == "POST" {
                payload["status"] = "ok"
            }
            if let data = try? JSONSerialization.data(withJSONObject: payload),
               let jsonString = String(data: data, encoding: .utf8) {
                return httpResponse(statusCode: 200, json: jsonString)
            }
            return httpResponse(statusCode: 200, json: "{\"shot_id\":\"\",\"rating\":null}")
        }

        // 4f. Single Shot File Retrieval (MUST precede exact /api/v1/history)
        if path == "/api/v1/history/files" {
            return redirectResponse(location: "/api/v1/history/files/")
        }
        if path.hasPrefix("/api/v1/history/files/") {
            let relPath = String(path.dropFirst("/api/v1/history/files/".count))
            if relPath.contains("..") {
                return encodeJsonError(statusCode: 403, payload: [
                    "status": "error",
                    "error": "forbidden"
                ])
            }
            let allShots = await resolveActiveShots()
            let catalog = await resolveActiveProfiles()
            let fileNameOnly = (relPath as NSString).lastPathComponent
            let matchedIndex = allShots.firstIndex { record in
                let candidates = [
                    "\(record.id).json",
                    "\(record.id).shot.json",
                    "\(record.id).shot.json.zst",
                    record.id
                ]
                return candidates.contains {
                    $0.caseInsensitiveCompare(relPath) == .orderedSame ||
                    $0.caseInsensitiveCompare(fileNameOnly) == .orderedSame
                }
            }
            if let idx = matchedIndex {
                let entry = allShots[idx].toMeticulousHistoryEntry(dbKey: idx + 1, catalog: catalog)
                if let encoded = try? JSONEncoder().encode(entry),
                   let jsonString = String(data: encoded, encoding: .utf8) {
                    return httpResponse(statusCode: 200, json: jsonString)
                }
            }
            return encodeJsonError(statusCode: 404, payload: [
                "status": "error",
                "error": "history entry not found",
                "path": relPath
            ])
        }

        // 4g. Full History Query Engine (GET & POST /api/v1/history)
        if path == "/api/v1/history" || path == "/api/v1/history/" {
            let allShots = await resolveActiveShots()
            let catalog = await resolveActiveProfiles()
            let queryItems = urlComponents?.queryItems ?? []

            var dumpDataParam: Bool = true
            var maxResultsParam: Int? = nil
            var requestedIDs: [MeticulousQueryID]? = nil
            var startDateParam: Double? = nil
            var endDateParam: Double? = nil
            var textQueryParam: String? = nil
            var sortParam: String? = nil

            if method == "GET" {
                if let dd = queryItems.first(where: { $0.name == "dump_data" })?.value {
                    switch dd.lowercased() {
                    case "true", "1": dumpDataParam = true
                    case "false", "0": dumpDataParam = false
                    default:
                        return validationErrorResponse(loc: ["dump_data"], type: "bool_parsing", msg: "Input should be a valid boolean")
                    }
                }
                if let maxStr = queryItems.first(where: { $0.name == "max_results" || $0.name == "limit" })?.value {
                    guard let parsed = Int(maxStr) else {
                        return validationErrorResponse(loc: ["max_results"], type: "int_parsing", msg: "Input should be a valid integer")
                    }
                    maxResultsParam = parsed
                }
                if let sortVal = queryItems.first(where: { $0.name == "sort" })?.value {
                    guard sortVal == "asc" || sortVal == "desc" else {
                        return validationErrorResponse(loc: ["sort"], type: "enum", msg: "Input should be 'asc' or 'desc'")
                    }
                    sortParam = sortVal
                }
                let orderByVals = queryItems.filter { $0.name == "order_by" }.compactMap { $0.value }
                for val in orderByVals where val != "date" && val != "profile" {
                    return validationErrorResponse(loc: ["order_by"], type: "enum", msg: "Input should be 'date' or 'profile'")
                }
                if let sStr = queryItems.first(where: { $0.name == "start_date" })?.value {
                    guard let sVal = Double(sStr), sVal.isFinite else {
                        return validationErrorResponse(loc: ["start_date"], type: "float_parsing", msg: "Input should be a valid number")
                    }
                    startDateParam = sVal
                }
                if let eStr = queryItems.first(where: { $0.name == "end_date" })?.value {
                    guard let eVal = Double(eStr), eVal.isFinite else {
                        return validationErrorResponse(loc: ["end_date"], type: "float_parsing", msg: "Input should be a valid number")
                    }
                    endDateParam = eVal
                }
                if let q = queryItems.first(where: { $0.name == "query" })?.value {
                    textQueryParam = q
                }
                let urlIds = queryItems.filter { $0.name == "ids[]" || $0.name == "ids" }.compactMap { $0.value }
                if !urlIds.isEmpty {
                    requestedIDs = urlIds.map { raw in
                        if let intId = Int(raw) { return .int(intId) }
                        return .string(raw)
                    }
                }
            } else if method == "POST" {
                guard let bodyData = extractHttpBody(from: request), !bodyData.isEmpty else {
                    return encodeJsonError(statusCode: 400, payload: [
                        "error": "Invalid JSON",
                        "details": "Empty request body"
                    ])
                }
                let parsedRoot: Any
                do {
                    parsedRoot = try JSONSerialization.jsonObject(with: bodyData, options: [.fragmentsAllowed])
                } catch {
                    return encodeJsonError(statusCode: 400, payload: [
                        "error": "Invalid JSON",
                        "details": error.localizedDescription
                    ])
                }
                guard parsedRoot is [String: Any] else {
                    return validationErrorResponse(
                        loc: [],
                        type: "model_type",
                        msg: "Input should be a valid dictionary or instance of SearchParams"
                    )
                }
                let params: MeticulousHistoryQueryParams
                do {
                    params = try JSONDecoder().decode(MeticulousHistoryQueryParams.self, from: bodyData)
                } catch {
                    return validationErrorResponse(loc: [], type: "value_error", msg: error.localizedDescription)
                }
                if let st = params.sort, st != "asc" && st != "desc" {
                    return validationErrorResponse(loc: ["sort"], type: "enum", msg: "Input should be 'asc' or 'desc'")
                }
                if let ob = params.orderBy {
                    for item in ob where item != "date" && item != "profile" {
                        return validationErrorResponse(loc: ["order_by"], type: "enum", msg: "Input should be 'date' or 'profile'")
                    }
                }
                if let d = params.dumpData { dumpDataParam = d }
                if let m = params.maxResults { maxResultsParam = m }
                if let ids = params.ids { requestedIDs = ids }
                if let s = params.startDate { startDateParam = s }
                if let e = params.endDate { endDateParam = e }
                if let q = params.query { textQueryParam = q }
                if let st = params.sort { sortParam = st }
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
            if let startEpoch = startDateParam {
                let startDate = Date(timeIntervalSince1970: startEpoch)
                candidates = candidates.filter { $0.timestamp >= startDate }
            }
            if let endEpoch = endDateParam {
                let endDate = Date(timeIntervalSince1970: endEpoch)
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

        // 5. Profile Catalog & Discovery Endpoints (api/profiles.rs)
        if path.hasPrefix("/api/v1/profile") {
            let loadedProfiles = await resolveActiveProfiles()

            // 5a. Profile Last (200 or 204)
            if path == "/api/v1/profile/last" {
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
                return emptyResponse(statusCode: 204)
            }

            // 5b. Selected Profile (200 or 204)
            if path == "/api/v1/profile/selected" {
                if let selected = await resolveLastActiveProfile() {
                    if let encoded = try? JSONEncoder().encode(selected),
                       let jsonString = String(data: encoded, encoding: .utf8) {
                        return httpResponse(statusCode: 200, json: jsonString)
                    }
                }
                return emptyResponse(statusCode: 204)
            }

            // 5c. Default Presets Discovery
            if path == "/api/v1/profile/defaults" {
                let response = MeticulousDefaultProfilesResponse(defaultProfiles: loadedProfiles, communityProfiles: [])
                if let encoded = try? JSONEncoder().encode(response),
                   let jsonString = String(data: encoded, encoding: .utf8) {
                    return httpResponse(statusCode: 200, json: jsonString)
                }
            }

            // 5d. Profile List (default omits stages; ?full=true includes stages)
            if path == "/api/v1/profile/list" || path == "/api/v1/profile" || path == "/api/v1/profile/" {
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

            // 5e. Profile Load Method Split (POST /profile/load, GET /profile/load/:id)
            if path == "/api/v1/profile/load" || path == "/api/v1/profile/load/" {
                guard method == "POST" else {
                    return encodeJsonError(statusCode: 405, payload: [
                        "status": "error",
                        "error": "Method Not Allowed"
                    ])
                }
                guard let bodyData = extractHttpBody(from: request),
                      let dict = (try? JSONSerialization.jsonObject(with: bodyData)) as? [String: Any],
                      let name = dict["name"] as? String,
                      let id = dict["id"] as? String else {
                    return encodeJsonError(statusCode: 400, payload: [
                        "status": "error",
                        "error": "Invalid profile JSON"
                    ])
                }
                let ident = MeticulousProfileShortIdent(name: name, id: id)
                if let encoded = try? JSONEncoder().encode(ident),
                   let jsonString = String(data: encoded, encoding: .utf8) {
                    return httpResponse(statusCode: 200, json: jsonString)
                }
            }

            if path.hasPrefix("/api/v1/profile/load/") {
                guard method == "GET" else {
                    return encodeJsonError(statusCode: 405, payload: [
                        "status": "error",
                        "error": "Method Not Allowed"
                    ])
                }
                let requestedId = String(path.dropFirst("/api/v1/profile/load/".count))
                guard let targetProfile = loadedProfiles.first(where: { $0.id.caseInsensitiveCompare(requestedId) == .orderedSame }) else {
                    return encodeJsonError(statusCode: 404, payload: [
                        "status": "error",
                        "error": "profile not found",
                        "id": requestedId
                    ])
                }
                self.explicitlyLoadedProfileId = targetProfile.id
                let ident = MeticulousProfileShortIdent(name: targetProfile.name, id: targetProfile.id)
                if let encoded = try? JSONEncoder().encode(ident),
                   let jsonString = String(data: encoded, encoding: .utf8) {
                    return httpResponse(statusCode: 200, json: jsonString)
                }
            }

            // 5f. Profile Lookup by Exact ID
            if path.hasPrefix("/api/v1/profile/get/") {
                let idComponent = String(path.dropFirst("/api/v1/profile/get/".count))
                if let matchedProfile = loadedProfiles.first(where: { $0.id.caseInsensitiveCompare(idComponent) == .orderedSame }) {
                    if let encoded = try? JSONEncoder().encode(matchedProfile),
                       let jsonString = String(data: encoded, encoding: .utf8) {
                        return httpResponse(statusCode: 200, json: jsonString)
                    }
                }
                return encodeJsonError(statusCode: 404, payload: [
                    "status": "error",
                    "error": "profile not found",
                    "id": idComponent
                ])
            }

            // 5g. Profile Safe Read-Only Stubs
            if method == "POST" && path == "/api/v1/profile/save" {
                let stubIdent = "{\"change_id\":\"\(UUID().uuidString)\"}"
                return httpResponse(statusCode: 200, json: stubIdent)
            }
            if (method == "DELETE" || method == "GET") && path.hasPrefix("/api/v1/profile/delete/") {
                return httpResponse(statusCode: 200, json: "{\"status\":\"ok\"}")
            }
        }

        // 6. Action, Hardware, Update, Sound, and Cloud Safe No-Op Stubs
        if path.hasPrefix("/api/v1/action/") {
            let actionName = String(path.dropFirst("/api/v1/action/".count)).trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            if actionName == "abort" {
                return emptyResponse(statusCode: 200)
            }
            if Self.allowedActions.contains(actionName) {
                return encodeJsonError(statusCode: 200, payload: [
                    "action": actionName,
                    "status": "ok"
                ])
            }
            return encodeJsonError(statusCode: 400, payload: [
                "status": "error",
                "action": actionName,
                "allowed_actions": Self.allowedActions
            ])
        }
        if path.hasPrefix("/api/v1/update") {
            return httpResponse(statusCode: 200, json: "{\"status\":\"ok\"}")
        }
        if path.hasPrefix("/api/v1/sounds") {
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

    // MARK: - Parsing & Error Helpers

    private func extractHttpBody(from request: String) -> Data? {
        guard let range = request.range(of: "\r\n\r\n") else { return nil }
        let bodyString = String(request[range.upperBound...])
        guard !bodyString.isEmpty else { return nil }
        return bodyString.data(using: .utf8)
    }

    private func validationErrorResponse(loc: [String], type: String, msg: String) -> Data {
        let arr: [[String: Any]] = [["type": type, "loc": loc, "msg": msg]]
        if let data = try? JSONSerialization.data(withJSONObject: arr),
           let json = String(data: data, encoding: .utf8) {
            return httpResponse(statusCode: 422, json: json)
        }
        return httpResponse(statusCode: 422, json: "[{\"type\":\"\(type)\",\"msg\":\"\(msg)\"}]")
    }

    private func encodeJsonError(statusCode: Int, payload: [String: Any]) -> Data {
        if let data = try? JSONSerialization.data(withJSONObject: payload),
           let json = String(data: data, encoding: .utf8) {
            return httpResponse(statusCode: statusCode, json: json)
        }
        return httpResponse(statusCode: statusCode, json: "{}")
    }

    // MARK: - HTTP Encoders

    private func statusReason(for statusCode: Int) -> String {
        switch statusCode {
        case 200: return "OK"
        case 204: return "No Content"
        case 301: return "Moved Permanently"
        case 400: return "Bad Request"
        case 403: return "Forbidden"
        case 404: return "Not Found"
        case 405: return "Method Not Allowed"
        case 409: return "Conflict"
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

    private func redirectResponse(location: String) -> Data {
        let headers = [
            "HTTP/1.1 301 Moved Permanently",
            "Location: \(location)",
            "Access-Control-Allow-Origin: *",
            "Content-Length: 0",
            "Connection: close"
        ].joined(separator: "\r\n") + "\r\n\r\n"

        return Data(headers.utf8)
    }

    private func emptyResponse(statusCode: Int) -> Data {
        let headers = [
            "HTTP/1.1 \(statusCode) \(statusReason(for: statusCode))",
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
