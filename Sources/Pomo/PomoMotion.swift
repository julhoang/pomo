import AppKit
import SwiftUI

// The render harness can request the accessible variants without changing macOS settings.
// System accessibility preferences always take precedence.
private enum ReducedPreviewKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    var previewReducedEffects: Bool {
        get { self[ReducedPreviewKey.self] }
        set { self[ReducedPreviewKey.self] = newValue }
    }
    var pomoReduceMotion: Bool { accessibilityReduceMotion || previewReducedEffects }
    var pomoReduceTransparency: Bool { accessibilityReduceTransparency || previewReducedEffects }
}

enum PomoMotion {
    static let floatingResizeDuration = 0.26
    static let panelResizeDuration = 0.26
    static let panelCollapseDuration = 0.16
    static let windowFadeDuration = 0.12
    static let glowPulseCount = 5
    static let glowHalfPeriod = 1.2
}

extension AnyTransition {
    static func popoverSwap(y: CGFloat, delay: Double, reduced: Bool) -> AnyTransition {
        guard !reduced else { return .identity }
        let slide = AnyTransition.offset(y: y).animation(.easeOut(duration: 0.24).delay(delay))
        let fade = AnyTransition.opacity.animation(.easeOut(duration: 0.2).delay(delay))
        return .asymmetric(insertion: slide.combined(with: fade),
                           removal: .offset(y: y).combined(with: .opacity).animation(.easeIn(duration: 0.12)))
    }

    // Fade the field out completely before showing the countdown in the same space.
    static func fieldSwap(reduced: Bool) -> AnyTransition {
        guard !reduced else { return .identity }
        let fadeOut = 0.10
        return .asymmetric(
            insertion: .opacity.animation(.easeOut(duration: PomoMotion.panelResizeDuration - fadeOut).delay(fadeOut)),
            removal: .opacity.animation(.easeIn(duration: fadeOut))
        )
    }
}

struct PressFeedback: ViewModifier {
    let pressed: Bool
    @Environment(\.pomoReduceMotion) private var reduceMotion
    func body(content: Content) -> some View {
        content
            .opacity(pressed ? 0.7 : 1)
            .animation(reduceMotion ? nil : .easeOut(duration: pressed ? 0.06 : 0.16), value: pressed)
    }
}

struct PomoTextButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.modifier(PressFeedback(pressed: configuration.isPressed))
    }
}

struct FrostedPanelBackground: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .popover
        view.blendingMode = .behindWindow
        view.state = .active
        view.isEmphasized = false
        return view
    }
    func updateNSView(_ view: NSVisualEffectView, context: Context) {}
}
