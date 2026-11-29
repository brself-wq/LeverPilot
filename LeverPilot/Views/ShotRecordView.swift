//
//  ShotRecordView.swift
//  LeverPilot
//

import SwiftUI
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
                    // Header Bar: Profile Name & Barista Shorthand
                    headerBar(viewport: viewport)
                        .avoidingWindowControls()
                        .padding(.horizontal, hPad)
                        .padding(.vertical, headerVPad)
                        .background(Color.appOverlay)
                    
                    Divider().background(Theme.Border.subtle)
                    
                    // Content: Unified Forensic Telemetry Card
                    ViewThatFits(in: .vertical) {
                        telemetryCard(isFlexible: true, viewport: viewport)
                            .padding(cardOuterPad)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                        
                        ScrollView {
                            telemetryCard(isFlexible: false, viewport: viewport)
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
    
    private func headerBar(viewport: ViewportRegime) -> some View {
        let isCompact = viewport.isCompact
        let dose = record.doseWeight ?? 18.0
        
        return HStack(alignment: .center, spacing: 10) {
            VStack(alignment: .leading, spacing: viewport.isCompactHeight ? 2 : 3) {
                HStack(spacing: 8) {
                    Text(record.profileName.isEmpty ? "Extracted Shot" : record.profileName)
                        .font((isCompact ? Font.headline : Font.title3).weight(.black))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    
                    if record.isAborted {
                        Text("ABORTED")
                            .font(.system(size: 8, weight: .black, design: .monospaced))
                            .foregroundStyle(Theme.Telemetry.alert)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 2)
                            .background(Theme.Telemetry.alert.opacity(0.15), in: Capsule())
                    }
                }
                
                // Barista Shorthand matching History: Temp · Dose In ➔ Final Weight Out · Ratio
                HStack(spacing: 6) {
                    Text(DisplayFormatter.temperature(record.brewTemperature))
                        .foregroundStyle(.secondary)
                    
                    Text("·").foregroundStyle(.tertiary)
                    
                    Text("\(DisplayFormatter.grams(dose, places: 1)) In ➔ \(DisplayFormatter.grams(record.finalWeight, places: 1)) Out")
                        .foregroundStyle(.white.opacity(0.85))
                    
                    Text("·").foregroundStyle(.tertiary)
                    
                    Text(DisplayFormatter.brewRatio(dose: dose, output: record.finalWeight))
                        .fontWeight(.bold)
                        .foregroundStyle(.white.opacity(0.9))
                }
                .font(.system(size: 11, design: .monospaced).monospacedDigit())
                .lineLimit(1)
                .minimumScaleFactor(0.75)
            }
            
            Spacer(minLength: 4)
        }
    }
    
    // MARK: - Unified Telemetry Card
    
    private func telemetryCard(isFlexible: Bool, viewport: ViewportRegime) -> some View {
        let isCompact = viewport.isCompact
        let isCompactHeight = viewport.isCompactHeight
        
        return VStack(spacing: 0) {
            ShotTelemetryChartView(shot: record)
                .frame(
                    minHeight: isFlexible ? (isCompactHeight ? 140 : 240) : 300,
                    maxHeight: isFlexible ? .infinity : 300
                )
                .padding(.horizontal, isCompact ? 10 : 14)
                .padding(.top, isCompactHeight ? 8 : 14)
                .padding(.bottom, isCompactHeight ? 4 : 8)
            
            ShotStageBreadcrumbsView(shot: record)
                .padding(.horizontal, isCompact ? 12 : 16)
                .padding(.bottom, isCompactHeight ? 6 : 10)
            
            Divider().background(Theme.Border.hair)
            
            ShotTelemetryMetricsFooter(shot: record, isCompactHeight: isCompactHeight)
                .padding(.horizontal, isCompact ? 10 : 14)
                .padding(.vertical, isCompactHeight ? 6 : 10)
                .background(Theme.Surface.footer)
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
}
