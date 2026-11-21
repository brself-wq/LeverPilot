//
//  MeticulousPayload.swift
//  LeverPilot
//

import Foundation
import MeticulousProfile

// MARK: - Numeric Telemetry Safety Extension

extension Double {
    /// Strictly protects against JSON serialization crashes or client parser faults
    /// caused by IEEE 754 NaN, +/-Infinity, or negative zero (-0.0) values.
    public nonisolated var sanitizedTelemetry: Double {
        if self.isNaN || self.isInfinite {
            return 0.0
        }
        let rounded = (self * 10.0).rounded() / 10.0
        return rounded == 0.0 ? 0.0 : rounded
    }
}

// MARK: - Machine Device Info Contract

public nonisolated struct MeticulousRepoInfo: Codable, Sendable {
    public let branch: String
    public let commit: String

    public init(branch: String = "main", commit: String = "HEAD") {
        self.branch = branch
        self.commit = commit
    }
}

public nonisolated struct MeticulousDeviceInfo: Codable, Sendable {
    public let name: String
    public let hostname: String
    public let firmware: String
    public let tareBehaviorSupported: Bool
    public let mainVoltage: Int
    public let color: String
    public let serial: String
    public let batchNumber: String
    public let buildDate: String
    public let softwareVersion: String?
    public let imageBuildChannel: String
    public let imageVersion: String
    public let manufacturing: Bool
    public let upgradeFirstBoot: Bool
    public let versionHistory: [String]
    public let repositoryInfo: [String: MeticulousRepoInfo]

    public let state: String
    public let status: String

    public init(
        name: String = "LeverPilot (Flair 58)",
        hostname: String = "leverpilot.local",
        firmware: String = "2.0.0",
        serial: String = "LP-FLAIR-58",
        state: String = "idle",
        status: String = "ready"
    ) {
        self.name = name
        self.hostname = hostname
        self.firmware = firmware
        self.tareBehaviorSupported = true
        self.mainVoltage = 120
        self.color = "black"
        self.serial = serial
        self.batchNumber = "LP-PROD-01"
        self.buildDate = "2026-10-01"
        self.softwareVersion = firmware
        self.imageBuildChannel = "stable"
        self.imageVersion = firmware
        self.manufacturing = false
        self.upgradeFirstBoot = false
        self.versionHistory = ["1.0.0", "2.0.0"]
        self.repositoryInfo = [:]
        self.state = state
        self.status = status
    }

    enum CodingKeys: String, CodingKey {
        case name, hostname, firmware, color, serial, manufacturing, state, status
        case tareBehaviorSupported = "tare_behavior_supported"
        case mainVoltage
        case batchNumber = "batch_number"
        case buildDate = "build_date"
        case softwareVersion = "software_version"
        case imageBuildChannel = "image_build_channel"
        case imageVersion = "image_version"
        case upgradeFirstBoot = "upgrade_first_boot"
        case versionHistory = "version_history"
        case repositoryInfo = "repository_info"
    }
}

// MARK: - Machine Settings Contract

public nonisolated struct MeticulousSettings: Codable, Sendable {
    public let heatOnBoot: Bool
    public let hostnameOverride: String
    public let profileOrder: [String]
    public let allowDebugSending: Bool?
    public let autoPreheat: Int
    public let autoPurgeAfterShot: Bool
    public let autoStartShot: Bool
    public let tareBehavior: String
    public let partialRetraction: Int
    public let disallowFirmwareFlashing: Bool
    public let disableUiFeatures: Bool
    public let enableSounds: Bool
    public let debugShotDataRetentionDays: Int
    public let idleScreen: String
    public let heatingTimeout: Int
    public let timezoneSync: String
    public let timeZone: String
    public let updateChannel: String
    public let sshEnabled: Bool
    public let telemetryServiceEnabled: Bool

    public init(
        heatOnBoot: Bool = false,
        hostnameOverride: String = "leverpilot",
        profileOrder: [String] = [],
        allowDebugSending: Bool? = false,
        autoPreheat: Int = 0,
        autoPurgeAfterShot: Bool = false,
        autoStartShot: Bool = true,
        tareBehavior: String = "before_retraction",
        partialRetraction: Int = 0,
        disallowFirmwareFlashing: Bool = true,
        disableUiFeatures: Bool = false,
        enableSounds: Bool = true,
        debugShotDataRetentionDays: Int = 30,
        idleScreen: String = "blank",
        heatingTimeout: Int = 1800,
        timezoneSync: String = "auto",
        timeZone: String = "UTC",
        updateChannel: String = "release",
        sshEnabled: Bool = false,
        telemetryServiceEnabled: Bool = true
    ) {
        self.heatOnBoot = heatOnBoot
        self.hostnameOverride = hostnameOverride
        self.profileOrder = profileOrder
        self.allowDebugSending = allowDebugSending
        self.autoPreheat = autoPreheat
        self.autoPurgeAfterShot = autoPurgeAfterShot
        self.autoStartShot = autoStartShot
        self.tareBehavior = tareBehavior
        self.partialRetraction = partialRetraction
        self.disallowFirmwareFlashing = disallowFirmwareFlashing
        self.disableUiFeatures = disableUiFeatures
        self.enableSounds = enableSounds
        self.debugShotDataRetentionDays = debugShotDataRetentionDays
        self.idleScreen = idleScreen
        self.heatingTimeout = heatingTimeout
        self.timezoneSync = timezoneSync
        self.timeZone = timeZone
        self.updateChannel = updateChannel
        self.sshEnabled = sshEnabled
        self.telemetryServiceEnabled = telemetryServiceEnabled
    }

    enum CodingKeys: String, CodingKey {
        case heatOnBoot = "heat_on_boot"
        case hostnameOverride = "hostname_override"
        case profileOrder = "profile_order"
        case allowDebugSending = "allow_debug_sending"
        case autoPreheat = "auto_preheat"
        case autoPurgeAfterShot = "auto_purge_after_shot"
        case autoStartShot = "auto_start_shot"
        case tareBehavior = "tare_behavior"
        case partialRetraction = "partial_retraction"
        case disallowFirmwareFlashing = "disallow_firmware_flashing"
        case disableUiFeatures = "disable_ui_features"
        case enableSounds = "enable_sounds"
        case debugShotDataRetentionDays = "debug_shot_data_retention_days"
        case idleScreen = "idle_screen"
        case heatingTimeout = "heating_timeout"
        case timezoneSync = "timezone_sync"
        case timeZone = "time_zone"
        case updateChannel = "update_channel"
        case sshEnabled = "ssh_enabled"
        case telemetryServiceEnabled = "telemetry_service_enabled"
    }
}

// MARK: - Profile Identifiers & Envelopes

public nonisolated struct MeticulousLastProfileIdent: Codable, Sendable {
    public let loadTime: Int
    public let profile: Profile

    public init(loadTime: Int = Int(Date().timeIntervalSince1970 * 1000), profile: Profile) {
        self.loadTime = loadTime
        self.profile = profile
    }

    enum CodingKeys: String, CodingKey {
        case loadTime = "load_time"
        case profile
    }
}

public nonisolated struct MeticulousProfileShortIdent: Codable, Sendable {
    public let name: String
    public let id: String

    public init(name: String, id: String) {
        self.name = name
        self.id = id
    }
}

public nonisolated struct MeticulousProfileDescriptor: Codable, Sendable {
    public let id: String
    public let name: String
    public let author: String?
    public let authorId: String?
    public let temperature: Double?
    public let finalWeight: Double?

    public init(profile: Profile) {
        self.id = profile.id
        self.name = profile.name
        self.author = profile.author
        self.authorId = profile.authorId
        self.temperature = profile.temperature
        self.finalWeight = profile.finalWeight
    }

    enum CodingKeys: String, CodingKey {
        case id, name, author, temperature
        case authorId = "author_id"
        case finalWeight = "final_weight"
    }
}

public nonisolated struct MeticulousDefaultProfilesResponse: Codable, Sendable {
    public let `default`: [Profile]
    public let community: [Profile]

    public init(defaultProfiles: [Profile] = [], communityProfiles: [Profile] = []) {
        self.default = defaultProfiles
        self.community = communityProfiles
    }
}

// MARK: - History Query Parameters Contract (Matching SearchParams in crates/history/src/search.rs)

public nonisolated enum MeticulousQueryID: Codable, Sendable, Equatable, Hashable, ExpressibleByStringLiteral, ExpressibleByIntegerLiteral {
    case int(Int)
    case string(String)

    public init(stringLiteral value: String) {
        self = .string(value)
    }

    public init(integerLiteral value: Int) {
        self = .int(value)
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let intVal = try? container.decode(Int.self) {
            self = .int(intVal)
        } else if let strVal = try? container.decode(String.self) {
            self = .string(strVal)
        } else {
            throw DecodingError.typeMismatch(
                MeticulousQueryID.self,
                DecodingError.Context(
                    codingPath: decoder.codingPath,
                    debugDescription: "Expected String UUID or Int db_key"
                )
            )
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .int(let value):
            try container.encode(value)
        case .string(let value):
            try container.encode(value)
        }
    }
}

public nonisolated struct MeticulousHistoryQueryParams: Codable, Sendable {
    public let query: String?
    public let ids: [MeticulousQueryID]?
    public let startDate: Double?
    public let endDate: Double?
    public let orderBy: [String]?
    public let sort: String?
    public let maxResults: Int?
    public let dumpData: Bool?

    public init(
        query: String? = nil,
        ids: [MeticulousQueryID]? = nil,
        startDate: Double? = nil,
        endDate: Double? = nil,
        orderBy: [String]? = nil,
        sort: String? = nil,
        maxResults: Int? = nil,
        dumpData: Bool? = nil
    ) {
        self.query = query
        self.ids = ids
        self.startDate = startDate
        self.endDate = endDate
        self.orderBy = orderBy
        self.sort = sort
        self.maxResults = maxResults
        self.dumpData = dumpData
    }

    public init(ids: [String]) {
        self.init(ids: ids.map { .string($0) })
    }

    enum CodingKeys: String, CodingKey {
        case query, ids, sort
        case startDate = "start_date"
        case endDate = "end_date"
        case orderBy = "order_by"
        case maxResults = "max_results"
        case dumpData = "dump_data"
    }
}

// MARK: - History Response Envelopes

public nonisolated struct MeticulousHistoryResponse: Codable, Sendable {
    public let history: [MeticulousHistoryEntry]

    public init(history: [MeticulousHistoryEntry]) {
        self.history = history
    }
}

public nonisolated struct MeticulousHistoryListingResponse: Codable, Sendable {
    public let history: [MeticulousHistoryListingEntry]

    public init(history: [MeticulousHistoryListingEntry]) {
        self.history = history
    }
}

// MARK: - History Entries

public nonisolated struct MeticulousHistoryListingEntry: Codable, Identifiable, Sendable {
    public let id: String
    public let dbKey: Int?
    public let time: Double
    public let file: String?
    public let name: String
    public let duration: Double
    public let weight: Double
    public let finalWeight: Double
    public let temperature: Double
    public let status: String
    public let pushToBrewTime: Int
    public let profile: Profile
    public let data: [MeticulousDataPoint]? // explicitly encoded as JSON null

    public init(
        id: String,
        dbKey: Int,
        time: Double,
        file: String,
        name: String,
        duration: Double,
        weight: Double,
        temperature: Double,
        status: String = "extracted",
        pushToBrewTime: Int = 0,
        profile: Profile
    ) {
        self.id = id
        self.dbKey = dbKey
        self.time = time
        self.file = file
        self.name = name
        self.duration = duration.sanitizedTelemetry
        self.weight = weight.sanitizedTelemetry
        self.finalWeight = weight.sanitizedTelemetry
        self.temperature = temperature.sanitizedTelemetry
        self.status = status
        self.pushToBrewTime = pushToBrewTime
        self.profile = profile
        self.data = nil
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encodeIfPresent(dbKey, forKey: .dbKey)
        try container.encode(time, forKey: .time)
        try container.encodeIfPresent(file, forKey: .file)
        try container.encode(name, forKey: .name)
        try container.encode(duration, forKey: .duration)
        try container.encode(weight, forKey: .weight)
        try container.encode(finalWeight, forKey: .finalWeight)
        try container.encode(temperature, forKey: .temperature)
        try container.encode(status, forKey: .status)
        try container.encode(pushToBrewTime, forKey: .pushToBrewTime)
        try container.encode(profile, forKey: .profile)
        try container.encodeNil(forKey: .data)
    }

    enum CodingKeys: String, CodingKey {
        case id
        case dbKey = "db_key"
        case time
        case file
        case name
        case duration
        case weight
        case finalWeight = "final_weight"
        case temperature
        case status
        case pushToBrewTime = "push_to_brew_time"
        case profile
        case data
    }
}

public nonisolated struct MeticulousHistoryEntry: Codable, Identifiable, Sendable {
    public let id: String
    public let dbKey: Int?
    public let time: Double
    public let file: String?
    public let name: String
    public let duration: Double
    public let weight: Double
    public let finalWeight: Double
    public let temperature: Double
    public let status: String
    public let pushToBrewTime: Int
    public let profile: Profile
    public let data: [MeticulousDataPoint]?

    public init(
        id: String,
        dbKey: Int = 1,
        time: Double,
        file: String,
        name: String,
        duration: Double,
        weight: Double,
        temperature: Double,
        status: String = "extracted",
        pushToBrewTime: Int = 0,
        profile: Profile,
        data: [MeticulousDataPoint]? = nil
    ) {
        self.id = id
        self.dbKey = dbKey
        self.time = time
        self.file = file
        self.name = name
        self.duration = duration.sanitizedTelemetry
        self.weight = weight.sanitizedTelemetry
        self.finalWeight = weight.sanitizedTelemetry
        self.temperature = temperature.sanitizedTelemetry
        self.status = status
        self.pushToBrewTime = pushToBrewTime
        self.profile = profile
        self.data = data
    }

    enum CodingKeys: String, CodingKey {
        case id
        case dbKey = "db_key"
        case time
        case file
        case name
        case duration
        case weight
        case finalWeight = "final_weight"
        case temperature
        case status
        case pushToBrewTime = "push_to_brew_time"
        case profile
        case data
    }
}

// MARK: - Telemetry Data Points & Sensors (Matching history.rs / emulator.rs 25 long keys)

public nonisolated struct MeticulousDataPointSensors: Codable, Sendable {
    public let external1: Double
    public let external2: Double
    public let barUp: Double
    public let barMidUp: Double
    public let barMidDown: Double
    public let barDown: Double
    public let tube: Double
    public let motorTemp: Double
    public let lamTemp: Double
    public let motorPosition: Double
    public let motorSpeed: Double
    public let motorPower: Double
    public let motorCurrent: Double
    public let bandheaterPower: Double
    public let bandheaterCurrent: Double
    public let pressureSensor: Double
    public let adc0: Double
    public let adc1: Double
    public let adc2: Double
    public let adc3: Double
    public let waterStatus: Bool
    public let motorThermistor: Double
    public let weightPrediction: Double
    public let kalmanWeight: Double
    public let predictedKalmanWeight: Double

    public init(temperature: Double, pressure: Double) {
        self.external1 = temperature.sanitizedTelemetry
        self.external2 = temperature.sanitizedTelemetry
        self.barUp = temperature.sanitizedTelemetry
        self.barMidUp = temperature.sanitizedTelemetry
        self.barMidDown = temperature.sanitizedTelemetry
        self.barDown = temperature.sanitizedTelemetry
        self.tube = temperature.sanitizedTelemetry
        self.motorTemp = 30.0
        self.lamTemp = 33.0
        self.motorPosition = 100.0
        self.motorSpeed = 0.0
        self.motorPower = 0.0
        self.motorCurrent = 0.0
        self.bandheaterPower = 0.0
        self.bandheaterCurrent = 0.0
        self.pressureSensor = pressure.sanitizedTelemetry
        self.adc0 = 0.0
        self.adc1 = 0.0
        self.adc2 = 0.0
        self.adc3 = 0.0
        self.waterStatus = true
        self.motorThermistor = 0.0
        self.weightPrediction = 0.0
        self.kalmanWeight = 0.0
        self.predictedKalmanWeight = 0.0
    }

    enum CodingKeys: String, CodingKey {
        case external1 = "external_1"
        case external2 = "external_2"
        case barUp = "bar_up"
        case barMidUp = "bar_mid_up"
        case barMidDown = "bar_mid_down"
        case barDown = "bar_down"
        case tube
        case motorTemp = "motor_temp"
        case lamTemp = "lam_temp"
        case motorPosition = "motor_position"
        case motorSpeed = "motor_speed"
        case motorPower = "motor_power"
        case motorCurrent = "motor_current"
        case bandheaterPower = "bandheater_power"
        case bandheaterCurrent = "bandheater_current"
        case pressureSensor = "pressure_sensor"
        case adc0 = "adc_0"
        case adc1 = "adc_1"
        case adc2 = "adc_2"
        case adc3 = "adc_3"
        case waterStatus = "water_status"
        case motorThermistor = "motor_thermistor"
        case weightPrediction = "weight_prediction"
        case kalmanWeight = "kalman_weight"
        case predictedKalmanWeight = "predicted_kalman_weight"
    }
}

public nonisolated struct MeticulousSetpointData: Codable, Sendable, Equatable {
    public let active: String?
    public let pressure: Double?
    public let flow: Double?
    public let temperature: Double?

    public init(
        active: String? = nil,
        pressure: Double? = nil,
        flow: Double? = nil,
        temperature: Double? = nil
    ) {
        self.active = active
        self.pressure = pressure?.sanitizedTelemetry
        self.flow = flow?.sanitizedTelemetry
        self.temperature = temperature?.sanitizedTelemetry
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(active, forKey: .active) // encodes null when nil
        try container.encodeIfPresent(pressure, forKey: .pressure)
        try container.encodeIfPresent(flow, forKey: .flow)
        try container.encodeIfPresent(temperature, forKey: .temperature)
    }

    enum CodingKeys: String, CodingKey {
        case active, pressure, flow, temperature
    }
}

public nonisolated struct MeticulousShotTelemetry: Codable, Sendable {
    public let pressure: Double
    public let flow: Double
    public let weight: Double
    public let temperature: Double
    public let gravimetricFlow: Double
    public let setpoints: MeticulousSetpointData

    public init(
        pressure: Double,
        flow: Double,
        weight: Double,
        temperature: Double,
        gravimetricFlow: Double,
        setpoints: MeticulousSetpointData = MeticulousSetpointData()
    ) {
        self.pressure = pressure.sanitizedTelemetry
        self.flow = flow.sanitizedTelemetry
        self.weight = weight.sanitizedTelemetry
        self.temperature = temperature.sanitizedTelemetry
        self.gravimetricFlow = gravimetricFlow.sanitizedTelemetry
        self.setpoints = setpoints
    }

    enum CodingKeys: String, CodingKey {
        case pressure
        case flow
        case weight
        case temperature
        case gravimetricFlow = "gravimetric_flow"
        case setpoints
    }
}

public nonisolated struct MeticulousDataPoint: Codable, Sendable {
    public let time: Int
    public let profileTime: Int
    public let status: String
    public let shot: MeticulousShotTelemetry
    public let sensors: MeticulousDataPointSensors

    public init(
        time: Int,
        profileTime: Int? = nil,
        status: String = "extracting",
        shot: MeticulousShotTelemetry,
        sensors: MeticulousDataPointSensors
    ) {
        self.time = time
        self.profileTime = profileTime ?? time
        self.status = status
        self.shot = shot
        self.sensors = sensors
    }

    enum CodingKeys: String, CodingKey {
        case time
        case profileTime = "profile_time"
        case status
        case shot
        case sensors
    }
}

// MARK: - Socket.IO Status & Sensor Messages (Matching bindings/socketio.d.ts)

public nonisolated struct MeticulousSensorData: Codable, Sendable {
    public let p: Double
    public let f: Double
    public let w: Double
    public let t: Double
    public let g: Double

    public init(p: Double = 0.0, f: Double = 0.0, w: Double = 0.0, t: Double = 93.0, g: Double = 0.0) {
        self.p = p.sanitizedTelemetry
        self.f = f.sanitizedTelemetry
        self.w = w.sanitizedTelemetry
        self.t = t.sanitizedTelemetry
        self.g = g.sanitizedTelemetry
    }
}

/// Socket.IO `sensors` event (`SensorsPayload` in `bindings/socketio.d.ts`).
public nonisolated struct MeticulousSensorsBroadcast: Codable, Sendable {
    public let tExt1: Double
    public let tExt2: Double
    public let tBarUp: Double
    public let tBarMu: Double
    public let tBarMd: Double
    public let tBarDown: Double
    public let tTube: Double
    public let tMotorTemp: Double
    public let lamTemp: Double
    public let p: Double
    public let a0: Double
    public let a1: Double
    public let a2: Double
    public let a3: Double
    public let mPos: Double
    public let mSpd: Double
    public let mPwr: Double
    public let mCur: Double
    public let bhPwr: Double
    public let bhCur: Double
    public let wStat: Bool
    public let motorTemp: Double
    public let weightPred: Double
    public let weightKalman: Double
    public let weightPredKalman: Double

    public init(temperature: Double = 93.0, pressure: Double = 0.0) {
        let t = temperature.sanitizedTelemetry
        self.tExt1 = t
        self.tExt2 = t
        self.tBarUp = t
        self.tBarMu = t
        self.tBarMd = t
        self.tBarDown = t
        self.tTube = t
        self.tMotorTemp = 30.0
        self.lamTemp = 33.0
        self.p = pressure.sanitizedTelemetry
        self.a0 = 0.0
        self.a1 = 0.0
        self.a2 = 0.0
        self.a3 = 0.0
        self.mPos = 100.0
        self.mSpd = 0.0
        self.mPwr = 0.0
        self.mCur = 0.0
        self.bhPwr = 0.0
        self.bhCur = 0.0
        self.wStat = true
        self.motorTemp = 30.0
        self.weightPred = 0.0
        self.weightKalman = 0.0
        self.weightPredKalman = 0.0
    }

    enum CodingKeys: String, CodingKey {
        case tExt1 = "t_ext_1"
        case tExt2 = "t_ext_2"
        case tBarUp = "t_bar_up"
        case tBarMu = "t_bar_mu"
        case tBarMd = "t_bar_md"
        case tBarDown = "t_bar_down"
        case tTube = "t_tube"
        case tMotorTemp = "t_motor_temp"
        case lamTemp = "lam_temp"
        case p
        case a0 = "a_0"
        case a1 = "a_1"
        case a2 = "a_2"
        case a3 = "a_3"
        case mPos = "m_pos"
        case mSpd = "m_spd"
        case mPwr = "m_pwr"
        case mCur = "m_cur"
        case bhPwr = "bh_pwr"
        case bhCur = "bh_cur"
        case wStat = "w_stat"
        case motorTemp = "motor_temp"
        case weightPred = "weight_pred"
        case weightKalman = "weight_kalman"
        case weightPredKalman = "weight_pred_kalman"
    }
}

public nonisolated struct MeticulousStatusData: Codable, Sendable {
    public let name: String
    public let sensors: MeticulousSensorData
    public let time: Int
    public let profileTime: Int
    public let profile: String
    public let loadedProfile: String
    public let id: String
    public let state: String
    public let extracting: Bool
    public let setpoints: MeticulousSetpointData

    public init(
        name: String = "Idle",
        sensors: MeticulousSensorData = MeticulousSensorData(),
        time: Int = 0,
        profileTime: Int = 0,
        profile: String = "Default Profile",
        loadedProfile: String = "Default Profile",
        id: String = "default-lever-01",
        state: String = "idle",
        extracting: Bool = false,
        setpoints: MeticulousSetpointData = MeticulousSetpointData()
    ) {
        self.name = name
        self.sensors = sensors
        self.time = time
        self.profileTime = profileTime
        self.profile = profile
        self.loadedProfile = loadedProfile
        self.id = id
        self.state = state
        self.extracting = extracting
        self.setpoints = setpoints
    }

    enum CodingKeys: String, CodingKey {
        case name, sensors, time, profile, id, state, extracting, setpoints
        case profileTime = "profile_time"
        case loadedProfile = "loaded_profile"
    }
}

public nonisolated struct MeticulousHistoryStats: Codable, Sendable {
    public let totalSavedShots: Int
    public let byProfile: [MeticulousProfileStat]

    public init(totalSavedShots: Int, byProfile: [MeticulousProfileStat]) {
        self.totalSavedShots = totalSavedShots
        self.byProfile = byProfile
    }
}

public nonisolated struct MeticulousProfileStat: Codable, Sendable {
    public let name: String
    public let count: Int
    public let profileVersions: Int

    public init(name: String, count: Int, profileVersions: Int = 1) {
        self.name = name
        self.count = count
        self.profileVersions = profileVersions
    }
}
