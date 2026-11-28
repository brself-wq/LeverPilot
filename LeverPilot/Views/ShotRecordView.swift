//
//  ShotRecordView.swift
//  LeverPilot
//

import SwiftUI
import Charts
import MeticulousProfile

public struct ShotRecordView: View {
    let record: ShotRecord
    let onDismiss: () -> Void
    
    public init(
        record: ShotRecord,
        onDismiss: @escaping () -> Void
    ) {
        self.record = record
        self.onDismiss = onDismiss
    }
    
    private var peakPressure: Double {
        record.samples.map(\.pressure).max() ?? 0.0
    }
    
    private var peakFlow: Double {
        record.samples.map(\.flow).max() ?? 0.0
    }

    public var body: some View {
        ZStack {
            Color.appCanvas
                .ignoresSafeArea()
            
            GeometryReader { proxy in
                let viewport = ViewportRegime(size: proxy.size)
                let isCompact = viewport.isCompact
                let hPad = isCompact
                    ? Theme.Sheet.headerHorizontalPaddingCompact
                    : Theme.Sheet.headerHorizontalPaddingRegular
                let headerVPad = viewport.isCompactHeight
                    ? Theme.Sheet.headerVerticalPaddingCompact
                    : Theme.Sheet.headerVerticalPaddingRegular
                let footerVPad = viewport.isCompactHeight
                    ? Theme.Sheet.footerVerticalPaddingCompact
                    : Theme.Sheet.footerVerticalPaddingRegular
                let cardOuterPad = viewport.isCompactHeight ? 12.0 : 20.0
                
                VStack(spacing: 0) {
                    // Header Bar: Profile Name & Core Extraction Metrics
                    headerBar(isCompact: isCompact)
                        .avoidingWindowControls()
                        .padding(.horizontal, hPad)
                        .padding(.vertical, headerVPad)
                        .background(Color.appOverlay)
                    
                    Divider().background(Theme.Border.subtle)
                    
                    // Content: Responsive extraction graph card
                    ViewThatFits(in: .vertical) {
                        meticulousGraphCard(isFlexible: true, isCompactHeight: viewport.isCompactHeight)
                            .padding(cardOuterPad)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                        
                        ScrollView {
                            meticulousGraphCard(isFlexible: false, isCompactHeight: viewport.isCompactHeight)
                                .padding(cardOuterPad)
                        }
                    }
                    
                    Divider().background(Theme.Border.subtle)
                    
                    // Bottom Action Bar: Done gesture
                    footerBar(isCompactHeight: viewport.isCompactHeight)
                        .padding(.horizontal, hPad)
                        .padding(.vertical, footerVPad)
                        .background(Color.appFooter)
                }
            }
        }
    }
    
    // MARK: - Header
    
    private func headerBar(isCompact: Bool) -> some View {
        HStack {
            HStack(spacing: isCompact ? 10 : 12) {
                Text(record.profileName)
                    .font((isCompact ? Font.headline : Font.title3).weight(.black))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                
                HStack(spacing: 4) {
                    Image(systemName: "timer")
                    Text(DisplayFormatter.shotClock(record.duration))
                }
                .font(.system(size: 11, weight: .bold, design: .rounded).monospacedDigit())
                .foregroundStyle(.secondary)
                .fixedSize()
                
                HStack(spacing: 4) {
                    Image(systemName: "scalemass.fill")
                    Text(DisplayFormatter.grams(record.finalWeight, places: 1))
                }
                .font(.system(size: 11, weight: .bold, design: .rounded).monospacedDigit())
                .foregroundStyle(Color.telemetryWeight)
                .fixedSize()
                
                HStack(spacing: 4) {
                    Image(systemName: "thermometer.medium")
                    Text(DisplayFormatter.temperature(record.brewTemperature))
                }
                .font(.system(size: 11, weight: .bold, design: .rounded).monospacedDigit())
                .foregroundStyle(.secondary)
                .fixedSize()
            }
            
            Spacer(minLength: 4)
        }
    }
    
    // MARK: - Meticulous Graph Card
    
    private func meticulousGraphCard(isFlexible: Bool, isCompactHeight: Bool) -> some View {
        VStack(spacing: isCompactHeight ? 8 : 12) {
            HStack(spacing: 16) {
                legendItem(color: Color.telemetryPressure, label: "Pressure (bar)")
                legendItem(color: Color.telemetryFlow, label: "Flow (ml/s)")
                legendItem(color: Color.telemetryWeight, label: "Weight (g)")
                Spacer()
            }
            .padding(.horizontal, 14)
            .padding(.top, isCompactHeight ? 10 : 14)
            
            Chart {
                ForEach(record.samples) { sample in
                    LineMark(
                        x: .value("Time", sample.timestamp),
                        y: .value("Value", sample.pressure),
                        series: .value("Stream", "Pressure")
                    )
                    .foregroundStyle(Color.telemetryPressure)
                    .lineStyle(StrokeStyle(lineWidth: 2.2))
                    .interpolationMethod(.monotone)
                    
                    LineMark(
                        x: .value("Time", sample.timestamp),
                        y: .value("Value", sample.flow),
                        series: .value("Stream", "Flow")
                    )
                    .foregroundStyle(Color.telemetryFlow)
                    .lineStyle(StrokeStyle(lineWidth: 1.8))
                    .interpolationMethod(.monotone)
                    
                    LineMark(
                        x: .value("Time", sample.timestamp),
                        y: .value("Value", sample.weight * 0.2),
                        series: .value("Stream", "Weight")
                    )
                    .foregroundStyle(Color.telemetryWeight)
                    .lineStyle(StrokeStyle(lineWidth: 2.0))
                    .interpolationMethod(.monotone)
                }
                
                if let last = record.samples.last {
                    PointMark(x: .value("Time", last.timestamp), y: .value("Value", last.weight * 0.2))
                        .foregroundStyle(Color.telemetryWeight)
                        .symbolSize(60)
                    PointMark(x: .value("Time", last.timestamp), y: .value("Value", last.flow))
                        .foregroundStyle(Color.telemetryFlow)
                        .symbolSize(50)
                }
            }
            .chartYScale(domain: 0...14)
            .chartYAxis {
                AxisMarks(values: [0, 2, 4, 6, 8, 10, 12, 14]) {
                    AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5))
                        .foregroundStyle(Theme.Border.subtle)
                    AxisValueLabel()
                        .font(.system(size: 9, weight: .bold, design: .monospaced))
                        .foregroundStyle(.secondary)
                }
            }
            .chartXAxis {
                AxisMarks {
                    AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5, dash: [4, 4]))
                        .foregroundStyle(Theme.Border.hair)
                    AxisValueLabel()
                        .font(.system(size: 9, design: .monospaced))
                        .foregroundStyle(.secondary)
                }
            }
            .frame(minHeight: isFlexible ? (isCompactHeight ? 140 : 240) : 320, maxHeight: isFlexible ? .infinity : 320)
            .padding(.horizontal, 14)
            
            HStack {
                summaryMetric(label: "TIME", val: DisplayFormatter.shotClock(record.duration))
                Spacer()
                summaryMetric(label: "PEAK PRESSURE", val: DisplayFormatter.bar(peakPressure, places: 1))
                Spacer()
                summaryMetric(label: "PEAK FLOW", val: DisplayFormatter.flow(peakFlow, places: 1))
                Spacer()
                summaryMetric(label: "FINAL WEIGHT", val: DisplayFormatter.grams(record.finalWeight, places: 1), highlight: true)
            }
            .padding(.horizontal, 24)
            .padding(.vertical, isCompactHeight ? 8 : 12)
            .background(Theme.Surface.wellSubtle)
        }
        .frame(maxHeight: isFlexible ? .infinity : nil)
        .background(Color.appCard)
        .clipShape(RoundedRectangle(cornerRadius: Theme.Layout.podRadius))
        .overlay(
            RoundedRectangle(cornerRadius: Theme.Layout.podRadius)
                .strokeBorder(Theme.Border.glassGradient, lineWidth: 1)
        )
    }
    
    // MARK: - Bottom Footer Action Bar
    
    private func footerBar(isCompactHeight: Bool) -> some View {
        HStack {
            Spacer()
            
            // High-Contrast Primary Done Button
            Button(action: onDismiss) {
                HStack(spacing: 6) {
                    Image(systemName: "checkmark")
                        .font(.system(size: 11, weight: .black))
                    Text("Done")
                        .font(.system(size: 13, weight: .bold))
                }
                .foregroundStyle(.black)
                .padding(.horizontal, 28)
                .padding(.vertical, isCompactHeight ? 8 : 10)
                .background(Color.white)
                .clipShape(Capsule())
            }
            .buttonStyle(.plain)
        }
    }
    
    // MARK: - Helpers
    
    private func legendItem(color: Color, label: String) -> some View {
        HStack(spacing: 5) {
            Circle().fill(color).frame(width: 6, height: 6)
            Text(label).font(.system(size: 10, weight: .bold, design: .monospaced)).foregroundStyle(.secondary)
        }
    }
    
    private func summaryMetric(label: String, val: String, highlight: Bool = false) -> some View {
        VStack(spacing: 2) {
            Text(val)
                .font(.system(size: 15, weight: .black, design: .rounded).monospacedDigit())
                .foregroundStyle(highlight ? Color.telemetryWeight : .white)
            Text(label)
                .font(.system(size: 8, weight: .heavy, design: .monospaced))
                .foregroundStyle(.tertiary)
        }
    }
}
