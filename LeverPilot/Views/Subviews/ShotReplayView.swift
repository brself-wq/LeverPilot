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
        ZStack(alignment: .bottom) {
            Color.appCanvas
                .ignoresSafeArea()
            
            // Cockpit HUD Projections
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
                approachProgress: controller.approachProgress
            )
            
            // Floating Transport Dock
            ShotPlaybackView(scenario: shot, controller: controller)
                .frame(maxWidth: 540)
                .padding(.horizontal, 24)
                .padding(.bottom, 20)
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
        .onAppear {
            controller.load(scenario: shot)
        }
        .onDisappear {
            controller.stop()
        }
    }
}
