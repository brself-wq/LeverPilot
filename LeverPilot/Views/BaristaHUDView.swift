//
//  BaristaHUDView.swift
//  LeverPilot
//

import SwiftUI
import Charts
import MeticulousProfile

// MARK: - Discrete Coordinate & Progress Models (Nonisolated Value Types)

public nonisolated struct PlanPoint: Identifiable, Sendable {
    public let id: UUID
    public let x: Double
    public let y: Double
    
    public init(id: UUID = UUID(), x: Double, y: Double) {
        self.id = id
        self.x = x
        self.y = y
    }
}

public nonisolated struct ActualPoint: Identifiable, Sendable {
    public let id: UUID
    public let x: Double
    public let y: Double
    
    public init(id: UUID = UUID(), x: Double, y: Double) {
        self.id = id
        self.x = x
        self.y = y
    }
}

public nonisolated struct ExitTriggerProgressItem: Identifiable, Sendable {
    public let id: UUID
    public let sensorKey: SensorKey
    public let icon: String
    public let label: String
    public let currentString: String
    public let targetString: String
    public let progress: Double
    public let isLeading: Bool
    
    public init(id: UUID = UUID(), sensorKey: SensorKey, icon: String, label: String, currentString: String, targetString: String, progress: Double, isLeading: Bool) {
        self.id = id
        self.sensorKey = sensorKey
        self.icon = icon
        self.label = label
        self.currentString = currentString
        self.targetString = targetString
        self.progress = progress
        self.isLeading = isLeading
    }
}

public nonisolated enum StagePillState: Sendable {
    case completed
    case active
    case upcoming
}

public nonisolated struct StagePillItem: Identifiable, Sendable {
    public let id: UUID
    public let stageNumber: Int
    public let title: String
    public let icon: String
    public let state: StagePillState
    public let metric: SensorKey
    
    public init(
        id: UUID = UUID(),
        stageNumber: Int,
        title: String,
        icon: String,
        state: StagePillState,
        metric: SensorKey = .pressure
    ) {
        self.id = id
        self.stageNumber = stageNumber
        self.title = title
        self.icon = icon
        self.state = state
        self.metric = metric
    }
}

typealias LimitStatus = GuardrailStatus
extension GuidanceFrame {
    var activeLimit: GuardrailStatus? { guardrail }
}

// MARK: - Releasable Barista HUD Presentation View

public struct BaristaHUDView: View {
    let frame: GuidanceFrame
    let planCurve: [PlanPoint]
    let actualHistory: [ActualPoint]
    let exitTriggerItems: [ExitTriggerProgressItem]
    let stagePills: [StagePillItem]
    let domainLabel: String
    let finalWeightTarget: Double
    let nominalDuration: Double
    let windowSpan: Double
    let isAlarmActive: Bool
    
    // Explicit telemetry overrides with fallback to frame
    let elapsedTime: Double?
    let stageTime: Double?
    let actualWeight: Double?
    
    // Terminal Guidance State
    let approachProgress: Double?
    
    // Hardware Sensor Health Flags
    let isScaleStale: Bool
    let isPressureStale: Bool
    
    // Compact vertical telemetry flag (used when Replay's bottom bar shares <440pt height)
    let isCompactTelemetry: Bool
    
    @State private var alarmFlashPhase: Bool = false
    
    public init(
        frame: GuidanceFrame,
        planCurve: [PlanPoint],
        actualHistory: [ActualPoint],
        exitTriggerItems: [ExitTriggerProgressItem],
        stagePills: [StagePillItem],
        domainLabel: String = "TIME",
        finalWeightTarget: Double = 40.0,
        nominalDuration: Double = 32.0,
        windowSpan: Double = 25.0,
        isAlarmActive: Bool = false,
        elapsedTime: Double? = nil,
        stageTime: Double? = nil,
        actualWeight: Double? = nil,
        approachProgress: Double? = nil,
        isScaleStale: Bool = false,
        isPressureStale: Bool = false,
        isCompactTelemetry: Bool = false
    ) {
        self.frame = frame
        self.planCurve = planCurve
        self.actualHistory = actualHistory
        self.exitTriggerItems = exitTriggerItems
        self.stagePills = stagePills
        self.domainLabel = domainLabel
        self.finalWeightTarget = finalWeightTarget
        self.nominalDuration = nominalDuration
        self.windowSpan = windowSpan
        self.isAlarmActive = isAlarmActive
        self.elapsedTime = elapsedTime
        self.stageTime = stageTime
        self.actualWeight = actualWeight
        self.approachProgress = approachProgress
        self.isScaleStale = isScaleStale
        self.isPressureStale = isPressureStale
        self.isCompactTelemetry = isCompactTelemetry
    }
    
    private var displayElapsedTime: Double {
        elapsedTime ?? frame.elapsedTime
    }
    
    private var displayStageTime: Double {
        stageTime ?? frame.stageTime
    }
    
    private var displayActualWeight: Double {
        actualWeight ?? frame.actualWeight
    }
    
    private var activeStageNumber: Int? {
        stagePills.first(where: { $0.state == .active })?.stageNumber
    }
    
    public var body: some View {
        ZStack {
            Color.appFooter
                .ignoresSafeArea()
            
            VStack(spacing: 8) {
                topRailView
                
                HStack(spacing: 10) {
                    LeftCockpitView(
                        frame: frame,
                        displayElapsedTime: displayElapsedTime,
                        displayStageTime: displayStageTime,
                        displayActualWeight: displayActualWeight,
                        finalWeightTarget: finalWeightTarget,
                        isAlarmActive: isAlarmActive,
                        isCompactHeight: isCompactTelemetry
                    )
                    .frame(width: Theme.HUD.leftColumnWidth)
                    .frame(maxHeight: .infinity, alignment: .top)
                    
                    VStack(spacing: 8) {
                        StageDynamicsChartView(
                            planCurve: planCurve,
                            actualHistory: actualHistory,
                            domainLabel: domainLabel,
                            activeMetric: frame.activeMetric,
                            windowSpan: windowSpan,
                            approachProgress: approachProgress
                        )
                        
                        ExitTriggersPanelView(
                            exitTriggerItems: exitTriggerItems,
                            activeMetric: frame.activeMetric
                        )
                    }
                }
                .padding(.horizontal, 12)
            }
            .padding(.top, 4)
        }
        .overlay(
            RoundedRectangle(cornerRadius: 0)
                .stroke(isAlarmActive && alarmFlashPhase ? Theme.Telemetry.alert.opacity(0.85) : Color.clear, lineWidth: 6)
                .ignoresSafeArea()
        )
        .task(id: isAlarmActive) {
            if isAlarmActive {
                while !Task.isCancelled && isAlarmActive {
                    withAnimation(.easeInOut(duration: 0.35)) {
                        alarmFlashPhase.toggle()
                    }
                    try? await Task.sleep(for: .milliseconds(350))
                }
            } else {
                alarmFlashPhase = false
            }
        }
    }
    
    // MARK: - Top Rail: Profile Stages, Warning Chips & Macro Context
    
    @ViewBuilder
    private var topRailView: some View {
        HStack(spacing: 10) {
            if stagePills.isEmpty {
                Text("Standby — no active profile")
                    .font(.system(size: 10, weight: .semibold, design: .monospaced))
                    .foregroundStyle(.tertiary)
                    .padding(.vertical, 6)
            } else {
                ScrollViewReader { scrollProxy in
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(stagePills) { pill in
                                StagePill(
                                    stageNumber: pill.stageNumber,
                                    title: pill.title,
                                    icon: pill.icon,
                                    state: pill.state,
                                    metric: pill.metric
                                )
                                .id(pill.stageNumber)
                                
                                if pill.stageNumber < stagePills.count {
                                    Image(systemName: "chevron.right")
                                        .font(.system(size: 8))
                                        .foregroundStyle(.tertiary)
                                }
                            }
                        }
                        .padding(.horizontal, 2)
                    }
                    .onAppear {
                        if let target = activeStageNumber {
                            scrollProxy.scrollTo(target, anchor: .center)
                        }
                    }
                    .onChange(of: activeStageNumber) { _, target in
                        if let target {
                            withAnimation(.easeInOut(duration: 0.3)) {
                                scrollProxy.scrollTo(target, anchor: .center)
                            }
                        }
                    }
                }
            }
            
            Spacer(minLength: 4)
            
            // Sensor Staleness Warning Chips
            HStack(spacing: 8) {
                if isScaleStale {
                    amberWarningChip(icon: "scalemass.fill", text: "SCALE SIGNAL LOST")
                }
                if isPressureStale {
                    amberWarningChip(icon: "gauge.with.dots.needle.bottom.50percent", text: "PRESSURE DEVICE OFFLINE")
                }
            }
            .padding(.trailing, 48) // Clearance for top-trailing abort 'xmark' button
        }
        .avoidingWindowControls()
        .padding(.horizontal, 12)
        .frame(height: 32)
    }
    
    private func amberWarningChip(icon: String, text: String) -> some View {
        HStack(spacing: 5) {
            Image(systemName: icon)
                .font(.system(size: 8, weight: .bold))
            Text(text)
                .font(.system(size: 8, weight: .heavy, design: .monospaced))
        }
        .foregroundStyle(Color.telemetryWarning)
        .padding(.horizontal, 7)
        .padding(.vertical, 4)
        .background(Color.telemetryWarning.opacity(0.14))
        .overlay(
            RoundedRectangle(cornerRadius: Theme.Layout.controlRadius)
                .stroke(Color.telemetryWarning.opacity(0.35), lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: Theme.Layout.controlRadius))
        .transition(.opacity)
    }
}

// MARK: - StagePill

struct StagePill: View {
    let stageNumber: Int
    let title: String
    let icon: String
    let state: StagePillState
    let metric: SensorKey
    
    var body: some View {
        HStack(spacing: 6) {
            ZStack {
                Circle()
                    .fill(state == .active ? Theme.Surface.pillHighlight : Theme.Surface.control)
                    .frame(width: 20, height: 20)
                if state == .completed {
                    Image(systemName: "checkmark")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(Theme.Telemetry.pressure)
                } else {
                    Image(systemName: icon)
                        .font(.system(size: 9))
                        .foregroundStyle(state == .active ? .white : .secondary)
                }
            }
            
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 4) {
                    Text("STAGE \(stageNumber)")
                        .font(.system(size: 7, weight: .heavy, design: .monospaced))
                        .foregroundStyle(state == .active ? .secondary : .tertiary)
                    
                    Circle()
                        .fill(metric.themeColor)
                        .frame(width: 4, height: 4)
                }
                
                Text(title)
                    .font(.system(size: 10, weight: state == .active ? .bold : .medium))
                    .foregroundStyle(state == .active ? .primary : .secondary)
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(state == .active ? Theme.Surface.track : Theme.Surface.wellSubtle)
        .clipShape(RoundedRectangle(cornerRadius: Theme.Layout.controlRadius))
        .overlay(
            RoundedRectangle(cornerRadius: Theme.Layout.controlRadius)
                .strokeBorder(state == .active ? metric.themeColor.opacity(0.4) : Color.clear, lineWidth: 1)
        )
    }
}
