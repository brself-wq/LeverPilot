//
//  LeverPilotApp.swift
//  LeverPilot
//

import SwiftUI
import MeticulousProfile
import EspressoBLE
#if os(iOS)
import AVFoundation
import UIKit
#endif

@main
struct LeverPilotApp: App {
    
    // MARK: - App-Level Shared Singletons
    @State private var profileStore = ProfileStore()
    @State private var shotRecordStore = ShotRecordStore()
    @State private var settingsStore = SettingsStore()
    @State private var bleManager = EspressoBLEManager(savedDevices: loadSavedBLEDevices())
    @State private var coordinator = ShotCoordinator()
    @State private var activeTelemetryProvider: (any TelemetryProvider)?
    @State private var showAbortConfirmation: Bool = false
    
    // MARK: - Scene Phase & Power Management
    @Environment(\.scenePhase) private var scenePhase
    
    // MARK: - Root Navigation Destination
    @State private var currentDestination: AppDestination = .brew
    
    // MARK: - Active Extraction / Shot Modal Overlays
    @State private var activeExtractionProfile: Profile? = nil
    @State private var completedRecordForReview: ShotRecord? = nil
    
    init() {
        #if os(iOS)
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.ambient, options: .mixWithOthers)
            try session.setActive(true)
        } catch {
            print("[AudioSession] ⚠️ Failed to configure ambient session: \(error)")
        }
        #endif
    }
    
    var body: some Scene {
        #if os(macOS)
        WindowGroup {
            rootShellView
                .frame(
                    minWidth: Theme.Responsive.macMinWindowSize.width,
                    minHeight: Theme.Responsive.macMinWindowSize.height
                )
        }
        .defaultSize(
            width: Theme.Responsive.macDefaultWindowSize.width,
            height: Theme.Responsive.macDefaultWindowSize.height
        )
        .windowResizability(.contentMinSize)
        #else
        WindowGroup {
            rootShellView
        }
        #endif
    }
    
    private var rootShellView: some View {
        GeometryReader { proxy in
            let viewport = ViewportRegime(size: proxy.size)
            
            ZStack {
                // 1. BASE LAYER: Active Workspace
                workspaceLayer
                    .transition(.opacity)
                
                // 2. BREW BOTTOM-LEFT HAMBURGER MENU (History & Settings host it in their top-leading bar)
                if currentDestination == .brew {
                    VStack {
                        Spacer()
                        HStack {
                            universalHamburgerMenu
                                .padding(.leading, viewport.isCompact ? Theme.Brew.outerHorizontalPaddingCompact : Theme.Brew.outerHorizontalPaddingRegular)
                                .padding(.bottom, viewport.isCompact ? 10 : 22)
                            Spacer()
                        }
                    }
                }
                
                // 3. EXTRACTION LAYER: Cross-Platform HUD (Visible only in flight)
                extractionOverlay
                
                // 4. ACCESSIBLE ABORT CONFIRMATION MODAL
                abortConfirmationOverlay
                
                // 5. POST-SHOT LAYER: Full-Screen Shot Record / Shot History
                postShotReviewOverlay
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .preferredColorScheme(.dark)
        .modifier(
            AppLifecycleModifier(
                scenePhase: scenePhase,
                settingsStore: settingsStore,
                isBrewingActive: activeExtractionProfile != nil && (coordinator.state == .armed || coordinator.state == .extracting),
                onSceneActive: {
                    syncMeticulousServer()
                },
                onSceneBackground: {
                    Task { await MeticulousServer.shared.stop() }
                },
                onServerSettingsChanged: {
                    syncMeticulousServer()
                }
            )
        )
    }
    
    // MARK: - Workspace Routing
    
    @ViewBuilder
    private var workspaceLayer: some View {
        Group {
            switch currentDestination {
            case .brew:
                ProfileConsoleView(
                    profiles: profileStore.profiles,
                    profileStore: profileStore,
                    bleManager: bleManager,
                    shotRecordStore: shotRecordStore,
                    settings: settingsStore,
                    onArm: { profile, dose, scenario in
                        launchShot(with: profile, dose: dose, primedScenario: scenario)
                    }
                )
            case .history:
                ShotHistoryBrowserView(shotRecordStore: shotRecordStore) {
                    universalHamburgerMenu
                }
            case .settings:
                SettingsView(settings: settingsStore) {
                    universalHamburgerMenu
                }
            }
        }
    }
    
    // MARK: - Extracted Modal Overlays
    
    @ViewBuilder
    private var abortConfirmationOverlay: some View {
        if showAbortConfirmation {
            Color.black.opacity(0.65)
                .ignoresSafeArea()
                .transition(.opacity)
                .zIndex(25)
                .onTapGesture {
                    withAnimation(.easeInOut(duration: 0.15)) {
                        showAbortConfirmation = false
                    }
                }
            
            abortConfirmationCard
                .transition(.scale(scale: 0.95).combined(with: .opacity))
                .zIndex(30)
        }
    }
    
    @ViewBuilder
    private var postShotReviewOverlay: some View {
        if let shotRecord = completedRecordForReview {
            ShotRecordView(
                record: shotRecord,
                onDismiss: {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        completedRecordForReview = nil
                    }
                }
            )
            .transition(.opacity)
            .zIndex(40)
        }
    }
    
    @ViewBuilder
    private var extractionOverlay: some View {
        if activeExtractionProfile != nil {
            let domainLabel = coordinator.currentStage?.dynamics.over.rawValue.capitalized ?? "Time"
            
            BaristaHUDView(
                frame: coordinator.guidanceFrame,
                planCurve: coordinator.planCurve,
                actualHistory: coordinator.actualHistory,
                exitTriggerItems: coordinator.exitTriggerItems,
                stagePills: coordinator.stagePills,
                domainLabel: domainLabel,
                finalWeightTarget: coordinator.resolvedTargetWeight,
                nominalDuration: 32.0,
                windowSpan: StageDynamicsChartView.slidingWindowSpan,
                isAlarmActive: coordinator.isAlarmActive,
                elapsedTime: coordinator.elapsedTime,
                stageTime: coordinator.stageTime,
                actualWeight: coordinator.actualWeight,
                approachProgress: coordinator.approachProgress,
                isScaleStale: coordinator.currentFrame.isScaleStale,
                isPressureStale: coordinator.currentFrame.isPressureStale
            )
            .onChange(of: coordinator.state) { _, newState in
                if newState == .extracting {
                    bleManager.startScaleTimer()
                } else if newState == .shotEnded {
                    concludeShot()
                }
                updateIdleTimer()
            }
            .overlay(alignment: .topTrailing) {
                Button(action: {
                    withAnimation(.easeInOut(duration: 0.15)) {
                        showAbortConfirmation = true
                    }
                }) {
                    Image(systemName: "xmark")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(.secondary.opacity(0.8))
                        .frame(width: 26, height: 26)
                        .background(Theme.Surface.control, in: Circle())
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .padding(5)
            }
            .transition(.opacity)
            .zIndex(10)
        }
    }
    
    // MARK: - Universal Hamburger Menu
    
    private var universalHamburgerMenu: some View {
        Menu {
            Button {
                withAnimation(.easeInOut(duration: 0.2)) { currentDestination = .settings }
            } label: {
                Label(AppDestination.settings.rawValue, systemImage: AppDestination.settings.systemImage)
            }
            
            Divider()
            
            Button {
                withAnimation(.easeInOut(duration: 0.2)) { currentDestination = .brew }
            } label: {
                Label(AppDestination.brew.rawValue, systemImage: AppDestination.brew.systemImage)
            }
            
            Button {
                withAnimation(.easeInOut(duration: 0.2)) { currentDestination = .history }
            } label: {
                Label(AppDestination.history.rawValue, systemImage: AppDestination.history.systemImage)
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "line.3.horizontal")
                    .font(.system(size: 14, weight: .bold))
                Image(systemName: "chevron.down")
                    .font(.system(size: 8, weight: .bold))
            }
            .foregroundStyle(.white.opacity(0.85))
            .padding(8)
            .background(Theme.Surface.control)
            .clipShape(RoundedRectangle(cornerRadius: Theme.Layout.cardRadius))
            .overlay(
                RoundedRectangle(cornerRadius: Theme.Layout.cardRadius)
                    .strokeBorder(Theme.Border.glassGradient, lineWidth: 1)
            )
        }
        .menuOrder(.fixed)
        .menuStyle(.borderlessButton)
        .tint(.white)
        .fixedSize()
    }
    
    // MARK: - High-Contrast End / Abort Dialog
    
    private var abortConfirmationCard: some View {
        VStack(spacing: 18) {
            VStack(spacing: 6) {
                Text("End Shot?")
                    .font(.headline.weight(.black))
                    .foregroundStyle(.white)
                
                Text("Save telemetry to history, discard this pull, or return to brewing.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            .padding(.top, 4)
            
            VStack(spacing: 10) {
                Button(action: {
                    withAnimation(.easeInOut(duration: 0.15)) {
                        showAbortConfirmation = false
                    }
                    concludeShot()
                }) {
                    HStack(spacing: 6) {
                        Image(systemName: "checkmark.circle.fill")
                        Text("Save & Finish")
                    }
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 44)
                    .background(Theme.Surface.control)
                    .clipShape(RoundedRectangle(cornerRadius: Theme.Layout.cardRadius))
                    .overlay(
                        RoundedRectangle(cornerRadius: Theme.Layout.cardRadius)
                            .strokeBorder(Theme.Border.glassGradient, lineWidth: 1)
                    )
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                
                Button(action: {
                    withAnimation(.easeInOut(duration: 0.15)) {
                        showAbortConfirmation = false
                    }
                    abortShot()
                }) {
                    HStack(spacing: 6) {
                        Image(systemName: "trash.fill")
                        Text("Discard Shot")
                    }
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(Color(red: 1.0, green: 0.42, blue: 0.42))
                    .frame(maxWidth: .infinity)
                    .frame(height: 44)
                    .background(Color.red.opacity(0.12))
                    .clipShape(RoundedRectangle(cornerRadius: Theme.Layout.cardRadius))
                    .overlay(
                        RoundedRectangle(cornerRadius: Theme.Layout.cardRadius)
                            .strokeBorder(Color(red: 1.0, green: 0.42, blue: 0.42).opacity(0.4), lineWidth: 1)
                    )
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                Button(action: {
                    withAnimation(.easeInOut(duration: 0.15)) {
                        showAbortConfirmation = false
                    }
                }) {
                    Text("Keep Brewing")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(.white.opacity(0.9))
                        .frame(maxWidth: .infinity)
                        .frame(height: 44)
                        .background(Color.white.opacity(0.08))
                        .clipShape(RoundedRectangle(cornerRadius: Theme.Layout.cardRadius))
                        .overlay(
                            RoundedRectangle(cornerRadius: Theme.Layout.cardRadius)
                                .strokeBorder(Color.white.opacity(0.15), lineWidth: 1)
                        )
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(22)
        .frame(width: 320)
        .background(Theme.Surface.overlay)
        .clipShape(RoundedRectangle(cornerRadius: Theme.Layout.heroRadius))
        .overlay(
            RoundedRectangle(cornerRadius: Theme.Layout.heroRadius)
                .strokeBorder(Theme.Border.glassGradient, lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.55), radius: 24, y: 8)
    }
    
    // MARK: - Machine Lifecycle Handlers
    
    private func launchShot(with profile: Profile, dose: Double? = nil, primedScenario: ShotRecord? = nil) {
        coordinator.configure(from: settingsStore)
        let resolvedDose = dose ?? settingsStore.defaultDose
        coordinator.arm(with: profile, dose: resolvedDose, store: profileStore)
        
        let provider: any TelemetryProvider
        if let primedScenario {
            let scenarioProvider = ScenarioTelemetryProvider(scenario: primedScenario)
            provider = scenarioProvider
            self.activeTelemetryProvider = provider
            coordinator.attach(telemetryProvider: provider)
            scenarioProvider.start()
        } else {
            bleManager.tareScale()
            bleManager.resetScaleTimer()
            
            let ble = BLETelemetryProvider(bleManager: bleManager)
            provider = ble
            self.activeTelemetryProvider = provider
            coordinator.attach(telemetryProvider: provider)
            ble.start()
        }
        
        withAnimation(.easeInOut(duration: 0.25)) {
            self.activeExtractionProfile = profile
        }
    }
    
    private func concludeShot() {
        guard activeExtractionProfile != nil else { return }
        
        if coordinator.completedShotRecord == nil {
            coordinator.endExtraction()
        }
        
        bleManager.stopScaleTimer()
        activeTelemetryProvider?.stop()
        activeTelemetryProvider = nil
        coordinator.detachTelemetry()
        
        if let finishedRecord = coordinator.completedShotRecord {
            try? shotRecordStore.recordCompletedShot(finishedRecord)
            
            withAnimation(.easeInOut(duration: 0.25)) {
                activeExtractionProfile = nil
                completedRecordForReview = finishedRecord
            }
        } else {
            withAnimation(.easeInOut(duration: 0.25)) {
                activeExtractionProfile = nil
            }
        }
    }
    
    private func abortShot() {
        bleManager.stopScaleTimer()
        activeTelemetryProvider?.stop()
        activeTelemetryProvider = nil
        coordinator.detachTelemetry()
        coordinator.abort()
        
        withAnimation(.easeInOut(duration: 0.25)) {
            activeExtractionProfile = nil
        }
    }
    
    private func updateIdleTimer() {
        #if os(iOS)
        let isBrewingActive = activeExtractionProfile != nil
            && (coordinator.state == .armed || coordinator.state == .extracting)
        
        let shouldKeepAwake = settingsStore.keepDisplayAwake
            && scenePhase == .active
            && isBrewingActive
        
        UIApplication.shared.isIdleTimerDisabled = shouldKeepAwake
        #endif
    }
    
    private func syncMeticulousServer() {
        let pStore = profileStore
        let sStore = shotRecordStore
        Task {
            await MeticulousServer.shared.configure(
                port: settingsStore.meticulousPort,
                isEnabled: settingsStore.enableMeticulousServer,
                isTraceLoggingEnabled: settingsStore.traceLogging,
                profileProvider: {
                    await MainActor.run { pStore.profiles }
                },
                shotProvider: {
                    await MainActor.run { sStore.shotRecords }
                }
            )
        }
    }
    
    private static func loadSavedBLEDevices() -> [BLEDeviceRole: UUID] {
        var saved: [BLEDeviceRole: UUID] = [:]
        for role in BLEDeviceRole.allCases {
            if let raw = UserDefaults.standard.string(forKey: "ble.device.\(role.rawValue)"),
               let uuid = UUID(uuidString: raw) {
                saved[role] = uuid
            }
        }
        return saved
    }
}

// MARK: - Extracted App Lifecycle & Settings Modifier

private struct AppLifecycleModifier: ViewModifier {
    let scenePhase: ScenePhase
    let settingsStore: SettingsStore
    let isBrewingActive: Bool
    let onSceneActive: () -> Void
    let onSceneBackground: () -> Void
    let onServerSettingsChanged: () -> Void
    
    func body(content: Content) -> some View {
        content
            .onAppear {
                UserDefaults.standard.removeObject(forKey: "BQ_Folder_Security_Bookmark")
                UserDefaults.standard.removeObject(forKey: "bq.delivered_shot_ids")
                updateIdleTimer()
            }
            .onChange(of: scenePhase) { _, newPhase in
                updateIdleTimer()
                MeticulousTraceLogger.log("[Lifecycle] scenePhase changed to: \(newPhase)")
                if newPhase == .active {
                    onSceneActive()
                } else if newPhase == .background {
                    onSceneBackground()
                }
            }
            .onChange(of: settingsStore.enableMeticulousServer) { _, _ in
                onServerSettingsChanged()
            }
            .onChange(of: settingsStore.meticulousPort) { _, _ in
                onServerSettingsChanged()
            }
            .onChange(of: settingsStore.traceLogging) { _, _ in
                onServerSettingsChanged()
            }
            .onChange(of: settingsStore.keepDisplayAwake) { _, _ in
                updateIdleTimer()
            }
            .onChange(of: isBrewingActive) { _, _ in
                updateIdleTimer()
            }
    }
    
    private func updateIdleTimer() {
        #if os(iOS)
        let shouldKeepAwake = settingsStore.keepDisplayAwake
            && scenePhase == .active
            && isBrewingActive
        
        UIApplication.shared.isIdleTimerDisabled = shouldKeepAwake
        #endif
    }
}
