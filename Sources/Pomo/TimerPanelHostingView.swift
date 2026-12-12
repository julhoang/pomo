import AppKit
import QuartzCore
import SwiftUI

/// AppKit owns the panel bounds and chrome; SwiftUI lays out only its contents.
final class TimerPanelHostingView<Content: View>: NSHostingView<Content> {
    required init(rootView: Content) {
        super.init(rootView: rootView)
        sizingOptions = []
        wantsLayer = true
        layer?.cornerRadius = TimerLayout.panelCornerRadius
        layer?.cornerCurve = .continuous
        layer?.masksToBounds = true
        layer?.borderWidth = 1
        updateBorder()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        updateBorder()
    }

    private func updateBorder() {
        let dark = effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer?.borderColor = NSColor.white.withAlphaComponent(dark ? 0.14 : 0.55).cgColor
        CATransaction.commit()
    }
}
