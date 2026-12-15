import AppKit
import TimerCore

@MainActor
final class StatusItemController {
    private var statusTooltip = ""
    private var statusSignature = ""
    private(set) var item: NSStatusItem?
    private(set) var statusButton: NSButton?

    init(target: AnyObject, action: Selector) {
        if validationMode {
            // A real status item can register Pomo under the tool running the checks.
            statusButton = NSButton(frame: .zero)
        } else {
            let status = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
            status.autosaveName = "PomoStatusItem"
            status.isVisible = true
            item = status
            statusButton = status.button
        }
        statusButton?.title = ""
        statusButton?.imagePosition = .imageOnly
        statusButton?.target = target
        statusButton?.action = action
        statusButton?.sendAction(on: [.leftMouseUp, .rightMouseUp])
        statusButton?.setAccessibilityLabel("Pomo")
    }

    func refresh(_ store: TimerStore) {
        guard let button = statusButton else { return }
        let label = store.badgeLabel
        let active = store.phase == .running || store.phase == .finished
        let tooltip = "Pomo — \(label)\(store.phase == .paused ? " (paused)" : "")"
        if tooltip != statusTooltip {
            statusTooltip = tooltip
            button.toolTip = tooltip
            button.setAccessibilityValue(label)
        }
        let fraction = store.countdown.remainingFraction
        let progress = !store.expanded && active ? Int(fraction * 120) : 0
        let signature = "\(store.expanded ? label : "icon")|\(active)|\(store.contrast)|\(progress)"
        guard signature != statusSignature else { return }
        statusSignature = signature
        // Keep the badge compact and stable; fit unusually long durations inside it.
        let badgeWidth: CGFloat = 50
        let width: CGFloat = store.expanded ? badgeWidth : 24
        let expanded = store.expanded
        let contrast = store.contrast
        let image = NSImage(size: NSSize(width: width, height: 22), flipped: false) { rect in
            let ink = NSColor.black.withAlphaComponent(contrast ? 1 : 0.9)
            if expanded {
                var font = NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .semibold)
                var textSize = (label as NSString).size(withAttributes: [.font: font])
                if textSize.width > badgeWidth - 4 {
                    font = NSFont.monospacedDigitSystemFont(ofSize: 11 * (badgeWidth - 4) / textSize.width, weight: .semibold)
                    textSize = (label as NSString).size(withAttributes: [.font: font])
                }
                let pill = NSBezierPath(roundedRect: rect.insetBy(dx: 1, dy: 3), xRadius: 6, yRadius: 6)
                ink.set()
                if active { pill.fill() }
                else { pill.lineWidth = contrast ? 1.2 : 0.9; pill.stroke() }
                NSGraphicsContext.saveGraphicsState()
                // Cut the digits out of the filled template. macOS supplies the
                // menu bar's actual foreground color in either appearance.
                if active { NSGraphicsContext.current?.cgContext.setBlendMode(.destinationOut) }
                (label as NSString).draw(at: NSPoint(x: (width - textSize.width) / 2, y: (22 - textSize.height) / 2),
                                          withAttributes: [.font: font, .foregroundColor: NSColor.black])
                NSGraphicsContext.restoreGraphicsState()
            } else {
                let circle = NSBezierPath(ovalIn: NSRect(x: 4, y: 3, width: 16, height: 16))
                ink.setStroke(); circle.lineWidth = contrast ? 1.8 : 1.4; circle.stroke()
                if active {
                    let arc = NSBezierPath()
                    arc.move(to: NSPoint(x: 12, y: 11))
                    arc.appendArc(withCenter: NSPoint(x: 12, y: 11), radius: 6, startAngle: 90, endAngle: 90 - CGFloat(fraction * 360), clockwise: true)
                    arc.close(); ink.setFill(); arc.fill()
                } else {
                    let hand = NSBezierPath()
                    hand.move(to: NSPoint(x: 12, y: 17)); hand.line(to: NSPoint(x: 12, y: 11)); hand.line(to: NSPoint(x: 15, y: 9))
                    ink.setStroke(); hand.lineWidth = 1.4; hand.stroke()
                }
            }
            return true
        }
        image.isTemplate = true
        if item?.length != width { item?.length = width }
        button.image = image
    }
}
