//
//  Theme.swift
//  LeverPilot
//

import SwiftUI
import MeticulousProfile

public enum Theme {
    // MARK: - Surfaces & Backgrounds
    public enum Surface {
        public static let canvas = Color(red: 0.05, green: 0.05, blue: 0.06)
        public static let card = Color(red: 0.08, green: 0.08, blue: 0.10)
        public static let overlay = Color(red: 0.07, green: 0.07, blue: 0.09)
        public static let footer = Color(red: 0.06, green: 0.06, blue: 0.08)
        public static let well = Color.white.opacity(0.04)
        public static let wellSubtle = Color.white.opacity(0.03)
        public static let control = Color.white.opacity(0.06)
        public static let track = Color.white.opacity(0.08)
        public static let selected = Color.white.opacity(0.10)
        public static let pillHighlight = Color.white.opacity(0.12)
    }
    
    // MARK: - Borders & Dividers
    public enum Border {
        public static let subtle = Color.white.opacity(0.08)
        public static let hair = Color.white.opacity(0.06)
        public static let active = Color.white.opacity(0.25)
        public static var glassGradient: LinearGradient {
            LinearGradient(
                colors: [Color.white.opacity(0.14), Color.white.opacity(0.02)],
                startPoint: .top,
                endPoint: .bottom
            )
        }
    }
    
    // MARK: - Telemetry Palette
    public enum Telemetry {
        public static let pressure      = Color(red: 0.13, green: 0.77, blue: 0.51) // Emerald Green (#22C55E)
        public static let flow          = Color(red: 0.06, green: 0.65, blue: 0.91) // Hydro Cyan (#0EA5E9)
        public static let power         = Color(red: 0.98, green: 0.45, blue: 0.09) // Tungsten Amber (#F97316)
        public static let weight        = Color(red: 0.96, green: 0.62, blue: 0.04) // Crema Gold (#F59E0B)
        public static let pullHarder    = Color(red: 0.98, green: 0.68, blue: 0.15)
        public static let easeOff       = Color(red: 0.95, green: 0.40, blue: 0.25)
        public static let warning       = Color(red: 0.98, green: 0.72, blue: 0.20)
        public static let alert         = Color(red: 1.0, green: 0.42, blue: 0.42)
        public static let inactive      = Color(red: 0.65, green: 0.72, blue: 0.85)
        public static let blondingAmber = Color(red: 0.90, green: 0.66, blue: 0.34)
    }
    
    // MARK: - Geometry
    public enum Layout {
        public static let pillRadius: CGFloat = 4
        public static let controlRadius: CGFloat = 6
        public static let cardRadius: CGFloat = 8
        public static let wellRadius: CGFloat = 10
        public static let podRadius: CGFloat = 12
        public static let heroRadius: CGFloat = 18
    }
    
    // MARK: - Responsive Breakpoints & Window Guardrails
    public enum Responsive {
        /// Width below which 2-column layouts collapse & compact headers engage
        public static let compactWidthThreshold: CGFloat = 600
        /// Height below which cockpit screens budget tightly (iPhone Landscape ~340–393pt, short floating windows)
        public static let compactHeightThreshold: CGFloat = 500
        /// Width below which wide search fields hide on Brew to keep top-bar pills clear of •••
        public static let compactSearchWidthThreshold: CGFloat = 820
        /// macOS desktop default window size (matches 11" iPad Full Gold Standard)
        public static let macDefaultWindowSize = CGSize(width: 1180, height: 820)
        /// macOS desktop minimum envelope (prevents crushing views or overhanging Playback's 800×600 sheet)
        public static let macMinWindowSize = CGSize(width: 900, height: 640)
        /// iPadOS floating window minimum envelope (matches comfortable 2-column History floor)
        public static let iPadMinWindowSize = CGSize(width: 720, height: 480)
    }
    
    // MARK: - Brew Console Metrics
    public enum Brew {
        public static let outerHorizontalPaddingRegular: CGFloat = 28
        public static let outerHorizontalPaddingCompact: CGFloat = 14
        public static let cardMaxWidth: CGFloat = 1040
        public static let cardMinHeightRegular: CGFloat = 280
        public static let cardIdealHeightRegular: CGFloat = 380
        public static let cardPaddingRegular: CGFloat = 24
        public static let cardPaddingCompact: CGFloat = 14
        
        public static let artworkMinRegular: CGFloat = 130
        public static let artworkMaxRegular: CGFloat = 220
        public static let artworkMinCompactHeight: CGFloat = 84
        public static let artworkMaxCompactHeight: CGFloat = 160
        public static let artworkMinCompactWidth: CGFloat = 96
        public static let artworkMaxCompactWidth: CGFloat = 170
        
        /// Horizontal clearance needed beside centered artwork for 3 compact spec chips
        public static let compactHeightSideReserve: CGFloat = 242
        
        /// Card inner width below which stat chips and action buttons stack into two rows
        public static let narrowCardFooterStackThreshold: CGFloat = 460
        
        /// Dial scaling for compact-height experiment
        public static let compactHeightDialScale: CGFloat = 0.68
        public static let compactWidthDialScale: CGFloat = 0.85
        public static let defaultCompactHeightDialMode: CompactBrewDialMode = .scaled
    }
    
    // MARK: - History Browser Metrics
    public enum History {
        public static let listMinWidth: CGFloat = 240
        public static let listIdealWidth: CGFloat = 275
        public static let listMaxWidth: CGFloat = 300
        public static let outerHorizontalPaddingRegular: CGFloat = 24
        public static let outerHorizontalPaddingCompact: CGFloat = 14
        public static let detailHorizontalPaddingRegular: CGFloat = 24
        public static let detailHorizontalPaddingCompact: CGFloat = 16
    }
    
    // MARK: - HUD & Replay Metrics
    public enum HUD {
        public static let leftColumnWidth: CGFloat = 280
        public static let floatingDockWidth: CGFloat = 270
        public static let compactBarHeight: CGFloat = 40
        /// Height below which LeftCockpitView tightens when Replay's bottom bar is active (iPhone Landscape)
        public static let compactTelemetryHeightThreshold: CGFloat = 440
    }
    
    // MARK: - Settings Metrics
    public enum Settings {
        public static let twoColumnMinWidth: CGFloat = 700
        public static let compactPaddingWidthThreshold: CGFloat = 840
        public static let headerHorizontalPaddingRegular: CGFloat = 28
        public static let headerHorizontalPaddingCompact: CGFloat = 16
        public static let outerPaddingRegular: CGFloat = 24
        public static let outerPaddingCompact: CGFloat = 16
        public static let cardPaddingRegular: CGFloat = 16
        public static let cardPaddingCompact: CGFloat = 12
        public static let stepperButtonRegular: CGFloat = 36
        public static let stepperButtonCompact: CGFloat = 32
    }
    
    // MARK: - Modal Sheet Metrics
    public enum Sheet {
        public static let macStandardMinSize = CGSize(width: 540, height: 480)
        public static let macStandardIdealSize = CGSize(width: 580, height: 620)
        public static let macHardwareMinSize = CGSize(width: 620, height: 520)
        public static let macHardwareIdealSize = CGSize(width: 640, height: 600)
        
        public static let headerHorizontalPaddingRegular: CGFloat = 24
        public static let headerHorizontalPaddingCompact: CGFloat = 16
        public static let headerVerticalPaddingRegular: CGFloat = 16
        public static let headerVerticalPaddingCompact: CGFloat = 10
        
        public static let footerVerticalPaddingRegular: CGFloat = 14
        public static let footerVerticalPaddingCompact: CGFloat = 10
        
        public static let bodyPaddingRegular: CGFloat = 24
        public static let bodyPaddingCompact: CGFloat = 14
        
        public static let sectionSpacingRegular: CGFloat = 20
        public static let sectionSpacingCompact: CGFloat = 12
        
        public static let stepperButtonRegular: CGFloat = 36
        public static let stepperButtonCompact: CGFloat = 32
        
        public static let hardwareCardMinHeightRegular: CGFloat = 180
        public static let hardwareCardMinHeightCompact: CGFloat = 118
        public static let hardwareTwoColumnMinWidth: CGFloat = 540
    }
}

// MARK: - Available-Space Regime Classifier

public struct ViewportRegime: Sendable, Equatable {
    public let size: CGSize
    
    public init(size: CGSize) {
        self.size = size
    }
    
    public var isCompactWidth: Bool {
        size.width < Theme.Responsive.compactWidthThreshold
    }
    
    public var isCompactHeight: Bool {
        size.height < Theme.Responsive.compactHeightThreshold
    }
    
    public var isCompact: Bool {
        isCompactWidth || isCompactHeight
    }
    
    public var shouldShowConsoleSearch: Bool {
        !isCompact && size.width >= Theme.Responsive.compactSearchWidthThreshold
    }
}

// MARK: - Brew Compact-Height Dial Experiment

public enum CompactBrewDialMode: String, CaseIterable, Sendable {
    case scaled = "scaled"
    case hidden = "hidden"
    
    public var displayName: String {
        switch self {
        case .scaled: return "Compact Dial (Scaled)"
        case .hidden: return "Hidden (Swipe + Tap Art)"
        }
    }
}

// MARK: - Platform Chrome Helpers

extension View {
    /// Shifts top-bar containers horizontally past iPadOS 26+ floating window controls (`•••`)
    /// and reduces available width to fit (`sizeToFit: true`). Zero effect when controls are absent.
    @ViewBuilder
    public func avoidingWindowControls() -> some View {
        if #available(iOS 26.0, macOS 26.0, *) {
            self.containerCornerOffset(.horizontal, sizeToFit: true)
        } else {
            self
        }
    }
    
    /// Applies minimum/ideal modal sheet dimensions strictly on macOS so desktop sheets keep
    /// generous framing while iOS/iPadOS sheets conform cleanly to the system modal frame.
    @ViewBuilder
    public func macSheetMinFrame(
        minWidth: CGFloat,
        minHeight: CGFloat,
        idealWidth: CGFloat? = nil,
        idealHeight: CGFloat? = nil
    ) -> some View {
        #if os(macOS)
        self.frame(
            minWidth: minWidth,
            idealWidth: idealWidth,
            minHeight: minHeight,
            idealHeight: idealHeight
        )
        #else
        self
        #endif
    }
}

// MARK: - Global Ergonomic Extensions
extension Color {
    public static let appCanvas = Theme.Surface.canvas
    public static let appCard = Theme.Surface.card
    public static let appOverlay = Theme.Surface.overlay
    public static let appFooter = Theme.Surface.footer
    public static let appBorderSubtle = Theme.Border.subtle
    
    public static let telemetryPressure = Theme.Telemetry.pressure
    public static let telemetryFlow = Theme.Telemetry.flow
    public static let telemetryWeight = Theme.Telemetry.weight
    public static let telemetryPower = Theme.Telemetry.power
    public static let telemetryWarning = Theme.Telemetry.warning
    public static let telemetryAlert = Theme.Telemetry.alert
    public static let blondingAmber = Theme.Telemetry.blondingAmber
}

// MARK: - Domain SensorKey Binding
extension SensorKey {
    public var themeColor: Color {
        switch self {
        case .pressure: return Theme.Telemetry.pressure
        case .flow:     return Theme.Telemetry.flow
        case .power:    return Theme.Telemetry.power
        case .weight:   return Theme.Telemetry.weight
        case .time:     return Theme.Telemetry.inactive
        default:        return .secondary
        }
    }
}

extension StageType {
    public var themeColor: Color {
        switch self {
        case .pressure:
            return Theme.Telemetry.pressure
        case .flow:
            return Theme.Telemetry.flow
        case .power:
            return Theme.Telemetry.power // your warm orange token
        @unknown default:
            return Theme.Telemetry.flow
        }
    }
}
