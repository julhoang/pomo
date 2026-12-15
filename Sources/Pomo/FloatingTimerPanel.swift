import TimerCore
import AppKit
import SwiftUI

final class FloatingTimerPanel: NSPanel {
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
        guard let timer = (contentView as? NSHostingView<FloatingTimerView>)?.rootView else { return nil }
        let store = timer.store
        let menu = NSMenu()
        func add(_ title: String, to parent: NSMenu, action: @escaping () -> Void) {
            let item = parent.addItem(withTitle: title, action: #selector(performAction(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = action
        }

        let phase = store.phase
        add(phase == .idle ? "Start \(store.time)" : timer.toggleLabel, to: menu) {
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
        add("Show Menu", to: menu, action: timer.showTimer)
        add("Hide Floating Display", to: menu) { store.floating = false }
        return menu
    }

    @objc private func performAction(_ sender: NSMenuItem) {
        (sender.representedObject as? () -> Void)?()
    }
}
