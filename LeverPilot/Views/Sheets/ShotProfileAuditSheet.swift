//
//  ShotProfileAuditSheet.swift
//  LeverPilot
//

import SwiftUI
import MeticulousProfile

public struct ShotProfileAuditSheet: View {
    let shot: ShotRecord
    let onDismiss: () -> Void
    
    public init(shot: ShotRecord, onDismiss: @escaping () -> Void) {
        self.shot = shot
        self.onDismiss = onDismiss
    }
    
    private var profile: Profile? {
        shot.profileSnapshot
    }
    
    public var body: some View {
        VStack(spacing: 0) {
            // Header Bar
            headerBar
                .padding(.horizontal, 24)
                .padding(.vertical, 16)
                .background(Color.appOverlay)
            
            Divider().background(Theme.Border.hair)
            
            // Scrollable Content Canvas (Vertical Fluidity)
            ScrollView(.vertical, showsIndicators: true) {
                VStack(alignment: .leading, spacing: 20) {
                    // 1. Programmed Recipe Inputs (Ground Truth Setpoints)
                    programmedInputsStrip
                    
                    // 2. Tabular Stage Ledger (Horizontal & Vertical Resilience)
                    stagesLedger
                    
                    // 3. Profile Notes (Conditional Footer)
                    if hasProfileNotes {
                        profileNotesCard
                    }
                }
                .padding(24)
            }
        }
        .frame(minWidth: 560, minHeight: 480)
        .background(Color.appCanvas)
    }
    
    // MARK: - Header Bar
    
    private var headerBar: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 8) {
                    Text(shot.profileName.isEmpty ? "Archived Profile" : shot.profileName)
                        .font(.title3.weight(.black))
                        .foregroundStyle(.white)
                    
                    Text("SNAPSHOT")
                        .font(.system(size: 8, weight: .black, design: .monospaced))
                        .foregroundStyle(.tertiary)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color.white.opacity(0.06))
                        .clipShape(Capsule())
                }
                
                Text("Pulled on \(formattedDate(shot.timestamp)) • by \(profile?.author ?? "Unknown")")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            
            Spacer()
            
            Button("Done", action: onDismiss)
                .buttonStyle(.bordered)
                .buttonBorderShape(.capsule)
                .tint(.white.opacity(0.85))
                .font(.system(size: 11, weight: .bold))
        }
    }
    
    // MARK: - 1. Programmed Recipe Inputs
    
    private var programmedInputsStrip: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("PROGRAMMED TARGETS")
                .font(.system(size: 9, weight: .black, design: .monospaced))
                .foregroundStyle(.tertiary)
            
            HStack(spacing: 12) {
                // Target Final Weight
                inputChip(
                    label: "TARGET YIELD",
                    value: String(format: "%.1fg", shot.targetWeight),
                    icon: "scalemass.fill",
                    color: Theme.Telemetry.weight
                )
                
                // Programmed Temperature
                inputChip(
                    label: "WATER TEMP",
                    value: String(format: "%.0f°C", shot.brewTemperature),
                    icon: "thermometer.medium",
                    color: .secondary
                )
                
                // Basket Dose (if stamped)
                if let dose = shot.doseWeight {
                    inputChip(
                        label: "BASKET DOSE",
                        value: String(format: "%.1fg", dose),
                        icon: "cup.and.saucer.fill",
                        color: .secondary
                    )
                }
                
                Spacer()
            }
            
            // Programmed Profile Variables (Horizontally Scrollable if many)
            if let vars = profile?.variables, !vars.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(vars, id: \.key) { v in
                            let unit = unitLabels[v.type.rawValue] ?? ""
                            Text("$\(v.key): \(formatValue(v.value))\(unit)")
                                .font(.system(size: 9, weight: .bold, design: .monospaced))
                                .foregroundStyle(.secondary)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 3)
                                .background(Color.white.opacity(0.04))
                                .clipShape(RoundedRectangle(cornerRadius: 4))
                        }
                    }
                }
                .padding(.top, 2)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.Surface.card)
        .cornerRadius(Theme.Layout.cardRadius)
        .overlay(
            RoundedRectangle(cornerRadius: Theme.Layout.cardRadius)
                .stroke(Theme.Border.subtle, lineWidth: 1)
        )
    }
    
    private func inputChip(label: String, value: String, icon: String, color: Color) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icon)
                .font(.system(size: 11))
                .foregroundStyle(color)
            
            VStack(alignment: .leading, spacing: 1) {
                Text(label)
                    .font(.system(size: 8, weight: .heavy, design: .monospaced))
                    .foregroundStyle(.tertiary)
                Text(value)
                    .font(.system(size: 12, weight: .bold, design: .monospaced))
                    .foregroundStyle(.white)
            }
        }
    }
    
    // MARK: - 2. Tabular Stage Ledger (With Horizontal Scroll Resilience)
    
    private var stagesLedger: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("STAGE SEQUENCE")
                .font(.system(size: 9, weight: .black, design: .monospaced))
                .foregroundStyle(.tertiary)
            
            if let stages = profile?.stages, !stages.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    VStack(spacing: 0) {
                        // Table Header Row
                        tableHeader
                        
                        Divider().background(Theme.Border.hair)
                        
                        // Table Rows with Hairline Separators
                        ForEach(Array(stages.enumerated()), id: \.offset) { index, stage in
                            stageTableRow(index: index + 1, stage: stage)
                            
                            if index < stages.count - 1 {
                                Divider().background(Theme.Border.hair.opacity(0.5))
                            }
                        }
                    }
                    .frame(minWidth: 560, alignment: .leading)
                }
                .background(Theme.Surface.card)
                .cornerRadius(Theme.Layout.cardRadius)
                .overlay(
                    RoundedRectangle(cornerRadius: Theme.Layout.cardRadius)
                        .stroke(Theme.Border.subtle, lineWidth: 1)
                )
            } else {
                Text("No stage configuration was stamped into this shot record.")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .padding(12)
            }
        }
    }
    
    private var tableHeader: some View {
        HStack(spacing: 12) {
            Text("#")
                .frame(width: 24, alignment: .leading)
            Text("STAGE")
                .frame(minWidth: 100, alignment: .leading)
            Text("TYPE")
                .frame(width: 70, alignment: .leading)
            Text("TARGET")
                .frame(width: 100, alignment: .leading)
            Text("EXIT RULES")
                .frame(minWidth: 200, maxWidth: .infinity, alignment: .leading)
        }
        .font(.system(size: 8, weight: .heavy, design: .monospaced))
        .foregroundStyle(.tertiary)
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
    }
    
    private func stageTableRow(index: Int, stage: Stage) -> some View {
        let isPressure = stage.type == .pressure
        let swatchColor = isPressure ? Theme.Telemetry.pressure : Theme.Telemetry.flow
        
        return HStack(alignment: .center, spacing: 12) {
            // #
            Text(String(format: "%02d", index))
                .font(.system(size: 10, weight: .bold, design: .monospaced))
                .foregroundStyle(.tertiary)
                .frame(width: 24, alignment: .leading)
            
            // Stage Name
            Text(stage.name.uppercased())
                .font(.system(size: 11, weight: .bold, design: .monospaced))
                .foregroundStyle(.white)
                .lineLimit(2)
                .frame(minWidth: 100, alignment: .leading)
            
            // Type Pill
            Text(stage.type.displayName.uppercased())
                .font(.system(size: 8, weight: .heavy, design: .monospaced))
                .foregroundStyle(swatchColor)
                .padding(.horizontal, 5)
                .padding(.vertical, 2)
                .background(swatchColor.opacity(0.12))
                .clipShape(Capsule())
                .frame(width: 70, alignment: .leading)
            
            // Target
            Text(formattedTarget(stage))
                .font(.system(size: 11, weight: .bold, design: .monospaced))
                .foregroundStyle(swatchColor)
                .lineLimit(1)
                .frame(width: 100, alignment: .leading)
            
            // Exit Rules & Limits (Unconstrained, Allows Multi-Line Wrap)
            VStack(alignment: .leading, spacing: 3) {
                if let triggers = stage.exitTriggers, !triggers.isEmpty {
                    Text(triggers.map { formattedExitTrigger($0) }.joined(separator: "  •  "))
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.85))
                        .fixedSize(horizontal: false, vertical: true) // Prevents ellipsis truncation
                } else {
                    Text("Manual Cutoff")
                        .font(.system(size: 9, design: .monospaced))
                        .foregroundStyle(.tertiary)
                }
                
                if let limits = stage.limits, !limits.isEmpty {
                    Text(limits.map { formattedLimit($0) }.joined(separator: ", "))
                        .font(.system(size: 8, weight: .bold, design: .monospaced))
                        .foregroundStyle(Color.orange.opacity(0.85))
                }
            }
            .frame(minWidth: 200, maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }
    
    // MARK: - 3. Profile Notes (Conditional Footer)
    
    private var hasProfileNotes: Bool {
        if let desc = profile?.display?.description ?? profile?.display?.shortDescription {
            return !desc.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
        return false
    }
    
    @ViewBuilder
    private var profileNotesCard: some View {
        if let desc = profile?.display?.description ?? profile?.display?.shortDescription, !desc.isEmpty {
            VStack(alignment: .leading, spacing: 4) {
                Text("PROFILE NOTES")
                    .font(.system(size: 8, weight: .heavy, design: .monospaced))
                    .foregroundStyle(.tertiary)
                Text(desc)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .lineSpacing(2)
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.Surface.card)
            .cornerRadius(Theme.Layout.cardRadius)
            .overlay(
                RoundedRectangle(cornerRadius: Theme.Layout.cardRadius)
                    .stroke(Theme.Border.subtle, lineWidth: 1)
            )
        }
    }
    
    // MARK: - Formatters
    
    private func formattedDate(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        return formatter.string(from: date)
    }
    
    private func formatValue(_ value: Double) -> String {
        value.truncatingRemainder(dividingBy: 1) == 0
            ? String(format: "%.0f", value)
            : String(format: "%.1f", value)
    }
    
    private func formattedTarget(_ stage: Stage) -> String {
        let points = stage.dynamics.points
        guard !points.isEmpty else { return "—" }
        let unit = unitLabels[stage.type.rawValue] ?? ""
        
        let startVal = points.first?.y.numericValue
        let endVal = points.last?.y.numericValue
        
        if let s = startVal, let e = endVal {
            if abs(s - e) < 0.05 {
                return "\(formatValue(s)) \(unit)"
            } else {
                return "\(formatValue(s)) ➔ \(formatValue(e)) \(unit)"
            }
        } else if let s = startVal {
            return "\(formatValue(s)) \(unit)"
        }
        return "—"
    }
    
    private func formattedExitTrigger(_ trigger: ExitTrigger) -> String {
        let valString = trigger.value.numericValue.map { formatValue($0) }
            ?? (trigger.value.variableKey.map { "$\($0)" } ?? "—")
        let unit = unitLabels[trigger.type.rawValue] ?? ""
        let symbol = trigger.resolvedComparison.rawValue
        return "\(trigger.type.displayName) \(symbol) \(valString)\(unit)"
    }
    
    private func formattedLimit(_ limit: Limit) -> String {
        let valString = limit.value.numericValue.map { formatValue($0) } ?? "—"
        let unit = unitLabels[limit.type.rawValue] ?? ""
        return "Limit ≤ \(valString)\(unit)"
    }
}
