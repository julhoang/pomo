import AppKit
import TimerCore

final class TimerPanel: NSPanel {
    var primaryAction: (() -> Void)?
    var dismissAction: (() -> Void)?

    weak var timerStore: TimerStore?

    // SwiftUI menu shortcuts alone don't reach the panel's active field editor.
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        let flags = event.modifierFlags.intersection([.command, .control, .option, .shift])
        guard flags == .command || flags == [.command, .shift],
              let key = event.charactersIgnoringModifiers?.lowercased(), let store = timerStore else {
            return super.performKeyEquivalent(with: event)
        }
        if key == "r", flags.contains(.shift), store.phase != .idle {
            if !event.isARepeat { store.restart() }
            return true
        }
        if store.phase != .idle && (key == "+" || key == "=" || event.characters == "+") {
            if !event.isARepeat { store.adjust(by: 300) }
            return true
        }
        guard flags == .command else { return super.performKeyEquivalent(with: event) }
        if event.keyCode == 51, store.phase != .idle {
            if !event.isARepeat { store.cancel() }
            return true
        }
        if key == "-", store.phase == .running || store.phase == .paused {
            if !event.isARepeat { store.adjust(by: -300) }
            return true
        }
        if key == "f" {
            if !event.isARepeat { store.floating.toggle() }
            return true
        }
        if key == "r" {
            if !event.isARepeat { store.startDuration(store.recentDuration) }
            return true
        }
        if let slot = Int(key), slot > 0, slot <= store.presets.count,
           let minutes = store.presets[slot - 1] {
            if !event.isARepeat { store.preset(minutes) }
            return true
        }
        return super.performKeyEquivalent(with: event)
    }

    // Handle Escape before the field editor can consume it as a text command.
    override func sendEvent(_ event: NSEvent) {
        if event.type == .keyDown, event.keyCode == 53,
           event.modifierFlags.intersection([.command, .control, .option, .shift]).isEmpty,
           (firstResponder as? NSTextView)?.hasMarkedText() != true {
            dismissAction?()
            return
        }
        super.sendEvent(event)
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
    override func keyDown(with event: NSEvent) {
        if [36, 76].contains(event.keyCode), !(firstResponder is NSTextView) {
            if !event.isARepeat { primaryAction?() }
        } else { super.keyDown(with: event) }
    }
}
