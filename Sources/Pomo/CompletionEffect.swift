import AppKit
import QuartzCore
import SwiftUI

/// Decorative layers only. TimerStore still owns all alarm and dismissal deadlines.
struct CompletionEffect: NSViewRepresentable {
    enum Kind: Equatable {
        case glow(start: Date, radius: CGFloat, continuous: Bool, peak: Double)
        case bar(deadline: Date, duration: TimeInterval)
    }

    let kind: Kind
    let color: Color

    func makeNSView(context: Context) -> EffectView { EffectView() }

    func updateNSView(_ view: EffectView, context: Context) {
        view.configure(kind, color: NSColor(color).cgColor)
    }

    final class EffectView: NSView {
        private let effect = CALayer()
        private var kind: Kind?
        private var color: CGColor?
        private var renderedSize: CGSize = .zero

        override init(frame: NSRect) {
            super.init(frame: frame)
            wantsLayer = true
            effect.anchorPoint = .zero
            layer?.addSublayer(effect)
            NSWorkspace.shared.notificationCenter.addObserver(
                self, selector: #selector(resync), name: NSWorkspace.didWakeNotification, object: nil)
        }

        required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }
        override func hitTest(_ point: NSPoint) -> NSView? { nil }

        func configure(_ kind: Kind, color: CGColor) {
            guard self.kind != kind || self.color != color else { return }
            self.kind = kind
            self.color = color
            resync()
        }

        override func layout() {
            super.layout()
            if bounds.size != renderedSize { resync() }
        }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            resync()
        }

        // Rebuild from wall time after a resize, wake, or reopening. Core Animation
        // advances the presentation layer between these events without a display timer.
        @objc private func resync() {
            effect.removeAllAnimations()
            guard let kind, window != nil, !bounds.isEmpty else { return }
            renderedSize = bounds.size
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            defer { CATransaction.commit() }
            let now = Date()
            let localTime = effect.convertTime(CACurrentMediaTime(), from: nil)
            switch kind {
            case let .glow(start, radius, continuous, peak):
                effect.borderColor = color
                effect.frame = bounds
                effect.cornerRadius = radius + 8
                effect.cornerCurve = continuous ? .continuous : .circular
                effect.borderWidth = 8
                effect.opacity = 0.2
                let steps = PomoMotion.glowPulseCount * 2
                let duration = Double(steps) * PomoMotion.glowHalfPeriod
                guard now.timeIntervalSince(start) < duration else { return }
                let pulse = CAKeyframeAnimation(keyPath: "opacity")
                var levels = [0.0]
                for index in 1...PomoMotion.glowPulseCount {
                    levels.append(peak)
                    levels.append(index == PomoMotion.glowPulseCount ? 0.2 : 0.10)
                }
                pulse.values = levels
                pulse.timingFunctions = Array(repeating: CAMediaTimingFunction(name: .easeInEaseOut), count: steps)
                pulse.beginTime = localTime + start.timeIntervalSince(now)
                pulse.fillMode = .backwards
                pulse.duration = duration
                effect.add(pulse, forKey: "pulse")
            case let .bar(deadline, duration):
                effect.backgroundColor = color
                effect.cornerRadius = bounds.height / 2
                effect.bounds = CGRect(x: 0, y: 0, width: 0, height: bounds.height)
                let remaining = deadline.timeIntervalSince(now)
                guard remaining > 0 else { return }
                let drain = CABasicAnimation(keyPath: "bounds.size.width")
                drain.fromValue = bounds.width * min(1, remaining / duration)
                drain.toValue = 0
                drain.duration = remaining
                drain.timingFunction = CAMediaTimingFunction(name: .linear)
                effect.add(drain, forKey: "drain")
            }
        }
    }
}
