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
    
    private var resolvedProfile: Profile {
        (try? processProfileVariables(originalProfile: profile)) ?? profile
    }
    
    public var body: some View {
        let resolved = resolvedProfile
        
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
                        stagesDeck(resolvedProfile: resolved)
                        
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
    
    private func stagesDeck(resolvedProfile: Profile) -> some View {
        let columns = [
            GridItem(.adaptive(minimum: 220, maximum: 320), spacing: 10)
        ]
        
        return LazyVGrid(columns: columns, spacing: 10) {
            ForEach(Array(profile.stages.enumerated()), id: \.offset) { index, stage in
                let resolvedStage = resolvedProfile.stages.indices.contains(index)
                    ? resolvedProfile.stages[index]
                    : nil
                stagePodCard(index: index + 1, stage: stage, resolvedStage: resolvedStage)
            }
        }
    }
    
    private func stagePodCard(index: Int, stage: Stage, resolvedStage: Stage?) -> some View {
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
                    Text(formattedLimits(limits, resolvedLimits: resolvedStage?.limits))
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
                Text(formattedTargetValue(stage: stage, resolvedStage: resolvedStage))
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
                    
                    Text(formattedExitTriggers(triggers, resolvedTriggers: resolvedStage?.exitTriggers))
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
            
            Text("\(variable.name):")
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
    
    // MARK: - Variable Resolution & Attributed Formatters
    
    private func lookupVariableValue(for key: String) -> Double? {
        profile.variables.first(where: { $0.key == key })?.value
    }
    
    private func isVariableOverridden(_ key: String) -> Bool {
        guard let current = profile.variables.first(where: { $0.key == key }),
              let base = baseProfile.variables.first(where: { $0.key == key }) else {
            return false
        }
        return abs(current.value - base.value) > 0.001
    }
    
    private func styledToken(
        _ text: String,
        variableKey: String?,
        defaultColor: Color? = nil,
        superscriptAsterisk: Bool = false
    ) -> AttributedString {
        guard let key = variableKey else {
            return AttributedString(text)
        }
        
        let isOverridden = isVariableOverridden(key)
        var number = AttributedString(text)
        var star = AttributedString("*")
        
        if isOverridden {
            number.swiftUI.foregroundColor = .white
            star.swiftUI.foregroundColor = .white
        } else if let defaultColor {
            number.swiftUI.foregroundColor = defaultColor
            star.swiftUI.foregroundColor = defaultColor
        }
        
        if superscriptAsterisk {
            star.swiftUI.font = .system(size: 11, weight: .bold, design: .monospaced)
            star.swiftUI.baselineOffset = 7
        }
        
        return number + star
    }
    
    private func formattedTargetValue(
        stage: Stage,
        resolvedStage: Stage?
    ) -> AttributedString {
        let points = stage.dynamics.points
        guard let first = points.first, let last = points.last else {
            return AttributedString("—")
        }
        
        let resFirst = resolvedStage?.dynamics.points.first
        let resLast = resolvedStage?.dynamics.points.last
        
        let sKey = first.y.variableKey
        let eKey = last.y.variableKey
        let sNum = resFirst?.y.numericValue ?? first.y.numericValue ?? sKey.flatMap(lookupVariableValue)
        let eNum = resLast?.y.numericValue ?? last.y.numericValue ?? eKey.flatMap(lookupVariableValue)
        
        let sText = sNum.map { DisplayFormatter.compactDecimal($0) } ?? sKey.map { "$\($0)" } ?? "—"
        let eText = eNum.map { DisplayFormatter.compactDecimal($0) } ?? eKey.map { "$\($0)" } ?? "—"
        
        let sToken = styledToken(sText, variableKey: sKey, superscriptAsterisk: true)
        
        if let s = sNum, let e = eNum, abs(s - e) < 0.05, sKey == eKey {
            return sToken
        }
        if sNum == nil && eNum == nil && sText == eText {
            return sToken
        }
        
        var combined = sToken
        combined += AttributedString(" ➔ ")
        combined += styledToken(eText, variableKey: eKey, superscriptAsterisk: true)
        return combined
    }
    
    private func formattedExitTriggers(
        _ triggers: [ExitTrigger],
        resolvedTriggers: [ExitTrigger]?
    ) -> AttributedString {
        var result = AttributedString()
        for (idx, trigger) in triggers.enumerated() {
            if idx > 0 {
                result += AttributedString(" • ")
            }
            let resolved = (resolvedTriggers?.indices.contains(idx) == true) ? resolvedTriggers?[idx] : nil
            let rawUnit = unitLabels[trigger.type.rawValue]
            let key = trigger.value.variableKey
            let num = resolved?.value.numericValue ?? trigger.value.numericValue ?? key.flatMap(lookupVariableValue)
            
            let valueText: String
            if let num {
                valueText = DisplayFormatter.inlineCompact(num, unit: rawUnit)
            } else if let key {
                valueText = DisplayFormatter.inlineVariable(key, unit: rawUnit)
            } else {
                valueText = "—"
            }
            
            let symbol = DisplayFormatter.comparisonSymbol(trigger.resolvedComparison.rawValue)
            result += AttributedString("\(trigger.type.displayName) \(symbol) ")
            result += styledToken(valueText, variableKey: key, defaultColor: .white)
        }
        return result
    }
    
    private func formattedLimits(
        _ limits: [Limit],
        resolvedLimits: [Limit]?
    ) -> AttributedString {
        var result = AttributedString()
        for (idx, limit) in limits.enumerated() {
            if idx > 0 {
                result += AttributedString(", ")
            }
            let resolved = (resolvedLimits?.indices.contains(idx) == true) ? resolvedLimits?[idx] : nil
            let rawUnit = unitLabels[limit.type.rawValue]
            let key = limit.value.variableKey
            let num = resolved?.value.numericValue ?? limit.value.numericValue ?? key.flatMap(lookupVariableValue)
            
            let valueText: String
            if let num {
                valueText = DisplayFormatter.inlineCompact(num, unit: rawUnit)
            } else if let key {
                valueText = DisplayFormatter.inlineVariable(key, unit: rawUnit)
            } else {
                valueText = "—"
            }
            
            result += AttributedString("Limit ≤ ")
            result += styledToken(valueText, variableKey: key)
        }
        return result
    }
}
