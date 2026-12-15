import Foundation

/// Layout for the compact menu bar panel.
enum TimerLayout {
    static let panelCornerRadius: CGFloat = 16
    static let panelSize = panelSize(expanded: false)
    static func panelSize(expanded: Bool) -> CGSize {
        CGSize(width: 320, height: expanded ? 130 : 108)
    }
    static let preferencesWidth: CGFloat = 360
    static func preferencesSize(hasLoginError: Bool = false) -> CGSize {
        CGSize(width: preferencesWidth, height: 640)
    }

    static func fallbackOrigin(visible: CGRect, size: CGSize) -> CGPoint {
        CGPoint(x: visible.maxX - size.width - 8, y: visible.maxY - size.height - 8)
    }

    /// Ignore the placeholder frames AppKit supplies before Control Center
    /// has placed a status item, including nonzero frames off the screen.
    static func panelOrigin(anchor: CGRect, screen: CGRect, visible: CGRect, size: CGSize = panelSize) -> CGPoint? {
        let menuBarHeight = max(44, screen.maxY - visible.maxY)
        guard anchor.width > 0, anchor.height > 0,
              anchor.minX >= screen.minX - 1, anchor.maxX <= screen.maxX + 1,
              anchor.minY >= screen.maxY - menuBarHeight,
              anchor.maxY <= screen.maxY + 1 else { return nil }
        let inset: CGFloat = 8
        return CGPoint(x: min(max(anchor.minX, visible.minX + inset), visible.maxX - size.width - inset),
                       y: min(anchor.minY - size.height - inset, visible.maxY - size.height - inset))
    }

    static let floatingInset: CGFloat = 8
    @MainActor
    static func floatingSize(for time: String, fontSize: Double = TimerStore.defaultFloatingFontSize, finished: Bool = false) -> CGSize {
        let metrics = FloatingTimerMetrics(fontSize: fontSize)
        let digits = PopoverTypography.countdownWidth(time, fontSize: metrics.fontSize)
        let controls = finished ? metrics.gap + metrics.stopWidth + metrics.trailingPadding : metrics.sidePadding
        return CGSize(width: ceil(digits + metrics.sidePadding + controls + floatingInset * 2),
                      height: ceil(metrics.height + floatingInset * 2))
    }
}

/// Shared measurements keep the native window and SwiftUI contents in sync.
struct FloatingTimerMetrics {
    let fontSize: CGFloat
    init(fontSize: Double) { self.fontSize = CGFloat(fontSize) }
    private var scale: CGFloat { fontSize / 40 }
    var height: CGFloat { max(44, 64 * scale) }
    var sidePadding: CGFloat { max(12, 24 * scale) }
    var trailingPadding: CGFloat { max(4, 8 * scale) }
    var gap: CGFloat { max(8, 16 * scale) }
    var cornerRadius: CGFloat { max(12, 22 * scale) }
    var stopWidth: CGFloat { max(84, 112 * scale) }
    var stopHeight: CGFloat { height - trailingPadding * 2 }
    var stopFontSize: CGFloat { max(12, 16 * scale) }
    var stopCornerRadius: CGFloat { max(8, 14 * scale) }
    var stopIconSize: CGFloat { max(8, 12 * scale) }
    var stopIconGap: CGFloat { max(6, 8 * scale) }
    var progressInset: CGFloat { stopWidth * 22 / 112 }
}
