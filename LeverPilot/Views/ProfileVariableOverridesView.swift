//
//  ProfileVariableOverridesView.swift
//  LeverPilot
//

import SwiftUI
import MeticulousProfile

public struct ProfileVariableOverridesView: View {
    
    public enum ApplyMode: Sendable {
        case sessionOnly
        case persist
    }
    
    /// The immutable baseline author specification.
    let baseProfile: Profile
    let defaultDose: Double
    let hasPersistedOverride: Bool
    
    let onRevert: () -> Void
    let onApply: (Profile, Double, ApplyMode) -> Void
    let onCancel: () -> Void
    
    // Working Parameters
    @State private var finalWeight: Double
    @State private var temperature: Double
    @State private var doseWeight: Double
    
    // Working Profile Variables mapped by variable key
    @State private var variableValues: [String: Double]
    
    // Check if the current draft values match the immutable base profile specification
    private var isAtDefaults: Bool {
        abs(finalWeight - baseProfile.finalWeight) < 0.05 &&
        abs(temperature - baseProfile.temperature) < 0.05 &&
        abs(doseWeight - defaultDose) < 0.05 &&
        baseProfile.variables.allSatisfy { v in
            abs((variableValues[v.key] ?? v.value) - v.value) < 0.05
        }
    }
    
    public init(
        baseProfile: Profile,
        defaultDose: Double = 18.0,
        workingProfile: Profile? = nil,
        workingDose: Double? = nil,
        hasPersistedOverride: Bool = false,
        onRevert: @escaping () -> Void,
        onApply: @escaping (Profile, Double, ApplyMode) -> Void,
        onCancel: @escaping () -> Void
    ) {
        self.baseProfile = baseProfile
        self.defaultDose = defaultDose
        self.hasPersistedOverride = hasPersistedOverride
        self.onRevert = onRevert
        self.onApply = onApply
        self.onCancel = onCancel
        
        let initialProfile = workingProfile ?? baseProfile
        let initialDose = workingDose ?? defaultDose
        
        _finalWeight = State(initialValue: initialProfile.finalWeight)
        _temperature = State(initialValue: initialProfile.temperature)
        _doseWeight = State(initialValue: initialDose)
        
        var initialDict: [String: Double] = [:]
        for v in initialProfile.variables {
            initialDict[v.key] = v.value
        }
        _variableValues = State(initialValue: initialDict)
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
            let footerVPad = viewport.isCompactHeight
                ? Theme.Sheet.footerVerticalPaddingCompact
                : Theme.Sheet.footerVerticalPaddingRegular
            let bodyPad = isCompact
                ? Theme.Sheet.bodyPaddingCompact
                : Theme.Sheet.bodyPaddingRegular
            let sectionSpacing = viewport.isCompactHeight
                ? Theme.Sheet.sectionSpacingCompact
                : Theme.Sheet.sectionSpacingRegular
            
            VStack(spacing: 0) {
                // Pinned Header
                headerBar(isCompact: isCompact)
                    .padding(.horizontal, hPad)
                    .padding(.vertical, headerVPad)
                    .background(Color.appOverlay)
                
                Divider().background(Theme.Border.subtle)
                
                // Scrollable Content
                ScrollView {
                    VStack(spacing: sectionSpacing) {
                        // Informational Banner
                        HStack(spacing: 8) {
                            Image(systemName: "info.circle.fill")
                                .font(.system(size: 12))
                                .foregroundStyle(.secondary)
                            Text("Profile overrides apply locally. Profile JSON file on disk remains untouched.")
                                .font(.system(size: viewport.isCompactHeight ? 10 : 11))
                                .foregroundStyle(.secondary)
                                .lineLimit(2)
                                .minimumScaleFactor(0.9)
                            Spacer(minLength: 0)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, viewport.isCompactHeight ? 6 : 8)
                        .background(Theme.Surface.wellSubtle)
                        .clipShape(RoundedRectangle(cornerRadius: Theme.Layout.cardRadius))
                        
                        // Section 1: Parameters (Dose -> Final Weight -> Temperature)
                        parametersSection(isCompactHeight: viewport.isCompactHeight)
                        
                        // Section 2: Variables (If present)
                        if !baseProfile.variables.isEmpty {
                            variablesSection(isCompactHeight: viewport.isCompactHeight)
                        }
                    }
                    .padding(bodyPad)
                }
                
                Divider().background(Theme.Border.subtle)
                
                // Pinned Footer Action Bar
                footerBar(isCompact: isCompact)
                    .padding(.horizontal, hPad)
                    .padding(.vertical, footerVPad)
                    .background(Color.appFooter)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.appCanvas)
        }
        .macSheetMinFrame(
            minWidth: Theme.Sheet.macStandardMinSize.width,
            minHeight: Theme.Sheet.macStandardMinSize.height,
            idealWidth: Theme.Sheet.macStandardIdealSize.width,
            idealHeight: Theme.Sheet.macStandardIdealSize.height
        )
        .background(Color.appCanvas)
    }
    
    // MARK: - Header
    
    private func headerBar(isCompact: Bool) -> some View {
        HStack(spacing: 10) {
            Text("Profile Overrides")
                .font((isCompact ? Font.headline : Font.title3).weight(.black))
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
            
            Spacer(minLength: 8)
            
            Button(action: revertDraftToDefaults) {
                HStack(spacing: 6) {
                    Image(systemName: "arrow.counterclockwise")
                    Text("Revert to Profile Defaults")
                        .lineLimit(1)
                }
                .font(.system(size: 11, weight: .bold))
                .padding(.horizontal, isCompact ? 8 : 12)
                .padding(.vertical, isCompact ? 4 : 6)
            }
            .buttonStyle(.bordered)
            .tint(.secondary)
            .opacity(isAtDefaults ? 0.55 : 1.0)
            .disabled(isAtDefaults)
            .fixedSize()
        }
    }
    
    private func revertDraftToDefaults() {
        withAnimation(.easeInOut(duration: 0.2)) {
            finalWeight = baseProfile.finalWeight
            temperature = baseProfile.temperature
            doseWeight = defaultDose
            
            var resetVars: [String: Double] = [:]
            for v in baseProfile.variables {
                resetVars[v.key] = v.value
            }
            variableValues = resetVars
        }
    }
    
    // MARK: - Parameters Section
    
    private func parametersSection(isCompactHeight: Bool) -> some View {
        VStack(alignment: .leading, spacing: isCompactHeight ? 8 : 12) {
            Text("PARAMETERS")
                .font(.system(size: 10, weight: .heavy, design: .monospaced))
                .foregroundStyle(.secondary)
            
            VStack(spacing: isCompactHeight ? 8 : 12) {
                // 1. Dose
                ParametersRowStepper(
                    icon: "cup.and.saucer.fill",
                    label: "Dose",
                    unit: DisplayFormatter.normalizedUnit("g"),
                    value: $doseWeight,
                    step: 0.5,
                    range: 7.0...30.0,
                    subtitle: "Weight of ground coffee in portafilter",
                    isCompact: isCompactHeight
                )
                
                // 2. Final Weight
                ParametersRowStepper(
                    icon: "scalemass.fill",
                    label: "Final Weight",
                    unit: DisplayFormatter.normalizedUnit("g"),
                    value: $finalWeight,
                    step: 0.5,
                    range: 10.0...120.0,
                    subtitle: "Ratio \(DisplayFormatter.brewRatio(dose: doseWeight, output: finalWeight)) (based on \(DisplayFormatter.grams(doseWeight, places: 1)) dose)",
                    isCompact: isCompactHeight
                )
                
                // 3. Temperature
                ParametersRowStepper(
                    icon: "thermometer.medium",
                    label: "Temperature",
                    unit: DisplayFormatter.normalizedUnit("°C"),
                    value: $temperature,
                    step: 1.0,
                    range: 75.0...100.0,
                    subtitle: "Water temperature",
                    isCompact: isCompactHeight
                )
            }
        }
    }
    
    // MARK: - Variables Section
    
    private func variablesSection(isCompactHeight: Bool) -> some View {
        let count = baseProfile.variables.count
        
        return VStack(alignment: .leading, spacing: isCompactHeight ? 8 : 12) {
            HStack {
                Text("VARIABLES")
                    .font(.system(size: 10, weight: .heavy, design: .monospaced))
                    .foregroundStyle(.secondary)
                Spacer()
                Text("\(count) \(count == 1 ? "VARIABLE" : "VARIABLES")")
                    .font(.system(size: 9, weight: .bold, design: .monospaced).monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            
            VStack(spacing: isCompactHeight ? 8 : 12) {
                ForEach(baseProfile.variables, id: \.key) { variable in
                    if let binding = binding(for: variable.key) {
                        VariableRowControl(
                            variable: variable,
                            value: binding,
                            isCompact: isCompactHeight
                        )
                    }
                }
            }
        }
    }
    
    // MARK: - Footer Actions
    
    private func footerBar(isCompact: Bool) -> some View {
        HStack(spacing: isCompact ? 8 : 12) {
            Button("Cancel") {
                onCancel()
            }
            .buttonStyle(.bordered)
            .controlSize(isCompact ? .small : .regular)
            .tint(.secondary)
            .fixedSize()
            
            Spacer(minLength: 4)
            
            // Intentional Save & Apply Action (Secondary / Deliberate)
            Button(action: { apply(mode: .persist) }) {
                HStack(spacing: 5) {
                    Image(systemName: "square.and.arrow.down")
                        .font(.system(size: 11, weight: .bold))
                    Text("Save & Apply")
                        .font(.system(size: 12, weight: .semibold))
                        .lineLimit(1)
                }
                .padding(.horizontal, isCompact ? 10 : 14)
                .padding(.vertical, isCompact ? 6 : 8)
            }
            .buttonStyle(.bordered)
            .tint(.white.opacity(0.85))
            .fixedSize()
            
            // Conservative Primary Default Action: Apply to Current Session
            Button(action: { apply(mode: .sessionOnly) }) {
                HStack(spacing: 6) {
                    Image(systemName: "checkmark")
                        .font(.system(size: 11, weight: .black))
                    Text("Apply (Session)")
                        .font(.system(size: 12, weight: .bold))
                        .lineLimit(1)
                }
                .frame(minWidth: isCompact ? 124 : 140)
                .padding(.horizontal, isCompact ? 8 : 10)
                .padding(.vertical, isCompact ? 7 : 8)
                .foregroundStyle(.black)
                .background(Color.white)
                .clipShape(Capsule())
            }
            .buttonStyle(.plain)
            .fixedSize()
        }
    }
    
    // MARK: - Actions
    
    private func binding(for key: String) -> Binding<Double>? {
        guard variableValues[key] != nil else { return nil }
        return Binding<Double>(
            get: { variableValues[key] ?? 0.0 },
            set: { variableValues[key] = $0 }
        )
    }
    
    private func apply(mode: ApplyMode) {
        // If the barista reverted to defaults and is saving, trigger clean removal of overrides
        if isAtDefaults && mode == .persist {
            onRevert()
            return
        }
        
        var modified = baseProfile
        modified.finalWeight = finalWeight
        modified.temperature = temperature
        
        var updatedVariables: [Variable] = []
        for v in baseProfile.variables {
            var copiedVar = v
            if let overriddenVal = variableValues[v.key] {
                copiedVar.value = overriddenVal
            }
            updatedVariables.append(copiedVar)
        }
        modified.variables = updatedVariables
        
        onApply(modified, doseWeight, mode)
    }
}

// MARK: - Target Stepper + Slider Row

private struct ParametersRowStepper: View {
    let icon: String
    let label: String
    let unit: String
    @Binding var value: Double
    let step: Double
    let range: ClosedRange<Double>
    let subtitle: String
    let isCompact: Bool
    
    private var formattedValue: String {
        DisplayFormatter.decimal(value, places: step < 1.0 ? 1 : 0)
    }
    
    var body: some View {
        let buttonSize = isCompact ? Theme.Sheet.stepperButtonCompact : Theme.Sheet.stepperButtonRegular
        
        VStack(spacing: isCompact ? 5 : 8) {
            HStack(spacing: 8) {
                HStack(spacing: 10) {
                    Image(systemName: icon)
                        .font(.system(size: 13))
                        .foregroundStyle(.secondary)
                        .frame(width: 22)
                    
                    VStack(alignment: .leading, spacing: 1) {
                        Text(label)
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                        Text(subtitle)
                            .font(.system(size: 10))
                            .foregroundStyle(.tertiary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.85)
                    }
                }
                
                Spacer(minLength: 6)
                
                // Stepper Controls
                HStack(spacing: 6) {
                    Button(action: decrement) {
                        Image(systemName: "minus")
                            .font(.system(size: 12, weight: .bold))
                            .frame(width: buttonSize, height: buttonSize)
                            .background(Theme.Surface.control)
                            .clipShape(RoundedRectangle(cornerRadius: Theme.Layout.controlRadius))
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    
                    HStack(spacing: 2) {
                        Text(formattedValue)
                            .font(.system(size: 15, weight: .bold, design: .rounded).monospacedDigit())
                            .foregroundStyle(.white)
                        Text(unit)
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(.secondary)
                    }
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
                    .frame(minWidth: 58, alignment: .center)
                    
                    Button(action: increment) {
                        Image(systemName: "plus")
                            .font(.system(size: 12, weight: .bold))
                            .frame(width: buttonSize, height: buttonSize)
                            .background(Theme.Surface.control)
                            .clipShape(RoundedRectangle(cornerRadius: Theme.Layout.controlRadius))
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                .fixedSize()
            }
            
            // Continuous Scrubbing Slider
            Slider(value: $value, in: range, step: step)
                .tint(.white.opacity(0.8))
                .controlSize(.small)
        }
        .padding(isCompact ? 9 : 12)
        .background(Theme.Surface.wellSubtle)
        .clipShape(RoundedRectangle(cornerRadius: Theme.Layout.wellRadius))
    }
    
    private func decrement() {
        let next = max(range.lowerBound, value - step)
        applyRounded(next)
    }
    
    private func increment() {
        let next = min(range.upperBound, value + step)
        applyRounded(next)
    }
    
    private func applyRounded(_ raw: Double) {
        if step < 1.0 {
            value = (raw * 10.0).rounded() / 10.0
        } else {
            value = raw.rounded()
        }
    }
}

// MARK: - Variable Stepper + Slider Row

private struct VariableRowControl: View {
    let variable: Variable
    @Binding var value: Double
    let isCompact: Bool
    
    private var config: (step: Double, range: ClosedRange<Double>, unit: String) {
        switch variable.type {
        case .pressure:       return (0.1, 0.0...12.0, "bar")
        case .flow:           return (0.1, 0.0...10.0, "ml/s")
        case .time:           return (0.5, 0.0...120.0, "s")
        case .weight:         return (0.5, 0.0...150.0, "g")
        case .power:          return (1.0, 0.0...100.0, "%")
        case .pistonPosition: return (1.0, 0.0...100.0, "%")
        }
    }
    
    private var formattedValue: String {
        DisplayFormatter.decimal(value, places: config.step < 1.0 ? 1 : 0)
    }
    
    var body: some View {
        let buttonSize = isCompact ? Theme.Sheet.stepperButtonCompact : Theme.Sheet.stepperButtonRegular
        
        VStack(spacing: isCompact ? 5 : 8) {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(variable.name)
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    Text("Key: $\(variable.key) • \(variable.type.rawValue.uppercased())")
                        .font(.system(size: 9, design: .monospaced))
                        .foregroundStyle(.tertiary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                }
                
                Spacer(minLength: 6)
                
                // Stepper Controls
                HStack(spacing: 6) {
                    Button(action: decrement) {
                        Image(systemName: "minus")
                            .font(.system(size: 12, weight: .bold))
                            .frame(width: buttonSize, height: buttonSize)
                            .background(Theme.Surface.control)
                            .clipShape(RoundedRectangle(cornerRadius: Theme.Layout.controlRadius))
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    
                    HStack(spacing: 2) {
                        Text(formattedValue)
                            .font(.system(size: 15, weight: .bold, design: .rounded).monospacedDigit())
                            .foregroundStyle(.white)
                        Text(config.unit)
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(.secondary)
                    }
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
                    .frame(minWidth: 58, alignment: .center)
                    
                    Button(action: increment) {
                        Image(systemName: "plus")
                            .font(.system(size: 12, weight: .bold))
                            .frame(width: buttonSize, height: buttonSize)
                            .background(Theme.Surface.control)
                            .clipShape(RoundedRectangle(cornerRadius: Theme.Layout.controlRadius))
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                .fixedSize()
            }
            
            // Continuous Scrubbing Slider
            Slider(value: $value, in: config.range, step: config.step)
                .tint(.white.opacity(0.8))
                .controlSize(.small)
        }
        .padding(isCompact ? 9 : 12)
        .background(Theme.Surface.wellSubtle)
        .clipShape(RoundedRectangle(cornerRadius: Theme.Layout.wellRadius))
    }
    
    private func decrement() {
        let next = max(config.range.lowerBound, value - config.step)
        applyRounded(next)
    }
    
    private func increment() {
        let next = min(config.range.upperBound, value + config.step)
        applyRounded(next)
    }
    
    private func applyRounded(_ raw: Double) {
        if config.step < 1.0 {
            value = (raw * 10.0).rounded() / 10.0
        } else {
            value = raw.rounded()
        }
    }
}
