//
//  ProfileSummarySheet.swift
//  LeverPilot
//

import SwiftUI
import MeticulousProfile

public struct ProfileSummarySheet: View {
    let profile: Profile
    let baseProfile: Profile
    let dose: Double
    let defaultDose: Double
    let hasOverride: Bool
    let onDismiss: () -> Void
    
    public init(
        profile: Profile,
        baseProfile: Profile,
        dose: Double,
        defaultDose: Double,
        hasOverride: Bool,
        onDismiss: @escaping () -> Void
    ) {
        self.profile = profile
        self.baseProfile = baseProfile
        self.dose = dose
        self.defaultDose = defaultDose
        self.hasOverride = hasOverride
        self.onDismiss = onDismiss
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
            
            VStack(spacing: 0) {
                // 1. Pinned Header Bar
                dossierHeader(isCompact: isCompact)
                    .padding(.horizontal, hPad)
                    .padding(.vertical, headerVPad)
                    .background(Color.appOverlay)
                
                Divider().background(Theme.Border.hair)
                
                // 2. Scrollable Content Canvas
                ScrollView {
                    VStack(alignment: .leading, spacing: sectionSpacing) {
                        // Stage Sequence Trail (Horizontally scrollable for 5+ stages)
                        stageBreadcrumbs
                            .padding(.top, viewport.isCompactHeight ? 0 : 4)
                        
                        // Stage Pods
                        stagesDeck
                        
                        // Compact Variables Strip (Only rendered if profile defines variables)
                        if !profile.variables.isEmpty {
                            variablesStrip
                        }
                        
                        // Profile Description (if present)
                        if let description = profile.display?.description ?? profile.display?.shortDescription,
                           !description.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            descriptionCard(description)
                        }
                    }
                    .padding(bodyPad)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.appCanvas)
        }
        .macSheetMinFrame(
            minWidth: Theme.Sheet.macStandardMinSize.width,
            minHeight: 460,
            idealWidth: Theme.Sheet.macStandardIdealSize.width,
            idealHeight: 580
        )
        .background(Color.appCanvas)
    }
    
    // MARK: - Header Bar (With Inline Barista Shorthand)
    
    private func dossierHeader(isCompact: Bool) -> some View {
        HStack(alignment: .center, spacing: 10) {
            VStack(alignment: .leading, spacing: isCompact ? 2 : 4) {
                HStack(spacing: 8) {
                    Text(profile.name)
                        .font(.system(size: isCompact ? 15 : 17, weight: .bold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                    
                    Text("by \(profile.author)")
                        .font(.system(size: isCompact ? 11 : 12))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    
                    if hasOverride {
                        HStack(spacing: 4) {
                            Circle()
                                .fill(Color.white)
                                .frame(width: 4, height: 4)
                            Text("OVERRIDDEN")
                                .font(.system(size: 8, weight: .heavy, design: .monospaced))
                                .foregroundStyle(.white)
                        }
                        .fixedSize()
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Theme.Surface.pillHighlight)
                        .clipShape(Capsule())
                    }
                }
                
                // Single-Line Profile Shorthand: Temp · Dose In ➔ Final Weight Out · Ratio
                recipeShorthandLine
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
    
    // MARK: - Profile Shorthand Line
    
    private var recipeShorthandLine: some View {
        let isTempDiff = abs(profile.temperature - baseProfile.temperature) > 0.1
        let isDoseDiff = abs(dose - defaultDose) > 0.05
        let isWeightDiff = abs(profile.finalWeight - baseProfile.finalWeight) > 0.05
        
        return HStack(spacing: 6) {
            // Temperature
            HStack(spacing: 3) {
                Text(DisplayFormatter.temperature(profile.temperature))
                    .foregroundStyle(.secondary)
                if isTempDiff {
                    strikethroughDiff(DisplayFormatter.temperature(baseProfile.temperature))
                }
            }
            
            Text("·").foregroundStyle(.tertiary)
            
            // Dose In ➔ Final Weight Out
            HStack(spacing: 4) {
                Text(DisplayFormatter.grams(dose, places: 1))
                    .foregroundStyle(.white.opacity(0.85))
                if isDoseDiff {
                    strikethroughDiff(DisplayFormatter.grams(defaultDose, places: 1))
                }
                
                Text("In ➔")
                    .foregroundStyle(.tertiary)
                
                Text(DisplayFormatter.grams(profile.finalWeight, places: 1))
                    .foregroundStyle(.white.opacity(0.85))
                if isWeightDiff {
                    strikethroughDiff(DisplayFormatter.grams(baseProfile.finalWeight, places: 1))
                }
                Text("Out")
                    .foregroundStyle(.tertiary)
            }
            
            Text("·").foregroundStyle(.tertiary)
            
            // Ratio
            Text(DisplayFormatter.brewRatio(dose: dose, output: profile.finalWeight))
                .fontWeight(.bold)
                .foregroundStyle(.white.opacity(0.9))
        }
        .font(.system(size: 11, design: .monospaced).monospacedDigit())
        .lineLimit(1)
        .minimumScaleFactor(0.8)
    }
    
    private func strikethroughDiff(_ value: String) -> some View {
        HStack(spacing: 0) {
            Text("(")
            Text(value).strikethrough()
            Text(")")
        }
        .foregroundStyle(.tertiary)
    }
    
    // MARK: - Stage Breadcrumb Sequence Bar (Scrollable for 5+ Stages)
    
    private var stageBreadcrumbs: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(Array(profile.stages.enumerated()), id: \.offset) { index, stage in
                    Text(stage.name)
                        .font(.system(size: 10, weight: .semibold, design: .monospaced))
                        .foregroundStyle(.secondary)
                    
                    if index < profile.stages.count - 1 {
                        Text("➔")
                            .font(.system(size: 8, weight: .bold))
                            .foregroundStyle(Theme.Border.active)
                    }
                }
            }
        }
    }
    
    // MARK: - Stage Deck
    
    private var stagesDeck: some View {
        let columns = [
            GridItem(.adaptive(minimum: 220, maximum: 320), spacing: 10)
        ]
        
        return LazyVGrid(columns: columns, spacing: 10) {
            ForEach(Array(profile.stages.enumerated()), id: \.offset) { index, stage in
                stagePodCard(index: index + 1, stage: stage)
            }
        }
    }
    
    private func stagePodCard(index: Int, stage: Stage) -> some View {
        let isPressure = stage.type == .pressure
        let swatchColor = isPressure ? Theme.Telemetry.pressure : Theme.Telemetry.flow
        let unit = DisplayFormatter.normalizedUnit(unitLabels[stage.type.rawValue])
        
        return VStack(alignment: .leading, spacing: 6) {
            // Row 1: CATEGORY (STAGE 01) & Limit Chip
            HStack {
                Text(String(format: "STAGE %02d", index))
                    .font(.system(size: 8, weight: .black, design: .monospaced))
                    .foregroundStyle(.tertiary)
                
                Spacer(minLength: 4)
                
                if let limits = stage.limits, !limits.isEmpty {
                    Text(limits.map { formattedLimit($0) }.joined(separator: ", "))
                        .font(.system(size: 8, weight: .bold, design: .monospaced).monospacedDigit())
                        .foregroundStyle(Theme.Telemetry.warning.opacity(0.9))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
            }
            
            // Row 2: SWATCH + STAGE NAME
            HStack(spacing: 6) {
                RoundedRectangle(cornerRadius: 1)
                    .fill(swatchColor)
                    .frame(width: 10, height: 2.5)
                
                Text(stage.name)
                    .font(.system(size: 12, weight: .bold, design: .monospaced))
                    .foregroundStyle(.white)
                    .lineLimit(1)
            }
            
            // Row 3: BIG TARGET VALUE & UNIT
            HStack(alignment: .lastTextBaseline, spacing: 3) {
                Text(formattedTargetValue(stage))
                    .font(.system(size: 20, weight: .black, design: .monospaced).monospacedDigit())
                    .foregroundStyle(swatchColor)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                
                if !unit.isEmpty {
                    Text(unit)
                        .font(.system(size: 9, weight: .bold, design: .monospaced))
                        .foregroundStyle(.secondary)
                }
                
                if stage.dynamics.interpolation == .curve {
                    Text("(CURVE)")
                        .font(.system(size: 8, weight: .bold, design: .monospaced))
                        .foregroundStyle(.tertiary)
                }
            }
            
            Divider().background(Theme.Border.hair)
            
            // Row 4: EXIT CONDITIONS (Wraps cleanly instead of truncating)
            if let triggers = stage.exitTriggers, !triggers.isEmpty {
                HStack(alignment: .top, spacing: 4) {
                    Text("Exit:")
                        .font(.system(size: 9, weight: .bold, design: .monospaced))
                        .foregroundStyle(.tertiary)
                    
                    Text(triggers.map { formattedExitTrigger($0) }.joined(separator: " • "))
                        .font(.system(size: 9, weight: .medium, design: .monospaced).monospacedDigit())
                        .foregroundStyle(.white.opacity(0.85))
                        .fixedSize(horizontal: false, vertical: true)
                }
            } else {
                Text("No exit trigger")
                    .font(.system(size: 9, weight: .medium, design: .monospaced))
                    .foregroundStyle(.tertiary)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Theme.Surface.card)
        .clipShape(RoundedRectangle(cornerRadius: Theme.Layout.cardRadius))
        .overlay(
            RoundedRectangle(cornerRadius: Theme.Layout.cardRadius)
                .stroke(Theme.Border.subtle, lineWidth: 1)
        )
    }
    
    // MARK: - Ultra-Compact Variables Strip
    
    private var variablesStrip: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("VARIABLES")
                .font(.system(size: 8, weight: .black, design: .monospaced))
                .foregroundStyle(.tertiary)
            
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(profile.variables, id: \.key) { variable in
                        variableChip(variable)
                    }
                }
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.Surface.card)
        .clipShape(RoundedRectangle(cornerRadius: Theme.Layout.cardRadius))
        .overlay(
            RoundedRectangle(cornerRadius: Theme.Layout.cardRadius)
                .stroke(Theme.Border.subtle, lineWidth: 1)
        )
    }
    
    private func variableChip(_ variable: Variable) -> some View {
        let baseVar = baseProfile.variables.first(where: { $0.key == variable.key })
        let isDiff = baseVar != nil && abs(variable.value - (baseVar?.value ?? variable.value)) > 0.001
        let rawUnit = unitLabels[variable.type.rawValue]
        
        return HStack(spacing: 4) {
            if isDiff {
                Circle()
                    .fill(Color.white)
                    .frame(width: 4, height: 4)
            }
            
            Text("$\(variable.key):")
                .font(.system(size: 9, weight: .bold, design: .monospaced))
                .foregroundStyle(.secondary)
            
            Text(DisplayFormatter.inlineCompact(variable.value, unit: rawUnit))
                .font(.system(size: 10, weight: .bold, design: .monospaced).monospacedDigit())
                .foregroundStyle(.white)
            
            if isDiff, let base = baseVar {
                strikethroughDiff(DisplayFormatter.inlineCompact(base.value, unit: rawUnit))
                    .font(.system(size: 9, design: .monospaced).monospacedDigit())
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(isDiff ? Theme.Surface.track : Theme.Surface.wellSubtle)
        .clipShape(RoundedRectangle(cornerRadius: Theme.Layout.controlRadius))
    }
    
    // MARK: - Description Card
    
    private func descriptionCard(_ text: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("DESCRIPTION")
                .font(.system(size: 8, weight: .black, design: .monospaced))
                .foregroundStyle(.tertiary)
            
            Text(text)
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
    
    // MARK: - Helpers & Formatters
    
    private func formattedTargetValue(_ stage: Stage) -> String {
        let points = stage.dynamics.points
        guard !points.isEmpty else { return "—" }
        
        let startNum = points.first?.y.numericValue
        let endNum = points.last?.y.numericValue
        
        if let s = startNum, let e = endNum {
            if abs(s - e) < 0.05 {
                return DisplayFormatter.compactDecimal(s)
            } else {
                return "\(DisplayFormatter.compactDecimal(s)) ➔ \(DisplayFormatter.compactDecimal(e))"
            }
        }
        
        let startText = startNum.map { DisplayFormatter.compactDecimal($0) }
            ?? (points.first?.y.variableKey.map { "$\($0)" })
        let endText = endNum.map { DisplayFormatter.compactDecimal($0) }
            ?? (points.last?.y.variableKey.map { "$\($0)" })
        
        if let s = startText, let e = endText {
            return s == e ? s : "\(s) ➔ \(e)"
        }
        return startText ?? "—"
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
