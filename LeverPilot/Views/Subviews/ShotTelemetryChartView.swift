//
//  ShotTelemetryChartView.swift
//  LeverPilot
//

import SwiftUI
import Charts
import MeticulousProfile

public struct ShotTelemetryChartView: View {
    let shot: ShotRecord
    
    public init(shot: ShotRecord) {
        self.shot = shot
    }
    
    private var peakPressure: Double {
        shot.samples.map(\.pressure).max() ?? 0.0
    }
    
    private var peakFlow: Double {
        shot.samples.map(\.flow).max() ?? 0.0
    }
    
    private var yCeiling: Double {
        Self.calculateTightCeiling(peakPressure: peakPressure, peakFlow: peakFlow)
    }
    
    private var xCeiling: Double {
        let maxSampleTime = shot.samples.last?.timestamp ?? shot.duration
        return max(max(shot.duration, maxSampleTime) + 0.5, 10.0)
    }
    
    public var body: some View {
        let yMax = yCeiling
        let xMax = xCeiling
        let maxWeight = max(shot.finalWeight, 1.0)
        let weightFactor = (yMax * 0.78) / maxWeight
        let stageBoundaryTimes = Self.extractStageBoundaryTimes(samples: shot.samples)
        
        let yStride = yMax <= 6.0 ? 1.0 : 2.0
        let ySteps: [Double] = stride(from: 0.0, through: yMax, by: yStride).map { $0 }
        
        Chart {
            // Stage divider hairlines
            ForEach(stageBoundaryTimes, id: \.self) { boundaryTime in
                RuleMark(x: .value("Stage Divider", boundaryTime))
                    .lineStyle(StrokeStyle(lineWidth: 1.0, dash: [4, 3]))
                    .foregroundStyle(Color.white.opacity(0.22))
            }
            
            // Telemetry traces
            ForEach(shot.samples) { sample in
                LineMark(
                    x: .value("Time", sample.timestamp),
                    y: .value("Pressure", sample.pressure),
                    series: .value("Stream", "Pressure")
                )
                .foregroundStyle(Theme.Telemetry.pressure)
                .lineStyle(StrokeStyle(lineWidth: 2.2))
                .interpolationMethod(.monotone)
                
                LineMark(
                    x: .value("Time", sample.timestamp),
                    y: .value("Flow", sample.flow),
                    series: .value("Stream", "Flow")
                )
                .foregroundStyle(Theme.Telemetry.flow)
                .lineStyle(StrokeStyle(lineWidth: 1.8))
                .interpolationMethod(.monotone)
                
                LineMark(
                    x: .value("Time", sample.timestamp),
                    y: .value("Weight", sample.weight * weightFactor),
                    series: .value("Stream", "Weight")
                )
                .foregroundStyle(Theme.Telemetry.weight)
                .lineStyle(StrokeStyle(lineWidth: 2.0))
                .interpolationMethod(.monotone)
            }
            
            if let last = shot.samples.last {
                PointMark(
                    x: .value("Time", last.timestamp),
                    y: .value("Weight", last.weight * weightFactor)
                )
                .foregroundStyle(Theme.Telemetry.weight)
                .symbolSize(36)
            }
        }
        .chartXScale(domain: 0...xMax)
        .chartYScale(domain: 0...yMax)
        .chartYAxis {
            AxisMarks(position: .leading, values: ySteps) { val in
                if let flowVal = val.as(Double.self) {
                    AxisValueLabel {
                        Text("\(Int(flowVal))")
                            .font(.system(size: 9, weight: .bold, design: .monospaced))
                            .foregroundStyle(Theme.Telemetry.flow.opacity(0.85))
                    }
                }
            }
            AxisMarks(position: .trailing, values: ySteps) { val in
                AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5))
                    .foregroundStyle(Theme.Border.hair)
                if let pressVal = val.as(Double.self) {
                    AxisValueLabel {
                        Text("\(Int(pressVal))")
                            .font(.system(size: 9, weight: .bold, design: .monospaced))
                            .foregroundStyle(Theme.Telemetry.pressure.opacity(0.85))
                    }
                }
            }
        }
        .chartXAxis {
            AxisMarks(values: stride(from: 0.0, through: xMax, by: xMax > 35 ? 10.0 : 5.0).map { $0 }) {
                AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5, dash: [4, 4]))
                    .foregroundStyle(Theme.Border.hair)
                AxisValueLabel()
                    .font(.system(size: 9, design: .monospaced))
                    .foregroundStyle(.secondary)
            }
        }
    }
    
    // MARK: - Domain Helpers
    
    public static func calculateTightCeiling(peakPressure: Double, peakFlow: Double) -> Double {
        let maxObserved = max(peakPressure, peakFlow)
        let rawCeiling = maxObserved * 1.08 // Tight 8% headroom
        
        let steps: [Double] = [5.0, 6.0, 7.0, 8.0, 9.0, 10.0, 11.0, 12.0, 14.0]
        for step in steps {
            if rawCeiling <= step { return step }
        }
        return max(14.0, ceil(rawCeiling))
    }
    
    public static func extractStageBoundaryTimes(samples: [ShotSample]) -> [Double] {
        guard samples.count > 1 else { return [] }
        var boundaries: [Double] = []
        var lastStage = samples.first?.stageIndex ?? 0
        
        for sample in samples {
            if sample.stageIndex != lastStage {
                boundaries.append(sample.timestamp)
                lastStage = sample.stageIndex
            }
        }
        return boundaries
    }
}

// MARK: - Stage Sequence Breadcrumb Bar

public struct ShotStageBreadcrumbsView: View {
    let shot: ShotRecord
    
    public init(shot: ShotRecord) {
        self.shot = shot
    }
    
    private var stageNames: [String] {
        if let stages = shot.profileSnapshot?.stages, !stages.isEmpty {
            return stages.map(\.name)
        }
        return ["Infuse", "Ramp", "Extract", "Decline"]
    }
    
    public var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(Array(stageNames.enumerated()), id: \.offset) { index, name in
                    Text(name)
                        .font(.system(size: 9, weight: .bold, design: .monospaced))
                        .foregroundStyle(.secondary)
                    
                    if index < stageNames.count - 1 {
                        Text("➔")
                            .font(.system(size: 8, weight: .bold))
                            .foregroundStyle(Theme.Border.active)
                    }
                }
            }
        }
    }
}

// MARK: - 4-Card Telemetry Legend Footer

public struct ShotTelemetryMetricsFooter: View {
    let shot: ShotRecord
    let isCompactHeight: Bool
    
    public init(shot: ShotRecord, isCompactHeight: Bool = false) {
        self.shot = shot
        self.isCompactHeight = isCompactHeight
    }
    
    private var peakPressure: Double {
        shot.samples.map(\.pressure).max() ?? 0.0
    }
    
    private var peakFlow: Double {
        shot.samples.map(\.flow).max() ?? 0.0
    }
    
    public var body: some View {
        HStack(spacing: 8) {
            metricCard(
                category: "PEAK",
                title: "PRESSURE",
                value: DisplayFormatter.decimal(peakPressure, places: 1),
                unit: DisplayFormatter.normalizedUnit("bar"),
                swatchColor: Theme.Telemetry.pressure
            )
            
            metricCard(
                category: "PEAK",
                title: "FLOW",
                value: DisplayFormatter.decimal(peakFlow, places: 1),
                unit: DisplayFormatter.normalizedUnit("ml/s"),
                swatchColor: Theme.Telemetry.flow
            )
            
            metricCard(
                category: "FINAL",
                title: "WEIGHT",
                value: DisplayFormatter.decimal(shot.finalWeight, places: 1),
                unit: DisplayFormatter.normalizedUnit("g"),
                swatchColor: Theme.Telemetry.weight
            )
            
            metricCard(
                category: "FINAL",
                title: "TIME",
                value: DisplayFormatter.shotClock(shot.duration),
                unit: "",
                swatchColor: nil
            )
        }
    }
    
    private func metricCard(
        category: String,
        title: String,
        value: String,
        unit: String,
        swatchColor: Color?
    ) -> some View {
        VStack(alignment: .leading, spacing: isCompactHeight ? 2 : 3) {
            Text(category)
                .font(.system(size: 8, weight: .black, design: .monospaced))
                .foregroundStyle(.tertiary)
            
            HStack(spacing: 4) {
                if let swatchColor {
                    RoundedRectangle(cornerRadius: 1)
                        .fill(swatchColor)
                        .frame(width: 10, height: 2.5)
                }
                Text(title)
                    .font(.system(size: 9, weight: .black, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            
            HStack(alignment: .lastTextBaseline, spacing: 2) {
                Text(value)
                    .font(.system(size: isCompactHeight ? 15 : 17, weight: .black, design: .monospaced).monospacedDigit())
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                    .foregroundStyle(swatchColor ?? .white)
                
                if !unit.isEmpty {
                    Text(unit)
                        .font(.system(size: 8, weight: .bold, design: .monospaced))
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(.horizontal, 9)
        .padding(.vertical, isCompactHeight ? 5 : 7)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.Surface.card)
        .clipShape(RoundedRectangle(cornerRadius: Theme.Layout.cardRadius))
        .overlay(
            RoundedRectangle(cornerRadius: Theme.Layout.cardRadius)
                .stroke(Theme.Border.subtle, lineWidth: 1)
        )
    }
}
