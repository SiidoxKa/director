import SwiftUI
import UIKit

// One place for touch feedback so every screen feels the same. Generators
// are prepared lazily and reused; calls are cheap and safe on the main actor.
@MainActor
enum Haptics {
    private static let light = UIImpactFeedbackGenerator(style: .light)
    private static let medium = UIImpactFeedbackGenerator(style: .medium)
    private static let rigid = UIImpactFeedbackGenerator(style: .rigid)
    private static let soft = UIImpactFeedbackGenerator(style: .soft)
    private static let selectionGenerator = UISelectionFeedbackGenerator()
    private static let notice = UINotificationFeedbackGenerator()

    // Opening a tool, card or sheet.
    static func tap() { light.impactOccurred() }
    // Pressing down on a card or button.
    static func press() { soft.impactOccurred(intensity: 0.6) }
    // Stepping through values: lenses, hours, days, ratings, pickers.
    static func selection() { selectionGenerator.selectionChanged() }
    // The shutter.
    static func shutter() { rigid.impactOccurred() }
    // A value locked into place, such as a toggle or a snapped focal length.
    static func lock() { medium.impactOccurred(intensity: 0.8) }
    static func success() { notice.notificationOccurred(.success) }
    static func warning() { notice.notificationOccurred(.warning) }
    static func error() { notice.notificationOccurred(.error) }
}

// Cards and large buttons sink slightly and tick when pressed, then spring back.
struct PressableStyle: ButtonStyle {
    var scale: CGFloat = 0.97
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? scale : 1)
            .brightness(configuration.isPressed ? -0.03 : 0)
            .animation(.spring(response: 0.28, dampingFraction: 0.7), value: configuration.isPressed)
            .onChange(of: configuration.isPressed) { _, pressed in
                if pressed { Haptics.press() }
            }
    }
}

// Content rises and fades in on first appearance, staggered by index.
private struct Entrance: ViewModifier {
    let index: Int
    @State private var shown = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    func body(content: Content) -> some View {
        content
            .opacity(shown ? 1 : 0)
            .offset(y: shown || reduceMotion ? 0 : 18)
            .scaleEffect(shown || reduceMotion ? 1 : 0.98)
            .onAppear {
                guard !shown else { return }
                withAnimation(.spring(response: 0.55, dampingFraction: 0.82).delay(Double(index) * 0.06)) {
                    shown = true
                }
            }
    }
}

extension View {
    func entrance(_ index: Int = 0) -> some View { modifier(Entrance(index: index)) }
    func pressable(_ scale: CGFloat = 0.97) -> some View { buttonStyle(PressableStyle(scale: scale)) }
}

// A brief white flash over the viewfinder when a frame is captured.
struct ShutterFlash: View {
    let trigger: Int
    @State private var opacity = 0.0
    var body: some View {
        Color.white.opacity(opacity).ignoresSafeArea().allowsHitTesting(false)
            .onChange(of: trigger) { _, _ in
                opacity = 0.85
                withAnimation(.easeOut(duration: 0.35)) { opacity = 0 }
            }
            .accessibilityHidden(true)
    }
}
