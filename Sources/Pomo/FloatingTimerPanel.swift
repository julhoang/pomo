import TimerCore
import AppKit

extension Countdown.Phase {
    var floatingActionLabel: String {
        switch self {
        case .idle: return "Start timer"
        case .running: return "Pause timer"
        case .paused: return "Resume timer"
        case .finished: return "Stop"
        }
    }
}

final class FloatingTimerPanel: NSPanel {
    weak var timerStore: TimerStore?
    var showTimer: (() -> Void)?


    override func sendEvent(_ event: NSEvent) {
        let controlClick = event.type == .leftMouseDown && event.modifierFlags.contains(.control)
        if event.type == .rightMouseDown || controlClick,
           let view = contentView, let menu = makeMenu() {
            NSMenu.popUpContextMenu(menu, with: event, for: view)
            return
        }
        super.sendEvent(event)
    }

    // Snapshot the menu once per click. SwiftUI redraws the digits on every tick,
    // but AppKit must keep the same submenu and highlighted item while tracking.
    func makeMenu() -> NSMenu? {
        guard let store = timerStore, let showTimer else { return nil }
        let menu = NSMenu()
        func add(_ title: String, to parent: NSMenu, action: @escaping () -> Void) {
            let item = parent.addItem(withTitle: title, action: #selector(performAction(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = action
        }

        let phase = store.phase
        add(phase == .idle ? "Start \(store.time)" : phase.floatingActionLabel, to: menu) {
            if store.phase == phase { store.primary() }
        }
        add("Restart", to: menu) { store.restart() }
        menu.addItem(.separator())

        let choices = NSMenu(title: "Start Timer")
        menu.addItem(withTitle: choices.title, action: nil, keyEquivalent: "").submenu = choices
        for minutes in store.enabledPresets {
            add("\(minutes) min", to: choices) { store.preset(minutes) }
        }
        if choices.numberOfItems > 0 { choices.addItem(.separator()) }
        let recent = store.recentDuration
        add("Recent (\(DurationText.compact(recent)))", to: choices) { store.startDuration(recent) }

        menu.addItem(.separator())
        add("Show Menu", to: menu, action: showTimer)
        add("Hide Floating Display", to: menu) { store.floating = false }
        return menu
    }

    @objc private func performAction(_ sender: NSMenuItem) {
        (sender.representedObject as? () -> Void)?()
    }
}
