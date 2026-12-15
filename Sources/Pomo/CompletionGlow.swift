import SwiftUI

struct CompletionGlow: View {
    let colors: PomoPalette
    let start: Date
    var floatingRadius: CGFloat? = nil
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var body: some View {
        let radius = floatingRadius ?? 10
        Group {
            if reduceMotion {
                RoundedRectangle(cornerRadius: radius + 8, style: floatingRadius == nil ? .circular : .continuous)
                    .strokeBorder(colors.accent.opacity(0.2), lineWidth: 8)
            } else {
                CompletionEffect(kind: .glow(start: start, radius: radius, continuous: floatingRadius != nil,
                                             peak: colors.glowOpacity), color: colors.accent)
            }
        }
        .padding(-8)
        .allowsHitTesting(false)
    }
}
