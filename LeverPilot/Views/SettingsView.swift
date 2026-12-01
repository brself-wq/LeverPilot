//
//  SettingsView.swift
//  LeverPilot
//

import SwiftUI

public struct AppMetadata: Sendable {
    public static var version: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0.0.0"
    }
    public static var build: String {
        Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "0"
    }
    public static var formattedString: String {
        "LeverPilot v\(version) (\(build)) • Technical Preview"
    }
}

public struct SettingsView: View {
    @Bindable var settings: SettingsStore
    @ObservedObject private var transponder = MeticulousTransponder.shared
    private let navigationMenu: AnyView?
    
    @State private var showResetConfirmation: Bool = false
    
    public init(settings: SettingsStore) {
        self.settings = settings
        self.navigationMenu = nil
    }
    
    public init<MenuContent: View>(
        settings: SettingsStore,
        @ViewBuilder navigationMenu: () -> MenuContent
    ) {
        self.settings = settings
        self.navigationMenu = AnyView(navigationMenu())
    }
    
    public var body: some View {
        ZStack {
            Color.appCanvas
                .ignoresSafeArea()
            
            GeometryReader { proxy in
                let viewport = ViewportRegime(size: proxy.size)
                let isWide = proxy.size.width >= Theme.Settings.twoColumnMinWidth
                let isCompactSpacing = proxy.size.width < Theme.Settings.compactPaddingWidthThreshold || viewport.isCompactHeight
                let headerHPad = isCompactSpacing
                    ? Theme.Settings.headerHorizontalPaddingCompact
                    : Theme.Settings.headerHorizontalPaddingRegular
                let outerPad = isCompactSpacing
                    ? Theme.Settings.outerPaddingCompact
                    : Theme.Settings.outerPaddingRegular
                
                VStack(spacing: 0) {
                    // Header Bar
                    headerBar
                        .avoidingWindowControls()
                        .padding(.horizontal, headerHPad)
                        .padding(.top, viewport.isCompactHeight ? 8 : 14)
                        .padding(.bottom, viewport.isCompactHeight ? 8 : 12)
                    
                    Divider().background(Theme.Border.subtle)
                    
                    ScrollView {
                        VStack(spacing: isCompactSpacing ? 16 : 24) {
                            Group {
                                if isWide {
                                    twoColumnLayout(isCompactSpacing: isCompactSpacing)
                                } else {
                                    singleColumnLayout(isCompactSpacing: isCompactSpacing)
                                }
                            }
                            
                            versionFooter
                        }
                        .padding(outerPad)
                        .padding(.bottom, viewport.isCompactHeight ? 12 : 24)
                    }
                }
            }
        }
        .confirmationDialog(
            "Reset all settings to factory defaults?",
            isPresented: $showResetConfirmation,
            titleVisibility: .visible
        ) {
            Button("Reset to Defaults", role: .destructive) {
                settings.resetToDefaults()
            }
            Button("Cancel", role: .cancel) {}
        }
    }
    
    // MARK: - Responsive Layout Structures
    
    /// Wide Canvas: 2-column dashboard (Full/Min iPad, iPhone Landscape, Mac)
    private func twoColumnLayout(isCompactSpacing: Bool) -> some View {
        HStack(alignment: .top, spacing: isCompactSpacing ? 12 : 16) {
            // LEFT COLUMN: Extraction Mechanics
            VStack(spacing: isCompactSpacing ? 12 : 16) {
                doseSection(isCompactSpacing: isCompactSpacing)
                startStopSection(isCompactSpacing: isCompactSpacing)
            }
            
            // RIGHT COLUMN: Connectivity & Hardware
            VStack(spacing: isCompactSpacing ? 12 : 16) {
                cloudSyncSection(isCompactSpacing: isCompactSpacing)
                displaySection(isCompactSpacing: isCompactSpacing)
                networkSection(isCompactSpacing: isCompactSpacing)
            }
        }
    }
    
    /// Narrow Canvas: 1-column fallback (< 700pt)
    private func singleColumnLayout(isCompactSpacing: Bool) -> some View {
        VStack(spacing: isCompactSpacing ? 12 : 16) {
            doseSection(isCompactSpacing: isCompactSpacing)
            cloudSyncSection(isCompactSpacing: isCompactSpacing)
            displaySection(isCompactSpacing: isCompactSpacing)
            networkSection(isCompactSpacing: isCompactSpacing)
            startStopSection(isCompactSpacing: isCompactSpacing)
        }
    }
    
    // MARK: - Header
    
    private var headerBar: some View {
        HStack(spacing: 14) {
            if let navigationMenu {
                navigationMenu
            }
            
            Text("Settings")
                .font(.title3.weight(.black))
                .foregroundStyle(.white)
            
            Spacer(minLength: 8)
            
            Button {
                showResetConfirmation = true
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "arrow.counterclockwise")
                    Text("Reset Defaults")
                }
                .font(.system(size: 11, weight: .bold))
            }
            .buttonStyle(.bordered)
            .tint(.secondary)
            .fixedSize()
        }
    }
    
    // MARK: - Section: Dose (#1)
    
    private func doseSection(isCompactSpacing: Bool) -> some View {
        let cardPad = isCompactSpacing ? Theme.Settings.cardPaddingCompact : Theme.Settings.cardPaddingRegular
        
        return VStack(alignment: .leading, spacing: isCompactSpacing ? 10 : 12) {
            sectionHeader(title: "DOSE", subtitle: "Default dry coffee weight across profiles")
            
            stepperRow(
                icon: "cup.and.saucer.fill",
                title: "Default Dose",
                subtitle: "Ground coffee weight in portafilter",
                valueString: DisplayFormatter.decimal(settings.defaultDose, places: 1),
                unit: DisplayFormatter.normalizedUnit("g"),
                isCompactSpacing: isCompactSpacing,
                onDecrement: { settings.defaultDose = max(7.0, ((settings.defaultDose - 0.5) * 10).rounded() / 10) },
                onIncrement: { settings.defaultDose = min(30.0, ((settings.defaultDose + 0.5) * 10).rounded() / 10) }
            )
        }
        .padding(cardPad)
        .background(Color.appCard)
        .clipShape(RoundedRectangle(cornerRadius: Theme.Layout.podRadius))
        .overlay(
            RoundedRectangle(cornerRadius: Theme.Layout.podRadius)
                .strokeBorder(Theme.Border.glassGradient, lineWidth: 1)
        )
    }
    
    // MARK: - Section: Cloud Sync (#2)
    
    private func cloudSyncSection(isCompactSpacing: Bool) -> some View {
        let cardPad = isCompactSpacing ? Theme.Settings.cardPaddingCompact : Theme.Settings.cardPaddingRegular
        
        return VStack(alignment: .leading, spacing: isCompactSpacing ? 10 : 12) {
            HStack {
                sectionHeader(
                    title: "CLOUD SYNC",
                    subtitle: "iCloud archive storage across devices"
                )
                Spacer(minLength: 6)
                
                statusCapsule(
                    text: cloudStatusText,
                    color: cloudStatusColor
                )
            }
            
            VStack(spacing: 8) {
                toggleRow(
                    icon: "icloud.fill",
                    title: "iCloud Shot Sync",
                    subtitle: "Mirror shot logs automatically between iPad and Mac",
                    isOn: $settings.isICloudSyncEnabled
                )
            }
        }
        .padding(cardPad)
        .background(Color.appCard)
        .clipShape(RoundedRectangle(cornerRadius: Theme.Layout.podRadius))
        .overlay(
            RoundedRectangle(cornerRadius: Theme.Layout.podRadius)
                .strokeBorder(Theme.Border.glassGradient, lineWidth: 1)
        )
    }
    
    private var cloudStatusText: String {
        guard settings.isICloudSyncEnabled else { return "LOCAL ONLY" }
        return FileManager.default.ubiquityIdentityToken != nil ? "iCLOUD READY" : "ACCOUNT OFFLINE"
    }
    
    private var cloudStatusColor: Color {
        guard settings.isICloudSyncEnabled else { return .secondary }
        return FileManager.default.ubiquityIdentityToken != nil
            ? Theme.Telemetry.pressure
            : Theme.Telemetry.warning
    }
    
    // MARK: - Section: Display (#3)
    
    private func displaySection(isCompactSpacing: Bool) -> some View {
        let cardPad = isCompactSpacing ? Theme.Settings.cardPaddingCompact : Theme.Settings.cardPaddingRegular
        
        return VStack(alignment: .leading, spacing: isCompactSpacing ? 10 : 12) {
            sectionHeader(title: "DISPLAY", subtitle: "Screen power and display sleep management")
            
            toggleRow(
                icon: "sun.max.fill",
                title: "Keep Screen Awake",
                subtitle: "Prevents screen dimming or locking while armed or extracting",
                isOn: $settings.keepDisplayAwake
            )
        }
        .padding(cardPad)
        .background(Color.appCard)
        .clipShape(RoundedRectangle(cornerRadius: Theme.Layout.podRadius))
        .overlay(
            RoundedRectangle(cornerRadius: Theme.Layout.podRadius)
                .strokeBorder(Theme.Border.glassGradient, lineWidth: 1)
        )
    }
    
    // MARK: - Section: Meticulous Server (#4)
    
    private func networkSection(isCompactSpacing: Bool) -> some View {
        let cardPad = isCompactSpacing ? Theme.Settings.cardPaddingCompact : Theme.Settings.cardPaddingRegular
        
        return VStack(alignment: .leading, spacing: isCompactSpacing ? 10 : 12) {
            HStack {
                sectionHeader(
                    title: "METICULOUS SERVER",
                    subtitle: "Local loopback emulating the Meticulous API"
                )
                Spacer(minLength: 6)
                
                statusCapsule(
                    text: serverStatusText,
                    color: serverStatusColor
                )
            }
            
            VStack(spacing: 8) {
                toggleRow(
                    icon: "power",
                    title: "Enable Server",
                    subtitle: "Listens on 127.0.0.1 for external history and profile queries",
                    isOn: $settings.enableMeticulousServer
                )
                
                stepperRow(
                    icon: "network",
                    title: "Loopback Port",
                    subtitle: "Local TCP port for companion apps",
                    valueString: "\(settings.meticulousPort)",
                    unit: nil,
                    isCompactSpacing: isCompactSpacing,
                    onDecrement: { settings.meticulousPort = max(1024, settings.meticulousPort - 1) },
                    onIncrement: { settings.meticulousPort = min(65535, settings.meticulousPort + 1) }
                )
                .opacity(settings.enableMeticulousServer ? 1.0 : 0.45)
                .disabled(!settings.enableMeticulousServer)
                
                toggleRow(
                    icon: "terminal.fill",
                    title: "Trace Logging",
                    subtitle: "Writes incoming client requests to Documents/MeticulousTrace.log",
                    isOn: $settings.traceLogging
                )
                .opacity(settings.enableMeticulousServer ? 1.0 : 0.45)
                .disabled(!settings.enableMeticulousServer)
            }
        }
        .padding(cardPad)
        .background(Color.appCard)
        .clipShape(RoundedRectangle(cornerRadius: Theme.Layout.podRadius))
        .overlay(
            RoundedRectangle(cornerRadius: Theme.Layout.podRadius)
                .strokeBorder(Theme.Border.glassGradient, lineWidth: 1)
        )
    }
    
    private var serverStatusText: String {
        guard settings.enableMeticulousServer else { return "OFF" }
        switch transponder.state {
        case .disabled:
            return "NOT RUNNING"
        case .standby, .active:
            return "READY (PORT \(settings.meticulousPort))"
        }
    }
    
    private var serverStatusColor: Color {
        guard settings.enableMeticulousServer else { return .secondary }
        switch transponder.state {
        case .disabled:
            return Theme.Telemetry.warning
        case .standby, .active:
            return Theme.Telemetry.pressure
        }
    }
    
    // MARK: - Section: Start & Stop (#5)
    
    private func startStopSection(isCompactSpacing: Bool) -> some View {
        let cardPad = isCompactSpacing ? Theme.Settings.cardPaddingCompact : Theme.Settings.cardPaddingRegular
        
        return VStack(alignment: .leading, spacing: isCompactSpacing ? 10 : 12) {
            sectionHeader(title: "START & STOP", subtitle: "Hands-off timer start and stop triggers")
            
            VStack(spacing: 8) {
                stepperRow(
                    icon: "gauge.with.dots.needle.bottom.50percent",
                    title: "Auto-Start Pressure",
                    subtitle: "Pressure threshold required to start the timer",
                    valueString: DisplayFormatter.decimal(settings.autoStartPressure, places: 1),
                    unit: DisplayFormatter.normalizedUnit("bar"),
                    isCompactSpacing: isCompactSpacing,
                    onDecrement: { settings.autoStartPressure = max(0.2, ((settings.autoStartPressure - 0.1) * 10).rounded() / 10) },
                    onIncrement: { settings.autoStartPressure = min(3.0, ((settings.autoStartPressure + 0.1) * 10).rounded() / 10) }
                )
                
                stepperRow(
                    icon: "water.waves",
                    title: "Auto-Stop Flow",
                    subtitle: "Flow threshold used to trigger stop sequence",
                    valueString: DisplayFormatter.decimal(settings.deadFlowThreshold, places: 2),
                    unit: DisplayFormatter.normalizedUnit("ml/s"),
                    isCompactSpacing: isCompactSpacing,
                    onDecrement: { settings.deadFlowThreshold = max(0.05, ((settings.deadFlowThreshold - 0.05) * 100).rounded() / 100) },
                    onIncrement: { settings.deadFlowThreshold = min(1.0, ((settings.deadFlowThreshold + 0.05) * 100).rounded() / 100) }
                )
                
                stepperRow(
                    icon: "clock.arrow.circlepath",
                    title: "Auto-Stop Sustain",
                    subtitle: "Duration low flow must persist before stopping",
                    valueString: DisplayFormatter.decimal(settings.deadFlowSustainDuration, places: 1),
                    unit: DisplayFormatter.normalizedUnit("s"),
                    isCompactSpacing: isCompactSpacing,
                    onDecrement: { settings.deadFlowSustainDuration = max(1.0, settings.deadFlowSustainDuration - 0.5) },
                    onIncrement: { settings.deadFlowSustainDuration = min(10.0, settings.deadFlowSustainDuration + 0.5) }
                )
            }
        }
        .padding(cardPad)
        .background(Color.appCard)
        .clipShape(RoundedRectangle(cornerRadius: Theme.Layout.podRadius))
        .overlay(
            RoundedRectangle(cornerRadius: Theme.Layout.podRadius)
                .strokeBorder(Theme.Border.glassGradient, lineWidth: 1)
        )
    }
    
    // MARK: - Footer
    
    private var versionFooter: some View {
        Text(AppMetadata.formattedString)
            .font(.system(size: 10, weight: .medium, design: .monospaced))
            .foregroundStyle(.tertiary)
            .frame(maxWidth: .infinity, alignment: .center)
            .padding(.top, 4)
    }
    
    // MARK: - Reusable Row Builders
    
    private func sectionHeader(title: String, subtitle: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.system(size: 10, weight: .heavy, design: .monospaced))
                .foregroundStyle(.secondary)
            Text(subtitle)
                .font(.system(size: 11))
                .foregroundStyle(.tertiary)
        }
    }
    
    private func statusCapsule(text: String, color: Color) -> some View {
        HStack(spacing: 5) {
            Circle()
                .fill(color)
                .frame(width: 6, height: 6)
            Text(text)
                .font(.system(size: 9, weight: .bold, design: .monospaced))
                .foregroundStyle(color)
                .lineLimit(1)
        }
        .fixedSize()
        .padding(.horizontal, 7)
        .padding(.vertical, 3)
        .background(Theme.Surface.well)
        .clipShape(Capsule())
    }
    
    private func stepperRow(
        icon: String,
        title: String,
        subtitle: String,
        valueString: String,
        unit: String?,
        isCompactSpacing: Bool,
        onDecrement: @escaping () -> Void,
        onIncrement: @escaping () -> Void
    ) -> some View {
        let buttonSize = isCompactSpacing
            ? Theme.Settings.stepperButtonCompact
            : Theme.Settings.stepperButtonRegular
        
        return HStack(spacing: 8) {
            Image(systemName: icon)
                .font(.system(size: 13))
                .foregroundStyle(.secondary)
                .frame(width: 22)
            
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(.white)
                Text(subtitle)
                    .font(.system(size: 10))
                    .foregroundStyle(.tertiary)
            }
            
            Spacer(minLength: 6)
            
            HStack(spacing: 6) {
                Button(action: onDecrement) {
                    Image(systemName: "minus")
                        .font(.system(size: 12, weight: .bold))
                        .frame(width: buttonSize, height: buttonSize)
                        .background(Theme.Surface.control)
                        .clipShape(RoundedRectangle(cornerRadius: Theme.Layout.controlRadius))
                }
                .buttonStyle(.plain)
                
                HStack(spacing: 2) {
                    Text(valueString)
                        .font(.system(size: 15, weight: .bold, design: .rounded).monospacedDigit())
                        .foregroundStyle(.white)
                    if let unit = unit {
                        Text(unit)
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(.secondary)
                    }
                }
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
                .frame(minWidth: isCompactSpacing ? 60 : 58, alignment: .center)
                
                Button(action: onIncrement) {
                    Image(systemName: "plus")
                        .font(.system(size: 12, weight: .bold))
                        .frame(width: buttonSize, height: buttonSize)
                        .background(Theme.Surface.control)
                        .clipShape(RoundedRectangle(cornerRadius: Theme.Layout.controlRadius))
                }
                .buttonStyle(.plain)
            }
            .fixedSize()
        }
        .padding(10)
        .background(Theme.Surface.wellSubtle)
        .clipShape(RoundedRectangle(cornerRadius: Theme.Layout.cardRadius))
    }
    
    private func toggleRow(
        icon: String,
        title: String,
        subtitle: String,
        isOn: Binding<Bool>
    ) -> some View {
        HStack {
            Image(systemName: icon)
                .font(.system(size: 13))
                .foregroundStyle(.secondary)
                .frame(width: 22)
            
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(.white)
                Text(subtitle)
                    .font(.system(size: 10))
                    .foregroundStyle(.tertiary)
            }
            
            Spacer(minLength: 6)
            
            Toggle("", isOn: isOn)
                .labelsHidden()
                .tint(.white) // Luminescent white active switch
                .fixedSize()
        }
        .padding(10)
        .background(Theme.Surface.wellSubtle)
        .clipShape(RoundedRectangle(cornerRadius: Theme.Layout.cardRadius))
    }
}
