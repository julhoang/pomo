import AppKit
import SwiftUI

enum PomoMotion {
    static let controlSwapDuration = 0.48
    static let panelResizeDuration = 0.26
    static let panelCollapseDuration = 0.16
    static let windowFadeDuration = 0.12
    static let rulerDuration = 0.16
}

private struct DefocusedControl: AnimatableModifier {
    var amount: CGFloat
    var animatableData: CGFloat {
        get { amount }
        set { amount = newValue }
    }
    func body(content: Content) -> some View {
        content
            .blur(radius: amount * 10)
            .opacity(1 - amount)
            .scaleEffect(x: 1 - amount * 0.08, y: 1 - amount * 0.04, anchor: .leading)
    }
}

extension AnyTransition {
    static func popoverSwap(y: CGFloat, delay: Double, reduced: Bool) -> AnyTransition {
        guard !reduced else { return .identity }
        let slide = AnyTransition.offset(y: y).animation(.easeOut(duration: 0.24).delay(delay))
        let fade = AnyTransition.opacity.animation(.easeOut(duration: 0.2).delay(delay))
        return .asymmetric(insertion: slide.combined(with: fade),
                           removal: .offset(y: y).combined(with: .opacity).animation(.easeIn(duration: 0.12)))
    }

    static var defocused: AnyTransition {
        .modifier(active: DefocusedControl(amount: 1), identity: DefocusedControl(amount: 0))
    }
}

struct PomoTextButtonStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.32 : 1)
            .animation(reduceMotion ? nil : .easeOut(duration: configuration.isPressed ? 0.06 : 0.16), value: configuration.isPressed)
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
