//
//  ProfileHeroDossierView.swift
//  LeverPilot
//

import SwiftUI
import MeticulousProfile
#if os(macOS)
import AppKit
#endif

public struct ProfileHeroDossierView: View {
    let profile: Profile
    let accentColor: Color
    let dose: Double
    let isOverridden: Bool
    let viewport: ViewportRegime?
    let onSummary: () -> Void
    let onCustomize: () -> Void
    let onArm: () -> Void
    let onStepProfile: (Int) -> Void
    
    public init(
        profile: Profile,
        accentColor: Color,
        dose: Double = 18.0,
        isOverridden: Bool = false,
        viewport: ViewportRegime? = nil,
        onSummary: @escaping () -> Void,
        onCustomize: @escaping () -> Void,
        onArm: @escaping () -> Void,
        onStepProfile: @escaping (Int) -> Void
    ) {
        self.profile = profile
        self.accentColor = accentColor
        self.dose = dose
        self.isOverridden = isOverridden
        self.viewport = viewport
        self.onSummary = onSummary
        self.onCustomize = onCustomize
        self.onArm = onArm
        self.onStepProfile = onStepProfile
    }
    
    public var body: some View {
        GeometryReader { geo in
            let activeViewport = viewport ?? ViewportRegime(size: geo.size)
            let isCompactWidth = activeViewport.isCompactWidth
            let isCompactHeight = activeViewport.isCompactHeight
            let cardPadding = activeViewport.isCompact
                ? Theme.Brew.cardPaddingCompact
                : Theme.Brew.cardPaddingRegular
            
            Group {
                if isCompactWidth {
                    narrowCardLayout(cardSize: geo.size, padding: cardPadding)
                } else if isCompactHeight {
                    compactHeightWideCardLayout(cardSize: geo.size, padding: cardPadding)
                } else {
                    goldStandardCardLayout(cardSize: geo.size, padding: cardPadding)
                }
            }
            .padding(cardPadding)
            .frame(maxWidth: Theme.Brew.cardMaxWidth, maxHeight: .infinity)
            .background(Color.appCard)
            .clipShape(RoundedRectangle(cornerRadius: Theme.Layout.heroRadius))
            .overlay(
                RoundedRectangle(cornerRadius: Theme.Layout.heroRadius)
                    .stroke(Theme.Border.subtle, lineWidth: 1)
            )
            // macOS: Trackpad Active-Touch Horizontal Flick Monitor (No Momentum)
            #if os(macOS)
            .background(
                MacTrackpadMonitorOverlay(onSwipe: onStepProfile)
            )
            #endif
            // iPadOS / iOS: Direct Touch Swipe
            #if !os(macOS)
            .gesture(
                DragGesture(minimumDistance: 25)
                    .onEnded { value in
                        let horizontalDelta = value.translation.width
                        let verticalDelta = value.translation.height
                        
                        if abs(horizontalDelta) > abs(verticalDelta) && abs(horizontalDelta) > 40 {
                            if horizontalDelta < 0 {
                                onStepProfile(1)
                            } else {
                                onStepProfile(-1)
                            }
                        }
                    }
            )
            #endif
        }
        .frame(
            maxWidth: Theme.Brew.cardMaxWidth,
            minHeight: (viewport?.isCompact ?? false) ? 0 : Theme.Brew.cardMinHeightRegular,
            idealHeight: (viewport?.isCompact ?? false) ? nil : Theme.Brew.cardIdealHeightRegular
        )
    }
    
    // MARK: - Layout 1: Gold Standard (IPAD-FULL / MAC-FULL / IPAD-PORTRAIT)
    
    private func goldStandardCardLayout(cardSize: CGSize, padding: CGFloat) -> some View {
        let artworkSize = max(
            Theme.Brew.artworkMinRegular,
            min(Theme.Brew.artworkMaxRegular, cardSize.height - 150.0)
        )
        // Guarantees title/description never crosses into the centered artwork zone
        let leadingTextMaxWidth = max(160.0, ((cardSize.width - artworkSize) / 2.0) - padding - 16.0)
        
        return ZStack {
            // LAYER 1: Interactive Tactile Artwork Jacket (Tap-to-Arm)
            Button(action: onArm) {
                artworkJacket(size: artworkSize)
            }
            .buttonStyle(TactileArtworkButtonStyle(accentColor: accentColor, cornerRadius: 16))
            
            // LAYER 2: Interactive Content (Title Header & Specs Bar)
            VStack {
                HStack(alignment: .top) {
                    titleBlock(
                        titleSize: 26,
                        authorSize: 13,
                        showDescription: true,
                        maxWidth: min(380.0, leadingTextMaxWidth)
                    )
                    Spacer()
                }
                
                Spacer()
                
                HStack(alignment: .bottom, spacing: 12) {
                    specCardsRow(isCompact: false)
                    Spacer()
                    actionRail(isCompact: false)
                }
            }
        }
    }
    
    // MARK: - Layout 2: Compact Height + Wide (iPhone Landscape & Wide-Short Letterbox)
    
    @ViewBuilder
    private func compactHeightWideCardLayout(cardSize: CGSize, padding: CGFloat) -> some View {
        let innerHeight = max(120.0, cardSize.height - (padding * 2))
        let innerWidth = max(320.0, cardSize.width - (padding * 2))
        let maxArtworkByWidth = innerWidth - (Theme.Brew.compactHeightSideReserve * 2.0)
        
        if maxArtworkByWidth >= Theme.Brew.artworkMinCompactHeight {
            let artworkSize = max(
                Theme.Brew.artworkMinCompactHeight,
                min(
                    Theme.Brew.artworkMaxCompactHeight,
                    min(innerHeight - 8.0, maxArtworkByWidth)
                )
            )
            let leadingTextMaxWidth = max(140.0, ((innerWidth - artworkSize) / 2.0) - 12.0)
            
            ZStack {
                // LAYER 1: Dead-center Tactile Artwork Jacket (Tap-to-Arm)
                Button(action: onArm) {
                    artworkJacket(size: artworkSize)
                }
                .buttonStyle(TactileArtworkButtonStyle(accentColor: accentColor, cornerRadius: artworkSize < 115 ? 12 : 16))
                
                // LAYER 2: Symmetric Framing (Title Top-Left, Chips Bottom-Left, Actions Bottom-Right)
                VStack {
                    HStack(alignment: .top) {
                        titleBlock(
                            titleSize: 22,
                            authorSize: 12,
                            showDescription: false,
                            maxWidth: leadingTextMaxWidth
                        )
                        Spacer()
                    }
                    
                    Spacer()
                    
                    HStack(alignment: .bottom, spacing: 10) {
                        specCardsRow(isCompact: true)
                        Spacer()
                        actionRail(isCompact: true)
                    }
                }
            }
        } else {
            // Extreme tight letterbox fallback (600–625pt wide × <500pt tall): stack cleanly with zero collision
            narrowCardLayout(cardSize: cardSize, padding: padding)
        }
    }
    
    // MARK: - Layout 3: Narrow Width (< 600pt — 30–50% iPad Companion)
    
    private func narrowCardLayout(cardSize: CGSize, padding: CGFloat) -> some View {
        let innerWidth = max(220.0, cardSize.width - (padding * 2))
        let innerHeight = max(180.0, cardSize.height - (padding * 2))
        let useStackedFooter = innerWidth < Theme.Brew.narrowCardFooterStackThreshold
        
        let reservedChromeHeight: CGFloat = useStackedFooter ? 175.0 : 125.0
        let artworkSize = max(
            Theme.Brew.artworkMinCompactWidth,
            min(
                Theme.Brew.artworkMaxCompactWidth,
                min(innerWidth * 0.46, innerHeight - reservedChromeHeight)
            )
        )
        
        return VStack(spacing: 10) {
            // Top: Title & Author (Full width, zero collision)
            HStack {
                titleBlock(
                    titleSize: 22,
                    authorSize: 12,
                    showDescription: false,
                    maxWidth: nil
                )
                Spacer(minLength: 0)
            }
            
            Spacer(minLength: 4)
            
            // Middle: Centered Tactile Artwork
            Button(action: onArm) {
                artworkJacket(size: artworkSize)
            }
            .buttonStyle(TactileArtworkButtonStyle(accentColor: accentColor, cornerRadius: 14))
            
            Spacer(minLength: 4)
            
            // Bottom: Chips + Actions (Stacked cleanly below 460pt inner width)
            if useStackedFooter {
                VStack(spacing: 8) {
                    specCardsRow(isCompact: true, equalWidth: true)
                    narrowHorizontalActionRail
                }
            } else {
                HStack(alignment: .bottom, spacing: 10) {
                    specCardsRow(isCompact: true)
                    Spacer(minLength: 4)
                    actionRail(isCompact: true)
                }
            }
        }
    }
    
    // MARK: - Shared Card Components
    
    private func titleBlock(
        titleSize: CGFloat,
        authorSize: CGFloat,
        showDescription: Bool,
        maxWidth: CGFloat?
    ) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(profile.name)
                .font(.system(size: titleSize, weight: .black))
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.72)
            
            Text("by \(profile.author)")
                .font(.system(size: authorSize, weight: .medium))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
            
            if showDescription,
               let description = profile.display?.shortDescription ?? profile.display?.description,
               !description.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Text(description)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                    .frame(maxWidth: maxWidth, alignment: .leading)
            }
        }
        .frame(maxWidth: maxWidth, alignment: .leading)
    }
    
    private func specCardsRow(isCompact: Bool, equalWidth: Bool = false) -> some View {
        HStack(spacing: isCompact ? 6 : 12) {
            specCard(
                icon: "cup.and.saucer.fill",
                title: "Dose",
                val: DisplayFormatter.grams(dose, places: 1),
                isCompact: isCompact,
                equalWidth: equalWidth
            )
            specCard(
                icon: "scalemass.fill",
                title: "Final Weight",
                val: DisplayFormatter.grams(profile.finalWeight, places: 1),
                isCompact: isCompact,
                equalWidth: equalWidth
            )
            specCard(
                icon: "thermometer.medium",
                title: isCompact ? "Temp" : "Temperature",
                val: DisplayFormatter.temperature(profile.temperature),
                isCompact: isCompact,
                equalWidth: equalWidth
            )
        }
    }
    
    private func actionRail(isCompact: Bool) -> some View {
        VStack(alignment: .trailing, spacing: isCompact ? 6 : 8) {
            Button(action: onSummary) {
                HStack(spacing: 6) {
                    Image(systemName: "list.bullet.rectangle")
                    Text("Summary")
                }
                .font(.system(size: 11, weight: .bold))
                .frame(minWidth: isCompact ? 82 : 92, alignment: .leading)
                .padding(.horizontal, isCompact ? 4 : 6)
                .padding(.vertical, isCompact ? 2 : 3)
            }
            .buttonStyle(.bordered)
            .buttonBorderShape(.capsule)
            .tint(.white.opacity(0.85))
            
            Button(action: onCustomize) {
                HStack(spacing: 6) {
                    Image(systemName: "slider.horizontal.3")
                    Text("Configure")
                    
                    if isOverridden {
                        Circle()
                            .fill(Color.white)
                            .frame(width: 5, height: 5)
                            .shadow(color: .white.opacity(0.6), radius: 2)
                    }
                }
                .font(.system(size: 11, weight: .bold))
                .frame(minWidth: isCompact ? 82 : 92, alignment: .leading)
                .padding(.horizontal, isCompact ? 4 : 6)
                .padding(.vertical, isCompact ? 2 : 3)
            }
            .buttonStyle(.bordered)
            .buttonBorderShape(.capsule)
            .tint(.white.opacity(0.85))
        }
    }
    
    private var narrowHorizontalActionRail: some View {
        HStack(spacing: 8) {
            Button(action: onSummary) {
                HStack(spacing: 6) {
                    Image(systemName: "list.bullet.rectangle")
                    Text("Summary")
                }
                .font(.system(size: 11, weight: .bold))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 3)
            }
            .buttonStyle(.bordered)
            .buttonBorderShape(.capsule)
            .tint(.white.opacity(0.85))
            
            Button(action: onCustomize) {
                HStack(spacing: 6) {
                    Image(systemName: "slider.horizontal.3")
                    Text("Configure")
                    
                    if isOverridden {
                        Circle()
                            .fill(Color.white)
                            .frame(width: 5, height: 5)
                            .shadow(color: .white.opacity(0.6), radius: 2)
                    }
                }
                .font(.system(size: 11, weight: .bold))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 3)
            }
            .buttonStyle(.bordered)
            .buttonBorderShape(.capsule)
            .tint(.white.opacity(0.85))
        }
    }
    
    // MARK: - Artwork & Spec Card Builders
    
    @ViewBuilder
    private func artworkJacket(size: CGFloat) -> some View {
        let cornerRadius: CGFloat = size < 115 ? 12 : 16
        
        ZStack {
            if let imagePath = profile.display?.image, !imagePath.isEmpty {
                AsyncImage(url: URL(string: imagePath)) { phase in
                    switch phase {
                    case .success(let img):
                        img.resizable()
                            .aspectRatio(contentMode: .fill)
                            .frame(width: size, height: size)
                            .clipped()
                    default:
                        generativeBackdrop(size: size)
                    }
                }
            } else {
                generativeBackdrop(size: size)
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius))
        .overlay(
            RoundedRectangle(cornerRadius: cornerRadius)
                .strokeBorder(accentColor, lineWidth: size < 115 ? 2.5 : 3)
        )
        .shadow(color: accentColor.opacity(0.18), radius: 12, y: 4)
    }
    
    private func generativeBackdrop(size: CGFloat) -> some View {
        ZStack {
            LinearGradient(
                colors: [accentColor.opacity(0.85), Color(red: 0.1, green: 0.1, blue: 0.14)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            Image(systemName: "cup.and.heat.waves.fill")
                .font(.system(size: max(28, size * 0.3)))
                .foregroundStyle(Color.white.opacity(0.12))
        }
    }
    
    private func specCard(
        icon: String,
        title: String,
        val: String,
        isCompact: Bool,
        equalWidth: Bool = false
    ) -> some View {
        HStack(spacing: isCompact ? 6 : 8) {
            Image(systemName: icon)
                .font(.system(size: isCompact ? 11 : 12, weight: .semibold))
                .foregroundStyle(.white.opacity(0.9))
            
            VStack(alignment: .leading, spacing: 1) {
                Text(title.uppercased())
                    .font(.system(size: isCompact ? 7.5 : 8, weight: .heavy, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Text(val)
                    .font(.system(size: isCompact ? 12 : 13, weight: .bold, design: .monospaced).monospacedDigit())
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
        }
        .padding(.horizontal, isCompact ? 8 : 12)
        .padding(.vertical, isCompact ? 6 : 8)
        .frame(maxWidth: equalWidth ? .infinity : nil, alignment: .leading)
        .background(Theme.Surface.control)
        .clipShape(RoundedRectangle(cornerRadius: Theme.Layout.cardRadius))
    }
}

// MARK: - Tactile Mechanical Press Style for Hero Artwork

private struct TactileArtworkButtonStyle: ButtonStyle {
    let accentColor: Color
    let cornerRadius: CGFloat
    
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.96 : 1.0)
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius)
                    .fill(Color.white.opacity(configuration.isPressed ? 0.12 : 0.0))
            )
            .shadow(
                color: accentColor.opacity(configuration.isPressed ? 0.35 : 0.18),
                radius: configuration.isPressed ? 18 : 12,
                y: configuration.isPressed ? 6 : 4
            )
            .animation(.spring(response: 0.24, dampingFraction: 0.65), value: configuration.isPressed)
    }
}

// MARK: - macOS Precise Trackpad Event Monitor (Strict 1:1 Swipe, No Momentum)

#if os(macOS)
private struct MacTrackpadMonitorOverlay: NSViewRepresentable {
    let onSwipe: (Int) -> Void
    
    func makeNSView(context: Context) -> TrackpadMonitorNSView {
        let view = TrackpadMonitorNSView()
        view.onSwipe = onSwipe
        return view
    }
    
    func updateNSView(_ nsView: TrackpadMonitorNSView, context: Context) {
        nsView.onSwipe = onSwipe
    }
    
    final class TrackpadMonitorNSView: NSView {
        var onSwipe: ((Int) -> Void)?
        private var monitor: Any?
        private var accumulatedDeltaX: CGFloat = 0.0
        private var hasTriggeredInCurrentTouch: Bool = false
        private var lastTriggerTime: Date = .distantPast
        
        private let threshold: CGFloat = 48.0
        private let cooldownDuration: TimeInterval = 0.35
        
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if window != nil {
                setupMonitor()
            } else {
                teardownMonitor()
            }
        }
        
        private func setupMonitor() {
            guard monitor == nil else { return }
            monitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self] event in
                guard let self = self,
                      let window = self.window,
                      event.window == window,
                      event.hasPreciseScrollingDeltas else {
                    return event
                }
                
                guard event.momentumPhase.isEmpty else {
                    return event
                }
                
                let mouseLocation = window.mouseLocationOutsideOfEventStream
                let localPoint = self.convert(mouseLocation, from: nil)
                guard self.bounds.contains(localPoint) else {
                    return event
                }
                
                if event.phase == .began {
                    self.accumulatedDeltaX = 0.0
                    self.hasTriggeredInCurrentTouch = false
                }
                
                let now = Date()
                let isCooledDown = now.timeIntervalSince(self.lastTriggerTime) >= self.cooldownDuration
                
                if !self.hasTriggeredInCurrentTouch && isCooledDown {
                    self.accumulatedDeltaX += event.scrollingDeltaX
                    
                    if abs(self.accumulatedDeltaX) > self.threshold {
                        let direction = self.accumulatedDeltaX < 0 ? 1 : -1
                        self.onSwipe?(direction)
                        
                        self.hasTriggeredInCurrentTouch = true
                        self.lastTriggerTime = now
                    }
                }
                
                if event.phase == .ended || event.phase == .cancelled {
                    self.accumulatedDeltaX = 0.0
                    self.hasTriggeredInCurrentTouch = false
                }
                
                return event
            }
        }
        
        private func teardownMonitor() {
            if let monitor = monitor {
                NSEvent.removeMonitor(monitor)
                self.monitor = nil
            }
        }
        
        deinit {
            teardownMonitor()
        }
    }
}
#endif
