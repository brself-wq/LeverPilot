//
//  RotaryEncoderDeck.swift
//  LeverPilot
//

import SwiftUI

public struct RotaryEncoderDeck: View {
    let knobAngle: Double
    let accentColor: Color
    let isDisabled: Bool
    let scale: CGFloat
    
    let onTurnLeft: () -> Void
    let onTurnRight: () -> Void
    let onPushCenter: () -> Void
    let onDragKnob: (Double) -> Void
    
    public init(
        knobAngle: Double,
        accentColor: Color,
        isDisabled: Bool = false,
        scale: CGFloat = 1.0,
        onTurnLeft: @escaping () -> Void,
        onTurnRight: @escaping () -> Void,
        onPushCenter: @escaping () -> Void,
        onDragKnob: @escaping (Double) -> Void
    ) {
        self.knobAngle = knobAngle
        self.accentColor = accentColor
        self.isDisabled = isDisabled
        self.scale = scale
        self.onTurnLeft = onTurnLeft
        self.onTurnRight = onTurnRight
        self.onPushCenter = onPushCenter
        self.onDragKnob = onDragKnob
    }
    
    private var dialDiameter: CGFloat { 104 * scale }
    private var chevronSize: CGFloat { max(32, 40 * scale) }
    private var innerRingDiameter: CGFloat { 52 * scale }
    private var centerButtonDiameter: CGFloat { 60 * scale }
    private var stackSpacing: CGFloat { max(18, 36 * scale) }
    
    public var body: some View {
        HStack(spacing: stackSpacing) {
            // Step Left
            Button(action: onTurnLeft) {
                Image(systemName: "chevron.left")
                    .font(.system(size: max(11, 14 * scale), weight: .black))
                    .frame(width: chevronSize, height: chevronSize)
                    .background(Color.white.opacity(0.05))
                    .clipShape(Circle())
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .foregroundStyle(.secondary)
            .disabled(isDisabled)
            
            // Physical Rotary Dial
            ZStack {
                // Outer Knurled Ring
                Circle()
                    .strokeBorder(Color.white.opacity(0.12), lineWidth: max(2, 3 * scale))
                    .background(
                        Circle().fill(Color(red: 0.12, green: 0.12, blue: 0.14))
                    )
                    .frame(width: dialDiameter, height: dialDiameter)
                
                // 12 Bezel Detents
                ForEach(0..<12, id: \.self) { tick in
                    Rectangle()
                        .fill(Color.white.opacity(0.25))
                        .frame(width: max(1.5, 2 * scale), height: max(4, 6 * scale))
                        .offset(y: -46 * scale)
                        .rotationEffect(.degrees(Double(tick) * 30))
                }
                
                // Rotating Notch Position Indicator
                Circle()
                    .fill(Color.white.opacity(0.85))
                    .frame(width: max(5, 7 * scale), height: max(5, 7 * scale))
                    .offset(y: -38 * scale)
                    .rotationEffect(.degrees(knobAngle))
                
                // Pure Hardware Center Push Button (Neutral / High Contrast)
                Button(action: onPushCenter) {
                    ZStack {
                        Circle()
                            .fill(Color.white.opacity(0.08))
                        Circle()
                            .stroke(Color.white.opacity(0.25), lineWidth: max(1, 1.5 * scale))
                            .frame(width: innerRingDiameter, height: innerRingDiameter)
                        Image(systemName: "power")
                            .font(.system(size: max(13, 18 * scale), weight: .black))
                            .foregroundStyle(isDisabled ? Color.secondary : Color.white)
                    }
                    .frame(width: centerButtonDiameter, height: centerButtonDiameter)
                    .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .disabled(isDisabled)
            }
            .gesture(
                DragGesture()
                    .onChanged { val in
                        onDragKnob(val.translation.width)
                    }
                    .onEnded { _ in
                        onDragKnob(0)
                    }
            )
            
            // Step Right
            Button(action: onTurnRight) {
                Image(systemName: "chevron.right")
                    .font(.system(size: max(11, 14 * scale), weight: .black))
                    .frame(width: chevronSize, height: chevronSize)
                    .background(Color.white.opacity(0.05))
                    .clipShape(Circle())
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .foregroundStyle(.secondary)
            .disabled(isDisabled)
        }
    }
}
