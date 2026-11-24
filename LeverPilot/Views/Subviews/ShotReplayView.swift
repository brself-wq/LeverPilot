//
//  ShotReplayView.swift
//  LeverPilot
//

import SwiftUI
import MeticulousProfile

/// Full cockpit avionics replay overlay for reviewing a past shot log against BaristaHUDView.
public struct ShotReplayView: View {
    let shot: ShotRecord
    let onDismiss: () -> Void
    
    @State private var controller = ShotPlaybackController()
    
    public init(shot: ShotRecord, onDismiss: @escaping () -> Void) {
        self.shot = shot
        self.onDismiss = onDismiss
    }
    
    public var body: some View {
        GeometryReader { proxy in
            let viewport = ViewportRegime(size: proxy.size)
            let useCompactBar = viewport.isCompactHeight
            let useCompactTelemetry = useCompactBar && proxy.size.height < Theme.HUD.compactTelemetryHeightThreshold
            
            Group {
                if useCompactBar {
                    ZStack {
                        Color.appFooter
                            .ignoresSafeArea()
                        
                        VStack(spacing: 6) {
                            hudView(isCompactTelemetry: useCompactTelemetry)
                            
                            ShotPlaybackView(
                                scenario: shot,
                                controller: controller,
                                isCompactBar: true
                            )
                            .padding(.horizontal, 12)
                            .padding(.bottom, 6)
                        }
                    }
                } else {
                    ZStack(alignment: .bottomLeading) {
                        Color.appCanvas
                            .ignoresSafeArea()
                        
                        hudView(isCompactTelemetry: false)
                        
                        // Static Transport Plate docked flush below LeftCockpitView
                        ShotPlaybackView(
                            scenario: shot,
                            controller: controller,
                            isCompactBar: false
                        )
                        .padding(.leading, 12)
                        .padding(.bottom, 12)
                    }
                }
            }
            .overlay(alignment: .topTrailing) {
                Button(action: {
                    controller.stop()
                    onDismiss()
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
        }
        .onAppear {
            controller.load(scenario: shot)
        }
        .onDisappear {
            controller.stop()
        }
    }
    
    private func hudView(isCompactTelemetry: Bool) -> some View {
        BaristaHUDView(
            frame: controller.guidanceFrame,
            planCurve: controller.planCurve,
            actualHistory: controller.actualHistory,
            exitTriggerItems: controller.exitTriggerItems,
            stagePills: controller.stagePills,
            domainLabel: controller.domainLabel,
            finalWeightTarget: controller.resolvedTargetWeight,
            nominalDuration: controller.nominalDuration,
            windowSpan: StageDynamicsChartView.slidingWindowSpan,
            isAlarmActive: controller.guidanceFrame.isAlarmActive,
            elapsedTime: controller.currentTimestamp,
            stageTime: max(0.0, controller.currentTimestamp - controller.stageBaseline.startTime),
            actualWeight: controller.currentSample?.weight ?? 0.0,
            approachProgress: controller.approachProgress,
            isCompactTelemetry: isCompactTelemetry
        )
    }
}
