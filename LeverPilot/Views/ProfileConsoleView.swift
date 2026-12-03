//
//  ProfileConsoleView.swift
//  LeverPilot
//

import SwiftUI
import MeticulousProfile
import EspressoBLE
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

// MARK: - App-side Conformance
extension Profile: @retroactive Identifiable {}

public struct ProfileConsoleView: View {
    let profiles: [Profile]
    let profileStore: ProfileStore
    let bleManager: EspressoBLEManager
    let shotRecordStore: ShotRecordStore
    let settings: SettingsStore
    let onArm: (Profile, Double, ShotRecord?) -> Void
    private let navigationMenu: AnyView?
    
    @AppStorage("lastSelectedProfileID") private var lastSelectedProfileID: String = ""
    @AppStorage("debug.compactBrewDialMode") private var compactDialModeRaw: String = Theme.Brew.defaultCompactHeightDialMode.rawValue
    
    @State private var activeIndex: Int = 0
    @State private var knobRotation: Double = 0.0
    @State private var dragAccumulator: Double = 0.0
    @State private var searchFilter: String = ""
    
    // In-memory working copy isolated from ProfileStore
    @State private var sessionProfile: Profile? = nil
    @State private var sessionDose: Double
    
    // Debug desk stimulation: primed scenario bypassing physical BLE
    @State private var primedScenario: ShotRecord? = nil
    
    // Active Modals State
    @State private var isShowingOverridesSheet: Bool = false
    @State private var isShowingSummarySheet: Bool = false
    
    // Pre-Flight Diagnostic Alert State
    @State private var isShowingPreFlightAlert: Bool = false
    @State private var preFlightIssues: [PreFlightIssue] = []
    
    public init(
        profiles: [Profile],
        profileStore: ProfileStore,
        bleManager: EspressoBLEManager,
        shotRecordStore: ShotRecordStore,
        settings: SettingsStore,
        onArm: @escaping (Profile, Double, ShotRecord?) -> Void
    ) {
        self.profiles = profiles
        self.profileStore = profileStore
        self.bleManager = bleManager
        self.shotRecordStore = shotRecordStore
        self.settings = settings
        self.onArm = onArm
        self.navigationMenu = nil
        self._sessionDose = State(initialValue: settings.defaultDose)
    }
    
    public init<MenuContent: View>(
        profiles: [Profile],
        profileStore: ProfileStore,
        bleManager: EspressoBLEManager,
        shotRecordStore: ShotRecordStore,
        settings: SettingsStore,
        onArm: @escaping (Profile, Double, ShotRecord?) -> Void,
        @ViewBuilder navigationMenu: () -> MenuContent
    ) {
        self.profiles = profiles
        self.profileStore = profileStore
        self.bleManager = bleManager
        self.shotRecordStore = shotRecordStore
        self.settings = settings
        self.onArm = onArm
        self.navigationMenu = AnyView(navigationMenu())
        self._sessionDose = State(initialValue: settings.defaultDose)
    }
    
    private var compactDialMode: CompactBrewDialMode {
        CompactBrewDialMode(rawValue: compactDialModeRaw) ?? Theme.Brew.defaultCompactHeightDialMode
    }
    
    private var filteredProfiles: [Profile] {
        let query = searchFilter.trimmingCharacters(in: .whitespaces)
        if query.isEmpty { return profiles }
        return profiles.filter {
            $0.name.localizedCaseInsensitiveContains(query) ||
            $0.author.localizedCaseInsensitiveContains(query)
        }
    }
    
    private var catalogProfile: Profile? {
        guard !filteredProfiles.isEmpty else { return nil }
        let safeIndex = min(max(activeIndex, 0), filteredProfiles.count - 1)
        return filteredProfiles[safeIndex]
    }
    
    private var accentColor: Color {
        Color(hex: sessionProfile?.display?.accentColor)
    }
    
    public var body: some View {
        ZStack {
            Color.appCanvas
                .ignoresSafeArea()
            
            if profiles.isEmpty {
                emptyCatalogView
            } else {
                GeometryReader { proxy in
                    let viewport = ViewportRegime(size: proxy.size)
                    let outerHPad = viewport.isCompact
                        ? Theme.Brew.outerHorizontalPaddingCompact
                        : Theme.Brew.outerHorizontalPaddingRegular
                    let showDial = !viewport.isCompactHeight || compactDialMode == .scaled
                    let dialScale: CGFloat = viewport.isCompactHeight
                        ? Theme.Brew.compactHeightDialScale
                        : (viewport.isCompactWidth ? Theme.Brew.compactWidthDialScale : 1.0)
                    
                    VStack(spacing: 0) {
                        // 1. Top Bar: Menu + Hardware/Debug (Left) vs Optional Search/Count (Right)
                        consoleTopBar(viewport: viewport)
                            .avoidingWindowControls()
                            .padding(.horizontal, outerHPad)
                            .padding(.top, viewport.isCompact ? 8 : 14)
                        
                        Spacer(minLength: viewport.isCompact ? 6 : 12)
                        
                        // 2. Centered Hero Dossier (Renders the in-memory session copy)
                        if let profile = sessionProfile {
                            ProfileHeroDossierView(
                                profile: profile,
                                accentColor: accentColor,
                                dose: sessionDose,
                                isOverridden: profileStore.hasOverride(for: profile.id),
                                viewport: viewport,
                                onSummary: {
                                    isShowingSummarySheet = true
                                },
                                onCustomize: {
                                    isShowingOverridesSheet = true
                                },
                                onArm: handleCenterPush,
                                onStepProfile: { delta in
                                    stepProfile(by: delta)
                                }
                            )
                            .padding(.horizontal, outerHPad)
                            .transition(.opacity)
                            .id(profile.id)
                        } else {
                            noSearchResultsView
                                .frame(
                                    maxWidth: Theme.Brew.cardMaxWidth,
                                    minHeight: viewport.isCompact ? 180 : 380
                                )
                                .padding(.horizontal, outerHPad)
                        }
                        
                        if showDial {
                            Spacer(minLength: viewport.isCompact ? 6 : 16)
                            
                            // 3. Hardware Rotary Encoder Deck
                            RotaryEncoderDeck(
                                knobAngle: knobRotation,
                                accentColor: accentColor,
                                isDisabled: sessionProfile == nil,
                                scale: dialScale,
                                onTurnLeft: { stepProfile(by: -1) },
                                onTurnRight: { stepProfile(by: 1) },
                                onPushCenter: handleCenterPush,
                                onDragKnob: handleKnobDrag
                            )
                            .padding(.bottom, viewport.isCompact ? 8 : 22)
                        } else {
                            Spacer(minLength: 8)
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            
            // Native keyboard shortcuts
            Group {
                Button("") { stepProfile(by: -1) }
                    .keyboardShortcut(.leftArrow, modifiers: [])
                Button("") { stepProfile(by: 1) }
                    .keyboardShortcut(.rightArrow, modifiers: [])
                Button("") { handleCenterPush() }
                    .keyboardShortcut(.defaultAction)
            }
            .frame(width: 0, height: 0)
            .opacity(0)
        }
        .ignoresSafeArea(.keyboard, edges: .bottom)
        .sheet(isPresented: $isShowingOverridesSheet) {
            if let catalog = catalogProfile, let session = sessionProfile {
                ProfileVariableOverridesView(
                    baseProfile: catalog,
                    defaultDose: settings.defaultDose,
                    workingProfile: session,
                    workingDose: sessionDose,
                    hasPersistedOverride: profileStore.hasOverride(for: catalog.id),
                    onRevert: {
                        profileStore.clearOverride(for: catalog.id)
                        syncSessionProfile()
                        self.isShowingOverridesSheet = false
                    },
                    onApply: { modified, newDose, mode in
                        self.sessionProfile = modified
                        self.sessionDose = newDose
                        
                        if mode == .persist {
                            var workingVars: [String: Double] = [:]
                            for v in modified.variables {
                                workingVars[v.key] = v.value
                            }
                            if let sparseDelta = ProfileOverride.createSparse(
                                baseProfile: catalog,
                                baseDose: settings.defaultDose,
                                workingDose: newDose,
                                workingTargetWeight: modified.finalWeight,
                                workingTemperature: modified.temperature,
                                workingVariables: workingVars
                            ) {
                                profileStore.saveOverride(sparseDelta, for: catalog.id)
                            } else {
                                profileStore.clearOverride(for: catalog.id)
                            }
                        }
                        
                        self.isShowingOverridesSheet = false
                    },
                    onCancel: {
                        self.isShowingOverridesSheet = false
                    }
                )
            }
        }
        .sheet(isPresented: $isShowingSummarySheet) {
            if let session = sessionProfile {
                ProfileSummarySheet(
                    profile: session,
                    baseProfile: catalogProfile ?? session,
                    dose: sessionDose,
                    defaultDose: settings.defaultDose,
                    hasOverride: profileStore.hasOverride(for: session.id),
                    onDismiss: {
                        isShowingSummarySheet = false
                    }
                )
            }
        }
        // Actionable Pre-Flight Alert with Direct Link to Settings
        .alert("Cannot Start Brew", isPresented: $isShowingPreFlightAlert) {
            if preFlightIssues.contains(where: { $0 == .bluetoothUnauthorized }) {
                Button("Open Settings") {
                    openSystemSettings()
                }
            }
            Button("OK", role: .cancel) {}
        } message: {
            Text(formattedPreFlightMessage)
        }
        .onAppear {
            if sessionProfile == nil {
                restoreLastSelection()
                syncSessionProfile()
            }
        }
        .onChange(of: searchFilter) { _, _ in
            activeIndex = 0
            syncSessionProfile()
        }
    }
    
    // MARK: - Pre-Flight Arming Action
    
    private func handleCenterPush() {
        guard let profile = sessionProfile else { return }
        
        let issues = PreFlightValidator.evaluate(
            profile: profile,
            bleManager: bleManager,
            primedScenario: primedScenario
        )
        
        if issues.isEmpty {
            lastSelectedProfileID = profile.id
            onArm(profile, sessionDose, primedScenario)
        } else {
            self.preFlightIssues = issues
            self.isShowingPreFlightAlert = true
        }
    }
    
    private var formattedPreFlightMessage: String {
        let bullets = preFlightIssues.map { "• \($0.description)" }.joined(separator: "\n")
        return "Brewing cannot begin until the following are resolved:\n\n\(bullets)"
    }
    
    private func openSystemSettings() {
        #if canImport(UIKit)
        if let url = URL(string: UIApplication.openSettingsURLString) {
            UIApplication.shared.open(url)
        }
        #elseif canImport(AppKit)
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Bluetooth") {
            NSWorkspace.shared.open(url)
        }
        #endif
    }
    
    // MARK: - Top Console Bar
    
    private func consoleTopBar(viewport: ViewportRegime) -> some View {
        HStack(spacing: viewport.isCompact ? 8 : 12) {
            if let navigationMenu {
                navigationMenu
            }
            
            QuickHardwareDockView(
                bleManager: bleManager,
                isCompact: viewport.isCompactWidth
            )
            
            #if DEBUG
            debugBenchMenu(isCompact: viewport.isCompact)
            #endif
            
            Spacer(minLength: 4)
            
            if viewport.shouldShowConsoleSearch {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                    
                    TextField("Search profile or author...", text: $searchFilter)
                        .textFieldStyle(.plain)
                        .font(.system(size: 12))
                        .frame(minWidth: 120, idealWidth: 180, maxWidth: 200)
                    
                    if !searchFilter.isEmpty {
                        Button(action: { searchFilter = "" }) {
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 11))
                                .foregroundStyle(.tertiary)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(Theme.Surface.control)
                .clipShape(RoundedRectangle(cornerRadius: Theme.Layout.cardRadius))
                .overlay(
                    RoundedRectangle(cornerRadius: Theme.Layout.cardRadius)
                        .stroke(Theme.Border.subtle, lineWidth: 1)
                )
            }
            
            if !viewport.isCompactWidth {
                Text(DisplayFormatter.counter(current: filteredProfiles.isEmpty ? 0 : activeIndex + 1, total: filteredProfiles.count))
                    .font(.system(size: 11, weight: .bold, design: .monospaced).monospacedDigit())
                    .foregroundStyle(.secondary)
                    .fixedSize()
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(Theme.Surface.well)
                    .clipShape(RoundedRectangle(cornerRadius: Theme.Layout.cardRadius))
            }
        }
    }
    
    // MARK: - DEBUG Bench Menu
    
    #if DEBUG
    private func debugBenchMenu(isCompact: Bool) -> some View {
        Menu {
            Section("Compact Height Dial Experiment") {
                ForEach(CompactBrewDialMode.allCases, id: \.rawValue) { mode in
                    Button {
                        compactDialModeRaw = mode.rawValue
                    } label: {
                        HStack {
                            Text(mode.displayName)
                            if compactDialMode == mode {
                                Image(systemName: "checkmark")
                            }
                        }
                    }
                }
            }
            
            Section("Telemetry Source Override") {
                Button {
                    primedScenario = nil
                } label: {
                    HStack {
                        Text("Live Bluetooth (Hardware)")
                        if primedScenario == nil {
                            Image(systemName: "checkmark")
                        }
                    }
                }

                ForEach(shotRecordStore.mockScenarios + shotRecordStore.shotRecords, id: \.id) { scenario in
                    Button {
                        primedScenario = scenario
                    } label: {
                        HStack {
                            Text(scenario.profileName.isEmpty ? scenario.id : "\(scenario.profileName) · \(scenario.timestamp.formatted(.dateTime.month(.abbreviated).day().hour().minute()))")
                            if primedScenario?.id == scenario.id {
                                Image(systemName: "checkmark")
                            }
                        }
                    }
                }
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: primedScenario != nil ? "bolt.horizontal.fill" : "ladybug.fill")
                    .font(.system(size: 9))
                if !isCompact || primedScenario != nil {
                    Text(primedScenario != nil ? "SIM: \(primedScenario!.id.prefix(6))" : "DEBUG")
                        .font(.system(size: 9, weight: .black, design: .monospaced))
                }
            }
            .foregroundStyle(primedScenario != nil ? .cyan : .orange)
            .padding(.horizontal, isCompact && primedScenario == nil ? 7 : 8)
            .padding(.vertical, 5)
            .background((primedScenario != nil ? Color.cyan : Color.orange).opacity(0.15))
            .clipShape(RoundedRectangle(cornerRadius: Theme.Layout.controlRadius))
        }
    }
    #endif
    
    // MARK: - Profile Navigation & Session Synchronization
    
    private func stepProfile(by delta: Int) {
        guard !filteredProfiles.isEmpty else { return }
        withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
            let next = (activeIndex + delta) % filteredProfiles.count
            activeIndex = next < 0 ? filteredProfiles.count - 1 : next
            knobRotation += Double(delta) * 30.0
            syncSessionProfile()
        }
    }
    
    private func syncSessionProfile() {
        if let current = catalogProfile {
            let (effective, dose) = profileStore.effectiveProfile(
                for: current,
                fallbackDose: settings.defaultDose
            )
            self.sessionProfile = effective
            self.sessionDose = dose
            self.lastSelectedProfileID = current.id
        } else {
            self.sessionProfile = nil
        }
    }
    
    private func handleKnobDrag(translationX: Double) {
        let sensitivity = 1.2
        let stepThreshold = 32.0
        
        let delta = translationX - dragAccumulator
        knobRotation += delta * sensitivity
        dragAccumulator = translationX
        
        if abs(dragAccumulator) > stepThreshold {
            let direction = dragAccumulator > 0 ? 1 : -1
            stepProfile(by: direction)
            dragAccumulator = 0.0
        }
    }
    
    private func restoreLastSelection() {
        guard !profiles.isEmpty else { return }
        if let foundIndex = profiles.firstIndex(where: { $0.id == lastSelectedProfileID }) {
            activeIndex = foundIndex
        } else {
            activeIndex = 0
        }
    }
    
    private var noSearchResultsView: some View {
        VStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 32))
                .foregroundStyle(.tertiary)
            Text("No profiles match \"\(searchFilter)\"")
                .font(.headline)
                .foregroundStyle(.secondary)
            Button("Clear Search") {
                searchFilter = ""
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .tint(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.appCard)
        .clipShape(RoundedRectangle(cornerRadius: Theme.Layout.heroRadius))
    }
    
    private var emptyCatalogView: some View {
        VStack(spacing: 8) {
            Image(systemName: "cup.and.saucer")
                .font(.largeTitle)
                .foregroundStyle(.secondary)
            Text("Catalog Empty")
                .font(.headline)
        }
    }
}
