//
//  ShotPlaybackView.swift
//  LeverPilot
//

import SwiftUI
import MeticulousProfile

public struct ShotPlaybackView: View {
    let scenario: ShotRecord
    @Bindable var controller: ShotPlaybackController
    let isCompactBar: Bool
    
    public init(
        scenario: ShotRecord,
        controller: ShotPlaybackController,
        isCompactBar: Bool = false
    ) {
        self.scenario = scenario
        self.controller = controller
        self.isCompactBar = isCompactBar
    }
    
    public var body: some View {
        if isCompactBar {
            compactTransportBar
        } else {
            pinnedTransportPlate
        }
    }
    
    // MARK: - Compact Height Single-Row Bar (iPhone Landscape & 720×480 iPad)
    
    private var compactTransportBar: some View {
        HStack(spacing: 10) {
            transportButtons
            
            if scenario.samples.count > 1 {
                scrubberSlider
            } else {
                Spacer()
            }
            
            speedTogglePill
        }
        .padding(.horizontal, 10)
        .frame(height: Theme.HUD.compactBarHeight)
        .frame(maxWidth: .infinity)
        .background(Theme.Surface.overlay)
        .clipShape(RoundedRectangle(cornerRadius: Theme.Layout.cardRadius))
        .overlay(
            RoundedRectangle(cornerRadius: Theme.Layout.cardRadius)
                .strokeBorder(Theme.Border.glassGradient, lineWidth: 1)
        )
    }
    
    // MARK: - Static Pinned Transport Plate (IPAD-FULL / MAC-FULL / MAC-MIN)
    
    private var pinnedTransportPlate: some View {
        VStack(spacing: 8) {
            if scenario.samples.count > 1 {
                scrubberSlider
                    .padding(.horizontal, 10)
            }
            
            HStack(spacing: 8) {
                transportButtons
                Spacer()
                speedTogglePill
            }
            .padding(.horizontal, 10)
        }
        .padding(.vertical, 8)
        .frame(width: Theme.HUD.leftColumnWidth)
        .background(Theme.Surface.overlay)
        .clipShape(RoundedRectangle(cornerRadius: Theme.Layout.podRadius))
        .overlay(
            RoundedRectangle(cornerRadius: Theme.Layout.podRadius)
                .strokeBorder(Theme.Border.glassGradient, lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.45), radius: 8, y: 2)
    }
    
    // MARK: - Shared Transport Controls
    
    private var scrubberSlider: some View {
        Slider(
            value: Binding(
                get: { Double(controller.currentSampleIndex) },
                set: { controller.seek(to: Int($0)) }
            ),
            in: 0...Double(max(1, scenario.samples.count - 1)),
            step: 1.0
        )
        .tint(Theme.Telemetry.flow)
        .frame(height: 18)
        .clipped() // Prevents AppKit NSSlider from querying window rects outside its bounds
    }
    
    private var transportButtons: some View {
        HStack(spacing: 8) {
            // Reset
            Button(action: { controller.reset() }) {
                Image(systemName: "backward.end.fill")
                    .font(.system(size: 9, weight: .bold))
                    .frame(width: 24, height: 24)
                    .background(Theme.Surface.control)
                    .clipShape(Circle())
            }
            .buttonStyle(.plain)
            
            // Step Back (-0.1s)
            Button(action: { controller.stepBackward() }) {
                Image(systemName: "backward.frame.fill")
                    .font(.system(size: 9, weight: .bold))
                    .frame(width: 24, height: 24)
                    .background(Theme.Surface.control)
                    .clipShape(Circle())
            }
            .buttonStyle(.plain)
            .disabled(!controller.canStepBackward)
            .opacity(controller.canStepBackward ? 1.0 : 0.35)
            
            // Play / Pause
            Button(action: { controller.togglePlayback() }) {
                Image(systemName: controller.isPlaying ? "pause.fill" : "play.fill")
                    .font(.system(size: 11, weight: .black))
                    .foregroundStyle(.white)
                    .frame(width: 28, height: 28)
                    .background(controller.isPlaying ? Theme.Telemetry.power : Theme.Telemetry.flow)
                    .clipShape(Circle())
                    .shadow(color: (controller.isPlaying ? Theme.Telemetry.power : Theme.Telemetry.flow).opacity(0.35), radius: 4, y: 1)
            }
            .buttonStyle(.plain)
            
            // Step Forward (+0.1s)
            Button(action: { controller.stepForward() }) {
                Image(systemName: "forward.frame.fill")
                    .font(.system(size: 9, weight: .bold))
                    .frame(width: 24, height: 24)
                    .background(Theme.Surface.control)
                    .clipShape(Circle())
            }
            .buttonStyle(.plain)
            .disabled(!controller.canStepForward)
            .opacity(controller.canStepForward ? 1.0 : 0.35)
        }
    }
    
    private var speedTogglePill: some View {
        Button(action: { controller.cycleSpeed() }) {
            Text(controller.speedLabel)
                .font(.system(size: 8, weight: .black, design: .monospaced))
                .foregroundStyle(controller.playbackSpeedMultiplier != 1.0 ? Theme.Telemetry.flow : Color.white.opacity(0.85))
                .padding(.horizontal, 6)
                .frame(height: 20)
                .background(Theme.Surface.control)
                .clipShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}
