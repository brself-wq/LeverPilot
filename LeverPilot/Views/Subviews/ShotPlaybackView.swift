//
//  ShotPlaybackView.swift
//  LeverPilot
//

import SwiftUI
import MeticulousProfile

public struct ShotPlaybackView: View {
    let scenario: ShotRecord
    @Bindable var controller: ShotPlaybackController
    
    // MARK: - Drag State
    @State private var dragOffset: CGSize = .zero
    @State private var accumulatedOffset: CGSize = .zero
    
    public init(scenario: ShotRecord, controller: ShotPlaybackController) {
        self.scenario = scenario
        self.controller = controller
    }
    
    private var sanitizedOffset: CGSize {
        // Enforce integer pixel boundaries to eliminate subpixel rounding errors in AppKit
        let rawX = accumulatedOffset.width + dragOffset.width
        let rawY = accumulatedOffset.height + dragOffset.height
        return CGSize(
            width: max(0.0, rawX.rounded()),
            height: min(0.0, rawY.rounded()) // Stays on glass, floats upwards into open space
        )
    }
    
    public var body: some View {
        VStack(spacing: 5) {
            // MARK: - Dedicated Drag Bar (Only Handle Initiates Drag)
            HStack {
                Spacer()
                Capsule()
                    .fill(Color.white.opacity(0.40))
                    .frame(width: 30, height: 4)
                Spacer()
            }
            .frame(height: 16)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 1)
                    .onChanged { value in
                        let w = value.translation.width
                        let h = value.translation.height
                        if w.isFinite && h.isFinite {
                            dragOffset = value.translation
                        }
                    }
                    .onEnded { value in
                        let w = value.translation.width
                        let h = value.translation.height
                        if w.isFinite && h.isFinite {
                            accumulatedOffset.width = max(0.0, accumulatedOffset.width + w)
                            accumulatedOffset.height = min(0.0, accumulatedOffset.height + h)
                        }
                        dragOffset = .zero
                    }
            )
            
            // MARK: - Row 1: Scrubber Slider
            if scenario.samples.count > 1 {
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
                .padding(.horizontal, 8)
                .clipped() // Prevents AppKit NSSlider from querying window rects outside its bounds
            }
            
            // MARK: - Row 2: Transport Controls Deck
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
                
                Spacer()
                
                // Speed Toggle Pill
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
            .padding(.horizontal, 8)
            .padding(.bottom, 6)
        }
        .frame(width: 270) // Sits easily inside the left column width
        .background(Theme.Surface.overlay)
        .clipShape(RoundedRectangle(cornerRadius: Theme.Layout.cardRadius))
        .overlay(
            RoundedRectangle(cornerRadius: Theme.Layout.cardRadius)
                .strokeBorder(Theme.Border.glassGradient, lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.55), radius: 8, y: 2)
        .offset(sanitizedOffset)
    }
}
