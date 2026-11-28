//
//  ShotHistoryBrowserView.swift
//  LeverPilot
//

import SwiftUI
import Charts
import MeticulousProfile

public struct ShotHistoryBrowserView: View {
    let shotRecordStore: ShotRecordStore
    var onReplayRequested: ((ShotRecord) -> Void)? = nil
    private let navigationMenu: AnyView?
    
    @State private var selectedShotID: String? = nil
    @State private var searchQuery: String = ""
    @State private var shotPendingDelete: ShotRecord? = nil
    @State private var showDeleteConfirmation: Bool = false
    @State private var shotForReplay: ShotRecord? = nil
    @State private var shotForProfileAudit: ShotRecord? = nil
    
    public init(
        shotRecordStore: ShotRecordStore,
        onReplayRequested: ((ShotRecord) -> Void)? = nil
    ) {
        self.shotRecordStore = shotRecordStore
        self.onReplayRequested = onReplayRequested
        self.navigationMenu = nil
    }
    
    public init<MenuContent: View>(
        shotRecordStore: ShotRecordStore,
        onReplayRequested: ((ShotRecord) -> Void)? = nil,
        @ViewBuilder navigationMenu: () -> MenuContent
    ) {
        self.shotRecordStore = shotRecordStore
        self.onReplayRequested = onReplayRequested
        self.navigationMenu = AnyView(navigationMenu())
    }
    
    // MARK: - Filtered & Sorted Scenarios
    
    private var filteredShots: [ShotRecord] {
        let query = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if query.isEmpty {
            return shotRecordStore.shotRecords
        }
        return shotRecordStore.shotRecords.filter { shot in
            shot.profileName.localizedCaseInsensitiveContains(query)
        }
    }
    
    private var selectedShot: ShotRecord? {
        if let id = selectedShotID, let found = filteredShots.first(where: { $0.id == id }) {
            return found
        }
        return filteredShots.first
    }
    
    private var selectedIndex: Int? {
        guard let shot = selectedShot else { return nil }
        return filteredShots.firstIndex(where: { $0.id == shot.id })
    }
    
    public var body: some View {
        ZStack {
            Theme.Surface.canvas
                .ignoresSafeArea()
            
            GeometryReader { proxy in
                let viewport = ViewportRegime(size: proxy.size)
                let outerHPad = viewport.isCompact
                    ? Theme.History.outerHorizontalPaddingCompact
                    : Theme.History.outerHorizontalPaddingRegular
                
                VStack(spacing: 0) {
                    topBar(viewport: viewport)
                        .avoidingWindowControls()
                        .padding(.horizontal, outerHPad)
                        .padding(.top, viewport.isCompactHeight ? 8 : 14)
                        .padding(.bottom, viewport.isCompactHeight ? 8 : 12)
                    
                    Divider().background(Theme.Border.hair)
                    
                    if filteredShots.isEmpty {
                        emptyStateView
                    } else {
                        HStack(spacing: 0) {
                            masterShotList(viewport: viewport)
                                .frame(
                                    minWidth: Theme.History.listMinWidth,
                                    idealWidth: Theme.History.listIdealWidth,
                                    maxWidth: Theme.History.listMaxWidth
                                )
                            
                            Divider().background(Theme.Border.hair)
                            
                            if let shot = selectedShot {
                                detailTelemetryPane(for: shot, viewport: viewport)
                            } else {
                                Spacer()
                            }
                        }
                    }
                }
            }
        }
        #if os(macOS)
        .sheet(item: $shotForReplay) { shot in
            ShotReplayView(shot: shot) {
                shotForReplay = nil
            }
            .frame(minWidth: 800, minHeight: 600)
        }
        #else
        .fullScreenCover(item: $shotForReplay) { shot in
            ShotReplayView(shot: shot) {
                shotForReplay = nil
            }
        }
        #endif
        // Profile Snapshot Audit Sheet (Universal across macOS & iOS)
        .sheet(item: $shotForProfileAudit) { shot in
            ShotProfileAuditSheet(shot: shot) {
                shotForProfileAudit = nil
            }
        }
        .confirmationDialog(
            "Delete Shot Record?",
            isPresented: $showDeleteConfirmation,
            titleVisibility: .visible,
            presenting: shotPendingDelete
        ) { shot in
            Button("Delete", role: .destructive) {
                performDelete(shot: shot)
            }
            Button("Cancel", role: .cancel) {}
        } message: { shot in
            Text("Are you sure you want to delete \"\(shot.profileName)\" (\(formattedDate(shot.timestamp)))? This action cannot be undone.")
        }
        .onAppear {
            if selectedShotID == nil {
                selectedShotID = filteredShots.first?.id
            }
        }
        .onChange(of: searchQuery) { _, _ in
            selectedShotID = filteredShots.first?.id
        }
    }
    
    // MARK: - Top Navigation Bar
    
    private func topBar(viewport: ViewportRegime) -> some View {
        HStack(spacing: viewport.isCompact ? 10 : 14) {
            if let navigationMenu {
                navigationMenu
            }
            
            HStack(spacing: 6) {
                Button(action: selectPreviousShot) {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 11, weight: .bold))
                        .frame(width: 28, height: 28)
                        .background(Theme.Surface.control)
                        .clipShape(RoundedRectangle(cornerRadius: Theme.Layout.controlRadius))
                }
                .buttonStyle(.plain)
                .disabled(!canStepBackward)
                
                Button(action: selectNextShot) {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 11, weight: .bold))
                        .frame(width: 28, height: 28)
                        .background(Theme.Surface.control)
                        .clipShape(RoundedRectangle(cornerRadius: Theme.Layout.controlRadius))
                }
                .buttonStyle(.plain)
                .disabled(!canStepForward)
            }
            
            if let idx = selectedIndex, !filteredShots.isEmpty {
                Text(DisplayFormatter.counter(current: idx + 1, total: filteredShots.count))
                    .font(.system(size: 11, weight: .bold, design: .monospaced).monospacedDigit())
                    .foregroundStyle(.secondary)
                    .fixedSize()
            }
            
            Spacer(minLength: 6)
            
            // Search Input Field
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                
                TextField("Search...", text: $searchQuery)
                    .textFieldStyle(.plain)
                    .font(.system(size: 12))
                    .frame(minWidth: 70, idealWidth: 150, maxWidth: 200)
                
                if !searchQuery.isEmpty {
                    Button(action: { searchQuery = "" }) {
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
    }
    
    // MARK: - Master Shot List
    
    private func masterShotList(viewport: ViewportRegime) -> some View {
        let sideInset: CGFloat = viewport.isCompact ? 10 : 14
        
        return List {
            ForEach(filteredShots) { shot in
                shotRowCard(shot: shot, isSelected: shot.id == selectedShot?.id)
                    .contentShape(Rectangle())
                    .onTapGesture {
                        selectedShotID = shot.id
                    }
                    .contextMenu {
                        Button {
                            triggerReplay(for: shot)
                        } label: {
                            Label("Replay", systemImage: "play.circle")
                        }
                        
                        Button {
                            shotForProfileAudit = shot
                        } label: {
                            Label("Profile", systemImage: "list.bullet.rectangle")
                        }
                        
                        Divider()
                        
                        Button(role: .destructive) {
                            shotPendingDelete = shot
                            showDeleteConfirmation = true
                        } label: {
                            Label("Delete", systemImage: "trash")
                        }
                    }
                    .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                        Button(role: .destructive) {
                            shotPendingDelete = shot
                            showDeleteConfirmation = true
                        } label: {
                            Label("Delete", systemImage: "trash")
                        }
                    }
                    .listRowInsets(EdgeInsets(top: 3, leading: sideInset, bottom: 3, trailing: sideInset))
                    .listRowSeparator(.hidden)
                    .listRowBackground(Color.clear)
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(Color.clear)
    }
    
    private func shotRowCard(shot: ShotRecord, isSelected: Bool) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(shot.profileName)
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                
                Spacer()
                
                if shot.isAborted {
                    Text("ABORTED")
                        .font(.system(size: 8, weight: .black, design: .monospaced))
                        .foregroundStyle(Theme.Telemetry.alert)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 2)
                        .background(Theme.Telemetry.alert.opacity(0.15), in: Capsule())
                }
            }
            
            HStack {
                Text(formattedDate(shot.timestamp))
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(.tertiary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                
                Spacer(minLength: 4)
                
                HStack(spacing: 8) {
                    Text(DisplayFormatter.grams(shot.finalWeight, places: 1))
                        .font(.system(size: 11, weight: .bold, design: .monospaced).monospacedDigit())
                        .foregroundStyle(Theme.Telemetry.weight)
                    
                    Text(DisplayFormatter.shotClock(shot.duration))
                        .font(.system(size: 10, design: .monospaced).monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                .fixedSize()
            }
        }
        .padding(10)
        .background(isSelected ? Theme.Surface.selected : Theme.Surface.wellSubtle)
        .clipShape(RoundedRectangle(cornerRadius: Theme.Layout.cardRadius))
        .overlay(
            RoundedRectangle(cornerRadius: Theme.Layout.cardRadius)
                .stroke(isSelected ? Theme.Border.active : Color.clear, lineWidth: 1)
        )
    }
    
    // MARK: - Detail Telemetry Pane
    
    private func detailTelemetryPane(for shot: ShotRecord, viewport: ViewportRegime) -> some View {
        let peakPressure = shot.samples.map(\.pressure).max() ?? 0.0
        let peakFlow = shot.samples.map(\.flow).max() ?? 0.0
        let yCeiling = calculateTightCeiling(peakPressure: peakPressure, peakFlow: peakFlow)
        
        let maxSampleTime = shot.samples.last?.timestamp ?? shot.duration
        let xCeiling = max(max(shot.duration, maxSampleTime) + 0.5, 10.0)
        
        let detailHPad = viewport.isCompact
            ? Theme.History.detailHorizontalPaddingCompact
            : Theme.History.detailHorizontalPaddingRegular
        
        return VStack(spacing: 0) {
            // 1. Dossier Header
            dossierHeader(for: shot, isCompactHeight: viewport.isCompactHeight)
                .padding(.horizontal, detailHPad)
                .padding(.top, viewport.isCompactHeight ? 8 : 16)
                .padding(.bottom, viewport.isCompactHeight ? 8 : 14)
            
            Divider().background(Theme.Border.hair)
            
            // 2. High-Density Telemetry Chart
            telemetryChart(shot: shot, yCeiling: yCeiling, xCeiling: xCeiling)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.horizontal, viewport.isCompact ? 10 : 16)
                .padding(.top, viewport.isCompactHeight ? 8 : 14)
                .padding(.bottom, viewport.isCompactHeight ? 4 : 8)
            
            // 3. Stage Sequence Breadcrumbs
            stageBreadcrumbBar(for: shot)
                .padding(.horizontal, detailHPad)
                .padding(.bottom, viewport.isCompactHeight ? 6 : 10)
            
            Divider().background(Theme.Border.hair)
            
            // 4. Integrated 4-Card Legend Footer
            telemetryLegendFooter(shot: shot, peakPressure: peakPressure, peakFlow: peakFlow, isCompactHeight: viewport.isCompactHeight)
                .padding(.horizontal, viewport.isCompact ? 12 : 16)
                .padding(.vertical, viewport.isCompactHeight ? 6 : 10)
                .background(Theme.Surface.footer)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
    
    // MARK: - Dossier Header
    
    private func dossierHeader(for shot: ShotRecord, isCompactHeight: Bool) -> some View {
        let dose = shot.doseWeight ?? 18.0
        
        return HStack(alignment: .center, spacing: 10) {
            VStack(alignment: .leading, spacing: isCompactHeight ? 2 : 3) {
                Text(shot.profileName)
                    .font(.system(size: isCompactHeight ? 14 : 15, weight: .bold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                
                // Barista Shorthand: Temp · Dose In ➔ Final Weight Out · Ratio (Single-line safe)
                HStack(spacing: 6) {
                    Text(DisplayFormatter.temperature(shot.brewTemperature))
                        .foregroundStyle(.secondary)
                    
                    Text("·").foregroundStyle(.tertiary)
                    
                    Text("\(DisplayFormatter.grams(dose, places: 1)) In ➔ \(DisplayFormatter.grams(shot.finalWeight, places: 1)) Out")
                        .foregroundStyle(.white.opacity(0.85))
                    
                    Text("·").foregroundStyle(.tertiary)
                    
                    Text(DisplayFormatter.brewRatio(dose: dose, output: shot.finalWeight))
                        .fontWeight(.bold)
                        .foregroundStyle(.white.opacity(0.9))
                }
                .font(.system(size: 11, design: .monospaced).monospacedDigit())
                .lineLimit(1)
                .minimumScaleFactor(0.75)
            }
            
            Spacer(minLength: 6)
            
            HStack(spacing: 8) {
                // Archived Profile Audit Action Trigger
                Button {
                    shotForProfileAudit = shot
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "list.bullet.rectangle")
                            .font(.system(size: 9, weight: .bold))
                        Text("Profile")
                            .font(.system(size: 11, weight: .bold))
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(Theme.Surface.control)
                    .foregroundStyle(.white)
                    .clipShape(RoundedRectangle(cornerRadius: Theme.Layout.controlRadius))
                    .overlay(
                        RoundedRectangle(cornerRadius: Theme.Layout.controlRadius)
                            .stroke(Theme.Border.subtle, lineWidth: 1)
                    )
                }
                .buttonStyle(.plain)
                .fixedSize()
                
                // Explicit Playback / Live Replay Action Trigger
                Button {
                    triggerReplay(for: shot)
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "play.fill")
                            .font(.system(size: 9, weight: .bold))
                        Text("Replay")
                            .font(.system(size: 11, weight: .bold))
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 6)
                    .background(Theme.Surface.control)
                    .foregroundStyle(.white)
                    .clipShape(RoundedRectangle(cornerRadius: Theme.Layout.controlRadius))
                    .overlay(
                        RoundedRectangle(cornerRadius: Theme.Layout.controlRadius)
                            .stroke(Theme.Border.subtle, lineWidth: 1)
                    )
                }
                .buttonStyle(.plain)
                .fixedSize()
            }
        }
    }
    
    // MARK: - Telemetry Chart Canvas
    
    private func telemetryChart(shot: ShotRecord, yCeiling: Double, xCeiling: Double) -> some View {
        let maxWeight = max(shot.finalWeight, 1.0)
        let weightFactor = (yCeiling * 0.78) / maxWeight
        let stageBoundaryTimes = extractStageBoundaryTimes(samples: shot.samples)
        
        let yStride = yCeiling <= 6.0 ? 1.0 : 2.0
        let ySteps: [Double] = stride(from: 0.0, through: yCeiling, by: yStride).map { $0 }
        
        return Chart {
            // Stage divider hairlines
            ForEach(stageBoundaryTimes, id: \.self) { boundaryTime in
                RuleMark(x: .value("Stage Divider", boundaryTime))
                    .lineStyle(StrokeStyle(lineWidth: 1.0, dash: [4, 3]))
                    .foregroundStyle(Color.white.opacity(0.22))
            }
            
            // Telemetry traces
            ForEach(shot.samples) { sample in
                LineMark(
                    x: .value("Time", sample.timestamp),
                    y: .value("Pressure", sample.pressure),
                    series: .value("Stream", "Pressure")
                )
                .foregroundStyle(Theme.Telemetry.pressure)
                .lineStyle(StrokeStyle(lineWidth: 2.2))
                .interpolationMethod(.monotone)
                
                LineMark(
                    x: .value("Time", sample.timestamp),
                    y: .value("Flow", sample.flow),
                    series: .value("Stream", "Flow")
                )
                .foregroundStyle(Theme.Telemetry.flow)
                .lineStyle(StrokeStyle(lineWidth: 1.8))
                .interpolationMethod(.monotone)
                
                LineMark(
                    x: .value("Time", sample.timestamp),
                    y: .value("Weight", sample.weight * weightFactor),
                    series: .value("Stream", "Weight")
                )
                .foregroundStyle(Theme.Telemetry.weight)
                .lineStyle(StrokeStyle(lineWidth: 2.0))
                .interpolationMethod(.monotone)
            }
            
            if let last = shot.samples.last {
                PointMark(
                    x: .value("Time", last.timestamp),
                    y: .value("Weight", last.weight * weightFactor)
                )
                .foregroundStyle(Theme.Telemetry.weight)
                .symbolSize(36)
            }
        }
        .chartXScale(domain: 0...xCeiling)
        .chartYScale(domain: 0...yCeiling)
        .chartYAxis {
            AxisMarks(position: .leading, values: ySteps) { val in
                if let flowVal = val.as(Double.self) {
                    AxisValueLabel {
                        Text("\(Int(flowVal))")
                            .font(.system(size: 9, weight: .bold, design: .monospaced))
                            .foregroundStyle(Theme.Telemetry.flow.opacity(0.85))
                    }
                }
            }
            AxisMarks(position: .trailing, values: ySteps) { val in
                AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5))
                    .foregroundStyle(Theme.Border.hair)
                if let pressVal = val.as(Double.self) {
                    AxisValueLabel {
                        Text("\(Int(pressVal))")
                            .font(.system(size: 9, weight: .bold, design: .monospaced))
                            .foregroundStyle(Theme.Telemetry.pressure.opacity(0.85))
                    }
                }
            }
        }
        .chartXAxis {
            AxisMarks(values: stride(from: 0.0, through: xCeiling, by: xCeiling > 35 ? 10.0 : 5.0).map { $0 }) {
                AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5, dash: [4, 4]))
                    .foregroundStyle(Theme.Border.hair)
                AxisValueLabel()
                    .font(.system(size: 9, design: .monospaced))
                    .foregroundStyle(.secondary)
            }
        }
    }
    
    // MARK: - Stage Breadcrumb Bar
    
    private func stageBreadcrumbBar(for shot: ShotRecord) -> some View {
        let names = extractExecutedStageNames(for: shot)
        
        return ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(Array(names.enumerated()), id: \.offset) { index, name in
                    Text(name)
                        .font(.system(size: 9, weight: .bold, design: .monospaced))
                        .foregroundStyle(.secondary)
                    
                    if index < names.count - 1 {
                        Text("➔")
                            .font(.system(size: 8, weight: .bold))
                            .foregroundStyle(Theme.Border.active)
                    }
                }
            }
        }
    }
    
    // MARK: - 4-Card Legend Footer
    
    private func telemetryLegendFooter(
        shot: ShotRecord,
        peakPressure: Double,
        peakFlow: Double,
        isCompactHeight: Bool
    ) -> some View {
        HStack(spacing: 8) {
            legendMetricCard(
                category: "PEAK",
                title: "PRESSURE",
                value: DisplayFormatter.decimal(peakPressure, places: 1),
                unit: DisplayFormatter.normalizedUnit("bar"),
                swatchStyle: .solid(Theme.Telemetry.pressure),
                isCompactHeight: isCompactHeight
            )
            
            legendMetricCard(
                category: "PEAK",
                title: "FLOW",
                value: DisplayFormatter.decimal(peakFlow, places: 1),
                unit: DisplayFormatter.normalizedUnit("ml/s"),
                swatchStyle: .solid(Theme.Telemetry.flow),
                isCompactHeight: isCompactHeight
            )
            
            legendMetricCard(
                category: "FINAL",
                title: "WEIGHT",
                value: DisplayFormatter.decimal(shot.finalWeight, places: 1),
                unit: DisplayFormatter.normalizedUnit("g"),
                swatchStyle: .solid(Theme.Telemetry.weight),
                isCompactHeight: isCompactHeight
            )
            
            legendMetricCard(
                category: "FINAL",
                title: "TIME",
                value: DisplayFormatter.shotClock(shot.duration),
                unit: "",
                swatchStyle: .none,
                isCompactHeight: isCompactHeight
            )
        }
    }
    
    private func legendMetricCard(
        category: String,
        title: String,
        value: String,
        unit: String,
        swatchStyle: SwatchStyle,
        isCompactHeight: Bool
    ) -> some View {
        VStack(alignment: .leading, spacing: isCompactHeight ? 2 : 3) {
            Text(category)
                .font(.system(size: 8, weight: .black, design: .monospaced))
                .foregroundStyle(.tertiary)
            
            HStack(spacing: 4) {
                renderSwatch(style: swatchStyle)
                Text(title)
                    .font(.system(size: 9, weight: .black, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            
            HStack(alignment: .lastTextBaseline, spacing: 2) {
                Text(value)
                    .font(.system(size: isCompactHeight ? 15 : 17, weight: .black, design: .monospaced).monospacedDigit())
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                    .foregroundStyle(swatchColor(for: swatchStyle) ?? .white)
                
                if !unit.isEmpty {
                    Text(unit)
                        .font(.system(size: 8, weight: .bold, design: .monospaced))
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(.horizontal, 9)
        .padding(.vertical, isCompactHeight ? 5 : 7)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.Surface.card)
        .clipShape(RoundedRectangle(cornerRadius: Theme.Layout.cardRadius))
        .overlay(
            RoundedRectangle(cornerRadius: Theme.Layout.cardRadius)
                .stroke(Theme.Border.subtle, lineWidth: 1)
        )
    }
    
    // MARK: - Swatch Renderer
    
    private enum SwatchStyle {
        case solid(Color)
        case dotted(Color)
        case none
    }
    
    @ViewBuilder
    private func renderSwatch(style: SwatchStyle) -> some View {
        switch style {
        case .solid(let color):
            RoundedRectangle(cornerRadius: 1)
                .fill(color)
                .frame(width: 10, height: 2.5)
        case .dotted(let color):
            HStack(spacing: 2) {
                Circle().fill(color).frame(width: 2.5, height: 2.5)
                Circle().fill(color).frame(width: 2.5, height: 2.5)
                Circle().fill(color).frame(width: 2.5, height: 2.5)
            }
            .frame(width: 10, height: 2.5)
        case .none:
            EmptyView()
        }
    }
    
    private func swatchColor(for style: SwatchStyle) -> Color? {
        switch style {
        case .solid(let color), .dotted(let color):
            return color
        case .none:
            return nil
        }
    }
    
    // MARK: - Domain Helpers & Forensics
    
    private func triggerReplay(for shot: ShotRecord) {
        if let customHook = onReplayRequested {
            customHook(shot)
        } else {
            shotForReplay = shot
        }
    }
    
    private func calculateTightCeiling(peakPressure: Double, peakFlow: Double) -> Double {
        let maxObserved = max(peakPressure, peakFlow)
        let rawCeiling = maxObserved * 1.08 // Tight 8% headroom
        
        let steps: [Double] = [5.0, 6.0, 7.0, 8.0, 9.0, 10.0, 11.0, 12.0, 14.0]
        for step in steps {
            if rawCeiling <= step { return step }
        }
        return max(14.0, ceil(rawCeiling))
    }
    
    private func extractStageBoundaryTimes(samples: [ShotSample]) -> [Double] {
        guard samples.count > 1 else { return [] }
        var boundaries: [Double] = []
        var lastStage = samples.first?.stageIndex ?? 0
        
        for sample in samples {
            if sample.stageIndex != lastStage {
                boundaries.append(sample.timestamp)
                lastStage = sample.stageIndex
            }
        }
        return boundaries
    }
    
    private func extractExecutedStageNames(for shot: ShotRecord) -> [String] {
        if let stages = shot.profileSnapshot?.stages, !stages.isEmpty {
            return stages.map(\.name)
        }
        return ["Infuse", "Ramp", "Extract", "Decline"]
    }
    
    // MARK: - Deletion & Traversal Actions
    
    private func performDelete(shot: ShotRecord) {
        let remaining = filteredShots.filter { $0.id != shot.id }
        let currentIndex = filteredShots.firstIndex(where: { $0.id == shot.id }) ?? 0
        
        let nextSelectedID: String?
        if remaining.isEmpty {
            nextSelectedID = nil
        } else if currentIndex < remaining.count {
            nextSelectedID = remaining[currentIndex].id
        } else {
            nextSelectedID = remaining.last?.id
        }
        
        do {
            try shotRecordStore.deleteShot(withID: shot.id)
            withAnimation(.easeInOut(duration: 0.2)) {
                selectedShotID = nextSelectedID
            }
        } catch {
            print("Failed to delete shot record \(shot.id): \(error)")
        }
    }
    
    private var canStepBackward: Bool {
        guard let idx = selectedIndex else { return false }
        return idx > 0
    }
    
    private var canStepForward: Bool {
        guard let idx = selectedIndex else { return false }
        return idx < filteredShots.count - 1
    }
    
    private func selectPreviousShot() {
        guard let idx = selectedIndex, canStepBackward else { return }
        selectedShotID = filteredShots[idx - 1].id
    }
    
    private func selectNextShot() {
        guard let idx = selectedIndex, canStepForward else { return }
        selectedShotID = filteredShots[idx + 1].id
    }
    
    private func formattedDate(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        return formatter.string(from: date)
    }
    
    private var emptyStateView: some View {
        VStack(spacing: 12) {
            Spacer()
            Image(systemName: "chart.xyaxis.line")
                .font(.system(size: 40))
                .foregroundStyle(.tertiary)
            Text("No Shot Records Found")
                .font(.headline)
                .foregroundStyle(.secondary)
            if !searchQuery.isEmpty {
                Button("Clear Search") {
                    searchQuery = ""
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
