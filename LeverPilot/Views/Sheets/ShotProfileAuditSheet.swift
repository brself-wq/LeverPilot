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
        GeometryReader { proxy in
            let viewport = ViewportRegime(size: proxy.size)
            let isCompact = viewport.isCompact
            let hPad = isCompact
                ? Theme.Sheet.headerHorizontalPaddingCompact
                : Theme.Sheet.headerHorizontalPaddingRegular
            let headerVPad = viewport.isCompactHeight
                ? Theme.Sheet.headerVerticalPaddingCompact
                : Theme.Sheet.headerVerticalPaddingRegular
            let bodyPad = isCompact
                ? Theme.Sheet.bodyPaddingCompact
                : Theme.Sheet.bodyPaddingRegular
            let sectionSpacing = viewport.isCompactHeight
                ? Theme.Sheet.sectionSpacingCompact
                : Theme.Sheet.sectionSpacingRegular
            let availableTableWidth = max(480, proxy.size.width - (bodyPad * 2))
            
            VStack(spacing: 0) {
                // Pinned Header Bar
                headerBar(isCompact: isCompact)
                    .padding(.horizontal, hPad)
                    .padding(.vertical, headerVPad)
                    .background(Color.appOverlay)
                
                Divider().background(Theme.Border.hair)
                
                // Scrollable Content Canvas (Vertical Fluidity)
                ScrollView(.vertical, showsIndicators: true) {
                    VStack(alignment: .leading, spacing: sectionSpacing) {
                        // 1. Programmed Profile Inputs (Ground Truth Setpoints)
                        programmedInputsStrip
                        
                        // 2. Tabular Stage Ledger (Horizontal & Vertical Resilience)
                        stagesLedger(availableWidth: availableTableWidth)
                        
                        // 3. Profile Notes (Conditional Footer)
                        if hasProfileNotes {
                            profileNotesCard
                        }
                    }
                    .padding(bodyPad)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.appCanvas)
        }
        .macSheetMinFrame(
            minWidth: 560,
            minHeight: 480,
            idealWidth: 620,
            idealHeight: 600
        )
        .background(Color.appCanvas)
    }
    
    // MARK: - Header Bar
    
    private func headerBar(isCompact: Bool) -> some View {
        HStack(alignment: .center, spacing: 10) {
            VStack(alignment: .leading, spacing: isCompact ? 2 : 3) {
                HStack(spacing: 8) {
                    Text(shot.profileName.isEmpty ? "Archived Profile" : shot.profileName)
                        .font((isCompact ? Font.headline : Font.title3).weight(.black))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                    
                    Text("SNAPSHOT")
                        .font(.system(size: 8, weight: .black, design: .monospaced))
                        .foregroundStyle(.tertiary)
                        .fixedSize()
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Theme.Surface.control)
                        .clipShape(Capsule())
                }
                
                Text("Pulled on \(formattedDate(shot.timestamp)) • by \(profile?.author ?? "Unknown")")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
            }
            
            Spacer(minLength: 8)
            
            Button("Done", action: onDismiss)
                .buttonStyle(.bordered)
                .buttonBorderShape(.capsule)
                .tint(.white.opacity(0.85))
                .font(.system(size: 11, weight: .bold))
                .fixedSize()
        }
    }
    
    // MARK: - 1. Programmed Profile Inputs
    
    private var programmedInputsStrip: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("PROGRAMMED TARGETS")
                .font(.system(size: 9, weight: .black, design: .monospaced))
                .foregroundStyle(.tertiary)
            
            HStack(spacing: 12) {
                // Final Weight
                inputChip(
                    label: "FINAL WEIGHT",
                    value: DisplayFormatter.grams(shot.targetWeight, places: 1),
                    icon: "scalemass.fill",
                    color: Theme.Telemetry.weight
                )
                
                // Temperature
                inputChip(
                    label: "TEMPERATURE",
                    value: DisplayFormatter.temperature(shot.brewTemperature),
                    icon: "thermometer.medium",
                    color: .secondary
                )
                
                // Dose (if stamped)
                if let dose = shot.doseWeight {
                    inputChip(
                        label: "DOSE",
                        value: DisplayFormatter.grams(dose, places: 1),
                        icon: "cup.and.saucer.fill",
                        color: .secondary
                    )
                }
                
                Spacer(minLength: 0)
            }
            
            // Programmed Profile Variables (Horizontally Scrollable if many)
            if let vars = profile?.variables, !vars.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(vars, id: \.key) { v in
                            let formatted = DisplayFormatter.inlineCompact(v.value, unit: unitLabels[v.type.rawValue])
                            Text("\(v.name): \(formatted)")
                                .font(.system(size: 9, weight: .bold, design: .monospaced).monospacedDigit())
                                .foregroundStyle(.secondary)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 3)
                                .background(Theme.Surface.well)
                                .clipShape(RoundedRectangle(cornerRadius: Theme.Layout.pillRadius))
                        }
                    }
                }
                .padding(.top, 2)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.Surface.card)
        .clipShape(RoundedRectangle(cornerRadius: Theme.Layout.cardRadius))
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
                    .lineLimit(1)
                Text(value)
                    .font(.system(size: 12, weight: .bold, design: .monospaced).monospacedDigit())
                    .foregroundStyle(.white)
                    .lineLimit(1)
            }
        }
    }
    
    // MARK: - 2. Tabular Stage Ledger (Fits iPad Form Sheet Cleanly + Horizontal Scroll Fallback)
    
    private func stagesLedger(availableWidth: CGFloat) -> some View {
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
                    .frame(minWidth: min(availableWidth, 480), maxWidth: .infinity, alignment: .leading)
                }
                .background(Theme.Surface.card)
                .clipShape(RoundedRectangle(cornerRadius: Theme.Layout.cardRadius))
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
        HStack(spacing: 8) {
            Text("#")
                .frame(width: 22, alignment: .leading)
            Text("STAGE")
                .frame(minWidth: 88, alignment: .leading)
            Text("TYPE")
                .frame(width: 66, alignment: .leading)
            Text("TARGET")
                .frame(width: 90, alignment: .leading)
            Text("EXIT RULES")
                .frame(minWidth: 150, maxWidth: .infinity, alignment: .leading)
        }
        .font(.system(size: 8, weight: .heavy, design: .monospaced))
        .foregroundStyle(.tertiary)
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }
    
    private func stageTableRow(index: Int, stage: Stage) -> some View {
        let isPressure = stage.type == .pressure
        let swatchColor = isPressure ? Theme.Telemetry.pressure : Theme.Telemetry.flow
        
        return HStack(alignment: .center, spacing: 8) {
            // #
            Text(String(format: "%02d", index))
                .font(.system(size: 10, weight: .bold, design: .monospaced).monospacedDigit())
                .foregroundStyle(.tertiary)
                .frame(width: 22, alignment: .leading)
            
            // Stage Name
            Text(stage.name)
                .font(.system(size: 11, weight: .bold, design: .monospaced))
                .foregroundStyle(.white)
                .lineLimit(2)
                .frame(minWidth: 88, alignment: .leading)
            
            // Type Pill
            Text(stage.type.displayName.uppercased())
                .font(.system(size: 8, weight: .heavy, design: .monospaced))
                .foregroundStyle(swatchColor)
                .padding(.horizontal, 5)
                .padding(.vertical, 2)
                .background(swatchColor.opacity(0.12))
                .clipShape(Capsule())
                .frame(width: 66, alignment: .leading)
            
            // Target
            Text(formattedTarget(stage))
                .font(.system(size: 11, weight: .bold, design: .monospaced).monospacedDigit())
                .foregroundStyle(swatchColor)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .frame(width: 90, alignment: .leading)
            
            // Exit Rules & Limits (Unconstrained, Allows Multi-Line Wrap)
            VStack(alignment: .leading, spacing: 3) {
                if let triggers = stage.exitTriggers, !triggers.isEmpty {
                    Text(triggers.map { formattedExitTrigger($0) }.joined(separator: " • "))
                        .font(.system(size: 10, design: .monospaced).monospacedDigit())
                        .foregroundStyle(.white.opacity(0.85))
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    Text("No exit trigger")
                        .font(.system(size: 9, design: .monospaced))
                        .foregroundStyle(.tertiary)
                }
                
                if let limits = stage.limits, !limits.isEmpty {
                    Text(limits.map { formattedLimit($0) }.joined(separator: ", "))
                        .font(.system(size: 8, weight: .bold, design: .monospaced).monospacedDigit())
                        .foregroundStyle(Theme.Telemetry.warning.opacity(0.9))
                }
            }
            .frame(minWidth: 150, maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 12)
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
            .clipShape(RoundedRectangle(cornerRadius: Theme.Layout.cardRadius))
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
    
    private func formattedTarget(_ stage: Stage) -> String {
        let points = stage.dynamics.points
        guard !points.isEmpty else { return "—" }
        let unit = DisplayFormatter.normalizedUnit(unitLabels[stage.type.rawValue])
        let suffix = unit.isEmpty ? "" : " \(unit)"
        
        let startNum = points.first?.y.numericValue
        let endNum = points.last?.y.numericValue
        
        if let s = startNum, let e = endNum {
            if abs(s - e) < 0.05 {
                return "\(DisplayFormatter.compactDecimal(s))\(suffix)"
            } else {
                return "\(DisplayFormatter.compactDecimal(s)) ➔ \(DisplayFormatter.compactDecimal(e))\(suffix)"
            }
        }
        
        let startText = startNum.map { DisplayFormatter.compactDecimal($0) }
            ?? (points.first?.y.variableKey.map { "$\($0)" })
        let endText = endNum.map { DisplayFormatter.compactDecimal($0) }
            ?? (points.last?.y.variableKey.map { "$\($0)" })
        
        if let s = startText, let e = endText {
            return s == e ? "\(s)\(suffix)" : "\(s) ➔ \(e)\(suffix)"
        }
        return startText.map { "\($0)\(suffix)" } ?? "—"
    }
    
    private func formattedExitTrigger(_ trigger: ExitTrigger) -> String {
        let rawUnit = unitLabels[trigger.type.rawValue]
        let valueWithUnit: String
        if let num = trigger.value.numericValue {
            valueWithUnit = DisplayFormatter.inlineCompact(num, unit: rawUnit)
        } else if let key = trigger.value.variableKey {
            valueWithUnit = DisplayFormatter.inlineVariable(key, unit: rawUnit)
        } else {
            valueWithUnit = "—"
        }
        
        let symbol = DisplayFormatter.comparisonSymbol(trigger.resolvedComparison.rawValue)
        return "\(trigger.type.displayName) \(symbol) \(valueWithUnit)"
    }
    
    private func formattedLimit(_ limit: Limit) -> String {
        let rawUnit = unitLabels[limit.type.rawValue]
        let valueWithUnit: String
        if let num = limit.value.numericValue {
            valueWithUnit = DisplayFormatter.inlineCompact(num, unit: rawUnit)
        } else if let key = limit.value.variableKey {
            valueWithUnit = DisplayFormatter.inlineVariable(key, unit: rawUnit)
        } else {
            valueWithUnit = "—"
        }
        return "Limit ≤ \(valueWithUnit)"
    }
}
