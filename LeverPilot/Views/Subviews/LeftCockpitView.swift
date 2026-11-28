//
//  LeftCockpitView.swift
//  LeverPilot
//

import SwiftUI
import MeticulousProfile

public struct LeftCockpitView: View {
    let frame: GuidanceFrame
    let displayElapsedTime: Double
    let displayStageTime: Double
    let displayActualWeight: Double
    let finalWeightTarget: Double
    let isAlarmActive: Bool
    let isCompactHeight: Bool
    
    public init(
        frame: GuidanceFrame,
        displayElapsedTime: Double,
        displayStageTime: Double,
        displayActualWeight: Double,
        finalWeightTarget: Double,
        isAlarmActive: Bool,
        isCompactHeight: Bool = false
    ) {
        self.frame = frame
        self.displayElapsedTime = displayElapsedTime
        self.displayStageTime = displayStageTime
        self.displayActualWeight = displayActualWeight
        self.finalWeightTarget = finalWeightTarget
        self.isAlarmActive = isAlarmActive
        self.isCompactHeight = isCompactHeight
    }
    
    private var isOverrun: Bool {
        finalWeightTarget > 0 && displayActualWeight >= finalWeightTarget
    }
    
    private var cardStrokeStyle: AnyShapeStyle {
        if isOverrun {
            return AnyShapeStyle(Theme.Telemetry.blondingAmber.opacity(0.35))
        } else {
            return AnyShapeStyle(Theme.Border.glassGradient)
        }
    }
    
    private var themeColor: Color {
        frame.activeMetric.themeColor
    }
    
    private var themeIcon: String {
        switch frame.activeMetric {
        case .pressure: return "gauge.with.dots.needle.bottom.50percent"
        case .flow:     return "water.waves"
        case .power:    return "bolt.fill"
        default:        return "chart.xyaxis.line"
        }
    }
    
    private var unitString: String {
        switch frame.activeMetric {
        case .pressure: return DisplayFormatter.normalizedUnit("bar")
        case .flow:     return DisplayFormatter.normalizedUnit("ml/s")
        case .power:    return DisplayFormatter.normalizedUnit("%")
        default:        return ""
        }
    }
    
    public var body: some View {
        VStack(alignment: .leading, spacing: isCompactHeight ? 6 : 10) {
            
            // Macro Shot Status: Clocks & Weight Yield
            HStack(spacing: 8) {
                // Time Card
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 4) {
                        Image(systemName: "timer")
                            .font(.system(size: 10))
                            .foregroundStyle(.secondary)
                        Text(DisplayFormatter.paddedSeconds(displayElapsedTime))
                            .font(.system(size: 13, weight: .bold, design: .rounded).monospacedDigit())
                            .foregroundStyle(.primary)
                    }
                    Text("Stage: \(DisplayFormatter.seconds(displayStageTime, places: 1))")
                        .font(.system(size: 10, weight: .medium, design: .rounded).monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                
                // Weight Card (Blonding Transition on Target Overrun)
                VStack(alignment: .trailing, spacing: 2) {
                    HStack(spacing: 4) {
                        Image(systemName: "scalemass.fill")
                            .font(.system(size: 10))
                            .foregroundStyle(isOverrun ? Theme.Telemetry.blondingAmber : .secondary)
                        Text(DisplayFormatter.grams(displayActualWeight, places: 1))
                            .font(.system(size: 13, weight: .bold, design: .rounded).monospacedDigit())
                            .foregroundStyle(isOverrun ? Theme.Telemetry.blondingAmber : Color.telemetryWeight)
                    }
                    Text(finalWeightTarget > 0 ? "Target: \(DisplayFormatter.grams(finalWeightTarget, places: 1))" : "Target: --")
                        .font(.system(size: 10, weight: isOverrun ? .bold : .medium, design: .rounded).monospacedDigit())
                        .foregroundStyle(isOverrun ? Theme.Telemetry.blondingAmber.opacity(0.85) : .secondary)
                }
                .frame(maxWidth: .infinity, alignment: .trailing)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, isCompactHeight ? 4 : 6)
            .background(Theme.Surface.well)
            .clipShape(RoundedRectangle(cornerRadius: Theme.Layout.cardRadius))
            .overlay(
                RoundedRectangle(cornerRadius: Theme.Layout.cardRadius)
                    .strokeBorder(cardStrokeStyle, lineWidth: 1)
            )
            
            Divider().background(Theme.Border.hair)
            
            // Active Stage Maneuver: Title + Mode Badge
            HStack {
                Text(frame.stageName)
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.white.opacity(0.9))
                    .lineLimit(1)
                Spacer()
                HStack(spacing: 4) {
                    Image(systemName: themeIcon)
                    Text(frame.activeMetric.description.uppercased())
                }
                .font(.system(size: 10, weight: .heavy, design: .monospaced))
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(themeColor.opacity(0.18))
                .foregroundStyle(themeColor)
                .clipShape(Capsule())
            }
            
            // Big Actual Reading
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(DisplayFormatter.decimal(frame.actualValue, places: 1))
                    .font(.system(size: isCompactHeight ? 44 : 58, weight: .black, design: .rounded).monospacedDigit())
                    .foregroundStyle(themeColor)
                Text(unitString)
                    .font(.title3)
                    .fontWeight(.bold)
                    .foregroundStyle(.secondary)
            }
            .padding(.vertical, -4)
            
            // Target Setpoint & Delta Cue
            HStack(alignment: .center) {
                HStack(spacing: 4) {
                    Text("Target")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.tertiary)
                    Text(DisplayFormatter.decimal(frame.targetValue, places: 1))
                        .font(.system(.body, design: .rounded, weight: .bold).monospacedDigit())
                        .foregroundStyle(.primary)
                }
                
                Spacer()
                
                DeltaBadge(delta: frame.delta, metric: frame.activeMetric, unit: unitString)
            }
            
            Divider().background(Theme.Border.subtle)
            
            // LIMIT / Guardrail
            if let limit = frame.activeLimit {
                let limitColor = limit.metric.themeColor
                let limitIcon = limit.metric == .pressure ? "gauge.with.dots.needle.bottom.50percent" : "water.waves"
                let limitUnit = limit.metric == .pressure ? "bar" : "ml/s"
                
                VStack(alignment: .leading, spacing: isCompactHeight ? 3 : 5) {
                    HStack {
                        Image(systemName: isAlarmActive ? "exclamationmark.triangle.fill" : limitIcon)
                            .font(.system(size: 10))
                            .foregroundStyle(isAlarmActive ? Theme.Telemetry.alert : limitColor)
                        
                        Text(isAlarmActive ? "LIMIT BREACHED!" : "LIMIT")
                            .font(.system(size: 10, weight: .black, design: .monospaced))
                            .foregroundStyle(isAlarmActive ? Theme.Telemetry.alert : .secondary)
                        
                        Spacer()
                        
                        Text("\(limit.metric.description.capitalized) \(DisplayFormatter.comparisonSymbol("<=")) \(DisplayFormatter.inline(limit.limitValue, places: 1, unit: limitUnit))")
                            .font(.system(size: 10, weight: .bold, design: .rounded).monospacedDigit())
                            .foregroundStyle(isAlarmActive ? Theme.Telemetry.alert : limitColor)
                    }
                    
                    GeometryReader { geo in
                        let ratio = CGFloat(min(1.0, limit.actualValue / limit.limitValue))
                        ZStack(alignment: .leading) {
                            RoundedRectangle(cornerRadius: 2)
                                .fill(Theme.Surface.track)
                            RoundedRectangle(cornerRadius: 2)
                                .fill(isAlarmActive ? Theme.Telemetry.alert : (ratio > 0.8 ? Theme.Telemetry.warning : limitColor.opacity(0.85)))
                                .frame(width: geo.size.width * ratio)
                        }
                    }
                    .frame(height: 4)
                }
                .padding(.top, isCompactHeight ? 0 : 2)
            } else {
                Text("No limit active")
                    .font(.system(size: 10))
                    .foregroundStyle(.tertiary)
                    .padding(.top, isCompactHeight ? 0 : 2)
            }
        }
        .padding(isCompactHeight ? 10 : 14)
        .background(Theme.Surface.well)
        .clipShape(RoundedRectangle(cornerRadius: Theme.Layout.podRadius))
        .overlay(
            RoundedRectangle(cornerRadius: Theme.Layout.podRadius)
                .strokeBorder(Theme.Border.glassGradient, lineWidth: 1)
        )
    }
}

// MARK: - DeltaBadge (Channel-Aware Flight Director)

struct DeltaBadge: View {
    let delta: Double
    let metric: SensorKey
    let unit: String
    
    private var deadband: Double {
        metric == .pressure ? 0.4 : 0.3
    }
    
    private var isOver: Bool { delta > deadband }
    private var isUnder: Bool { delta < -deadband }
    
    private var channelColor: Color {
        metric.themeColor
    }
    
    var body: some View {
        HStack(spacing: 5) {
            if isOver {
                Image(systemName: "arrow.down")
                    .font(.system(size: 9, weight: .black))
                Text("+\(DisplayFormatter.decimal(delta, places: 1))")
                    .font(.system(.subheadline, design: .rounded, weight: .bold).monospacedDigit())
                Text("EASE OFF")
                    .font(.system(size: 9, weight: .heavy))
            } else if isUnder {
                Image(systemName: "arrow.up")
                    .font(.system(size: 9, weight: .black))
                Text(DisplayFormatter.decimal(delta, places: 1))
                    .font(.system(.subheadline, design: .rounded, weight: .bold).monospacedDigit())
                Text("PULL HARDER")
                    .font(.system(size: 9, weight: .heavy))
            } else {
                Image(systemName: "checkmark")
                    .font(.system(size: 9, weight: .black))
                    .foregroundStyle(.white)
                Text("ON TARGET")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(.white)
            }
        }
        .foregroundStyle(isOver || isUnder ? channelColor : .white)
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(isOver || isUnder ? channelColor.opacity(0.14) : Theme.Surface.control)
        .clipShape(RoundedRectangle(cornerRadius: Theme.Layout.controlRadius))
        .overlay(
            RoundedRectangle(cornerRadius: Theme.Layout.controlRadius)
                .strokeBorder(isOver || isUnder ? channelColor.opacity(0.40) : Color.clear, lineWidth: 1)
        )
    }
}
