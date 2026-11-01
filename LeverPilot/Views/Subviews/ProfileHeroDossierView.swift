//
//  ProfileHeroDossierView.swift
//  LeverPilot
//

import SwiftUI
import MeticulousProfile

public struct ProfileHeroDossierView: View {
    let profile: Profile
    let accentColor: Color
    let dose: Double
    let isOverridden: Bool
    let onSummary: () -> Void
    let onCustomize: () -> Void
    let onArm: () -> Void
    let onStepProfile: (Int) -> Void
    
    public init(
        profile: Profile,
        accentColor: Color,
        dose: Double = 18.0,
        isOverridden: Bool = false,
        onSummary: @escaping () -> Void,
        onCustomize: @escaping () -> Void,
        onArm: @escaping () -> Void,
        onStepProfile: @escaping (Int) -> Void
    ) {
        self.profile = profile
        self.accentColor = accentColor
        self.dose = dose
        self.isOverridden = isOverridden
        self.onSummary = onSummary
        self.onCustomize = onCustomize
        self.onArm = onArm
        self.onStepProfile = onStepProfile
    }
    
    public var body: some View {
        GeometryReader { geo in
            let artworkSize = max(130.0, min(220.0, geo.size.height - 150.0))
            
            ZStack {
                // LAYER 1: Interactive Tactile Artwork Jacket (Tap-to-Arm)
                Button(action: onArm) {
                    artworkJacket(size: artworkSize)
                }
                .buttonStyle(TactileArtworkButtonStyle(accentColor: accentColor, cornerRadius: 16))
                
                // LAYER 2: Interactive Content (Title Header & Specs Bar)
                VStack {
                    HStack(alignment: .top) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(profile.name)
                                .font(.system(size: 26, weight: .black))
                                .foregroundStyle(.white)
                                .lineLimit(1)
                            
                            Text("by \(profile.author)")
                                .font(.system(size: 13, weight: .medium))
                                .foregroundStyle(.secondary)
                            
                            if let description = profile.display?.shortDescription ?? profile.display?.description,
                               !description.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                                Text(description)
                                    .font(.system(size: 11))
                                    .foregroundStyle(.secondary)
                                    .lineLimit(2)
                                    .frame(maxWidth: 380, alignment: .leading)
                            }
                        }
                        
                        Spacer()
                    }
                    
                    Spacer()
                    
                    // Bottom: Specs (Left) & Vertically Stacked Action Rail (Right)
                    HStack(alignment: .bottom, spacing: 12) {
                        specCard(icon: "cup.and.saucer.fill", title: "Dose", val: String(format: "%.1fg", dose))
                        specCard(icon: "scalemass.fill", title: "Final Weight", val: String(format: "%.1fg", profile.finalWeight))
                        specCard(icon: "thermometer.medium", title: "Temperature", val: String(format: "%.0f°C", profile.temperature))
                        
                        Spacer()
                        
                        // Vertically Stacked Action Rail
                        actionRail
                    }
                }
            }
            .padding(24)
            .frame(maxWidth: 1040, maxHeight: .infinity)
            .background(Color.appCard)
            .cornerRadius(18)
            .overlay(
                RoundedRectangle(cornerRadius: 18)
                    .stroke(Color.white.opacity(0.08), lineWidth: 1)
            )
            #if !os(macOS)
            // Touch Swipe Pagination (iPadOS only)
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
        .frame(maxWidth: 1040, minHeight: 280, idealHeight: 380)
    }
    
    // MARK: - Vertically Stacked Right Action Rail
    
    private var actionRail: some View {
        VStack(alignment: .trailing, spacing: 6) {
            // 1. Summary Button (Inspection)
            Button(action: onSummary) {
                HStack(spacing: 6) {
                    Image(systemName: "list.bullet.rectangle")
                        .font(.system(size: 11, weight: .semibold))
                    Text("Summary")
                        .font(.system(size: 11, weight: .bold))
                }
                .frame(minWidth: 106, alignment: .leading)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .contentShape(Rectangle())
            }
            .buttonStyle(ActionRailButtonStyle())
            .foregroundStyle(.white.opacity(0.85))
            
            // 2. Configure Button (Tuning / Overrides)
            Button(action: onCustomize) {
                HStack(spacing: 6) {
                    Image(systemName: "slider.horizontal.3")
                        .font(.system(size: 11, weight: .semibold))
                    Text("Configure")
                        .font(.system(size: 11, weight: .bold))
                    
                    if isOverridden {
                        Circle()
                            .fill(Color.white)
                            .frame(width: 5, height: 5)
                            .shadow(color: .white.opacity(0.6), radius: 2)
                    }
                }
                .frame(minWidth: 106, alignment: .leading)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .contentShape(Rectangle())
            }
            .buttonStyle(ActionRailButtonStyle())
            .foregroundStyle(.white.opacity(0.85))
        }
    }
    
    // MARK: - Subviews & Styling
    
    @ViewBuilder
    private func artworkJacket(size: CGFloat) -> some View {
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
                        generativeBackdrop
                    }
                }
            } else {
                generativeBackdrop
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .overlay(
            RoundedRectangle(cornerRadius: 16)
                .strokeBorder(accentColor, lineWidth: 3)
        )
        .shadow(color: accentColor.opacity(0.18), radius: 12, y: 4)
    }
    
    private var generativeBackdrop: some View {
        ZStack {
            LinearGradient(
                colors: [accentColor.opacity(0.85), Color(red: 0.1, green: 0.1, blue: 0.14)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            Image(systemName: "cup.and.heat.waves.fill")
                .font(.system(size: 50))
                .foregroundStyle(Color.white.opacity(0.12))
        }
    }
    
    private func specCard(icon: String, title: String, val: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: icon)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.white.opacity(0.9))
            
            VStack(alignment: .leading, spacing: 1) {
                Text(title.uppercased())
                    .font(.system(size: 8, weight: .heavy, design: .monospaced))
                    .foregroundStyle(.secondary)
                Text(val)
                    .font(.system(size: 13, weight: .bold, design: .monospaced))
                    .foregroundStyle(.white)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(Color.white.opacity(0.06))
        .cornerRadius(8)
    }
}

// MARK: - Button Styles

private struct ActionRailButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(configuration.isPressed ? Color.white.opacity(0.12) : Color.white.opacity(0.05))
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .strokeBorder(Color.white.opacity(configuration.isPressed ? 0.20 : 0.10), lineWidth: 1)
            )
    }
}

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
