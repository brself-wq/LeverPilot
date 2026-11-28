//
//  ExitTriggersPanelView.swift
//  LeverPilot
//

import SwiftUI
import MeticulousProfile

public struct ExitTriggersPanelView: View {
    let exitTriggerItems: [ExitTriggerProgressItem]
    let activeMetric: SensorKey
    
    public init(
        exitTriggerItems: [ExitTriggerProgressItem],
        activeMetric: SensorKey
    ) {
        self.exitTriggerItems = exitTriggerItems
        self.activeMetric = activeMetric
    }
    
    private var themeColor: Color {
        activeMetric.themeColor
    }
    
    private func itemColor(for item: ExitTriggerProgressItem) -> Color {
        // Both weight overruns and the completed target state glow in Blonding Amber
        if item.label == "Profile Complete" || (item.sensorKey == .weight && item.progress >= 1.0) {
            return Theme.Telemetry.blondingAmber
        }
        return item.sensorKey.themeColor
    }
    
    private func strokeColor(for item: ExitTriggerProgressItem) -> Color {
        guard item.isLeading else { return Color.clear }
        if item.label == "Profile Complete" || (item.sensorKey == .weight && item.progress >= 1.0) {
            return Theme.Telemetry.blondingAmber.opacity(0.4)
        }
        return themeColor.opacity(0.4)
    }
    
    public var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(exitTriggerItems.first?.label == "Final Weight Cutoff" ? "FINAL WEIGHT CUTOFF" : "EXIT TRIGGERS")
                    .font(.system(size: 11, weight: .black, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Spacer(minLength: 6)
                if let leading = exitTriggerItems.first(where: { $0.isLeading }) {
                    let leadingColor = itemColor(for: leading)
                    
                    Text("\(leading.label.uppercased()) LEADING (\(Int(leading.progress * 100))%)")
                        .font(.system(size: 11, weight: .black, design: .monospaced).monospacedDigit())
                        .foregroundStyle(leadingColor)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
            }
            
            if exitTriggerItems.isEmpty {
                HStack {
                    Text("No exit triggers active")
                        .font(.system(size: 11))
                        .foregroundStyle(.tertiary)
                    Spacer()
                }
                .padding(8)
            } else {
                HStack(spacing: 12) {
                    ForEach(exitTriggerItems) { item in
                        let isBlonding = item.label == "Profile Complete" || (item.sensorKey == .weight && item.progress >= 1.0)
                        let color = itemColor(for: item)
                        
                        VStack(alignment: .leading, spacing: 4) {
                            HStack(spacing: 4) {
                                Image(systemName: item.icon)
                                    .font(.system(size: 11))
                                    .foregroundStyle(item.isLeading ? color : .secondary)
                                Text(item.label)
                                    .font(.system(size: 11, weight: item.isLeading ? .bold : .medium))
                                    .foregroundStyle(item.isLeading ? .primary : .secondary)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.8)
                                Spacer(minLength: 4)
                                Text("\(item.currentString) / \(item.targetString)")
                                    .font(.system(size: 10, weight: .medium, design: .monospaced).monospacedDigit())
                                    .foregroundStyle(isBlonding ? Theme.Telemetry.blondingAmber : .secondary)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.75)
                            }
                            
                            GeometryReader { geo in
                                let clampedRatio = CGFloat(min(1.0, max(0.0, item.progress)))
                                ZStack(alignment: .leading) {
                                    RoundedRectangle(cornerRadius: 3)
                                        .fill(Theme.Surface.track)
                                    RoundedRectangle(cornerRadius: 3)
                                        .fill(item.isLeading ? color : Theme.Border.active)
                                        .frame(width: geo.size.width * clampedRatio)
                                }
                            }
                            .frame(height: 5)
                        }
                        .padding(8)
                        .background(item.isLeading ? Theme.Surface.control : Theme.Surface.wellSubtle)
                        .clipShape(RoundedRectangle(cornerRadius: Theme.Layout.controlRadius))
                        .overlay(
                            RoundedRectangle(cornerRadius: Theme.Layout.controlRadius)
                                .stroke(strokeColor(for: item), lineWidth: 1)
                        )
                    }
                }
            }
        }
        .padding(10)
        .background(Theme.Surface.well)
        .clipShape(RoundedRectangle(cornerRadius: Theme.Layout.wellRadius))
    }
}
