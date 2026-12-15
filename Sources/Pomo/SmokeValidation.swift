import AppKit
import Combine
import SwiftUI
import TimerCore

extension AppDelegate {
    func runSmokeChecks() {
        // Preserve the last completed check if a release-build precondition traps in CI.
        setbuf(stdout, nil)
        runSchedulingChecks()
        CompletionValidation.run()
        UpdateValidation.run()
        let screen = NSRect(x: 0, y: 0, width: 1440, height: 900)
        let visible = NSRect(x: 0, y: 0, width: 1440, height: 876)
        precondition(TimerLayout.panelOrigin(anchor: .zero, screen: screen, visible: visible) == nil)
        precondition(TimerLayout.panelOrigin(anchor: NSRect(x: 0, y: -17, width: 50, height: 22), screen: screen, visible: visible) == nil)
        precondition(TimerLayout.panelOrigin(anchor: NSRect(x: 0, y: 899, width: 50, height: 22), screen: screen, visible: visible) == nil)
        precondition(TimerLayout.panelOrigin(anchor: NSRect(x: 1000, y: 878, width: 50, height: 22), screen: screen, visible: visible) == NSPoint(x: 1000, y: 760))
        precondition(TimerLayout.panelOrigin(anchor: NSRect(x: 1400, y: 878, width: 40, height: 22), screen: screen, visible: visible) == NSPoint(x: 1112, y: 760))
        let otherScreen = NSRect(x: -1440, y: 900, width: 1440, height: 900)
        let otherVisible = NSRect(x: -1440, y: 900, width: 1440, height: 876)
        precondition(TimerLayout.panelOrigin(anchor: NSRect(x: -1000, y: 1778, width: 50, height: 22), screen: otherScreen, visible: otherVisible) == NSPoint(x: -1000, y: 1660))
        func waitForPanel() {
            let timeout = Date().addingTimeInterval(1.3)
            while !coordinator.panelPresented && Date() < timeout {
                RunLoop.main.run(until: Date().addingTimeInterval(0.02))
            }
        }
        let presetDefaults = ValidationDefaults.make("app.pomo.preset-checks")
        defer { presetDefaults.removePersistentDomain(forName: "app.pomo.preset-checks") }
        presetDefaults.set([7, 12, 30], forKey: "presets")
        let migrated = TimerStore(defaults: presetDefaults, restore: false, automaticallyTicks: false)
        precondition(migrated.presets == [7, 12, 30, 45])
        migrated.presets[3] = 60
        precondition(migrated.floatingFontSize == TimerStore.defaultFloatingFontSize)
        migrated.setFloatingFontSize(1)
        precondition(migrated.floatingFontSize == 20)
        migrated.setFloatingFontSize(200)
        precondition(migrated.floatingFontSize == 72)
        migrated.setFloatingFontSize(.nan)
        precondition(migrated.floatingFontSize == TimerStore.defaultFloatingFontSize)
        migrated.setFloatingFontSize(36)
        let reloaded = TimerStore(defaults: presetDefaults, restore: false, automaticallyTicks: false)
        precondition(reloaded.presets == [7, 12, 30, 60])
        precondition(reloaded.floatingFontSize == 36)
        presetDefaults.set(999.0, forKey: "floatingFontSize")
        precondition(TimerStore(defaults: presetDefaults, restore: false, automaticallyTicks: false).floatingFontSize == 72)
        reloaded.volume = 0
        reloaded.preset(reloaded.presets[3])
        precondition(reloaded.phase == .running && reloaded.time == "1:00:00")
        reloaded.prepareForQuit()
        let relaunched = TimerStore(defaults: presetDefaults)
        precondition(relaunched.phase == .idle, "Quitting must clear the running deadline")
        precondition(relaunched.presets == reloaded.presets)
        reloaded.presets = [nil, 12, nil, 60]
        let optionalPresets = TimerStore(defaults: presetDefaults, restore: false, automaticallyTicks: false)
        precondition(optionalPresets.presets == [nil, 12, nil, 60])
        precondition(optionalPresets.enabledPresets == [12, 60])
        optionalPresets.preset(nil)
        precondition(optionalPresets.phase == .idle)
        optionalPresets.presets = [nil, nil, nil, nil]
        let emptyPresets = TimerStore(defaults: presetDefaults, restore: false, automaticallyTicks: false)
        precondition(emptyPresets.presets.count == 4 && emptyPresets.enabledPresets.isEmpty)
        emptyPresets.presets = [nil, nil, nil, 45]
        precondition(emptyPresets.enabledPresets == [45])
        emptyPresets.volume = 0
        emptyPresets.startDuration(90)
        emptyPresets.preset(emptyPresets.enabledPresets[0])
        precondition(emptyPresets.time == "45:00" && emptyPresets.phase == .running)
        precondition(emptyPresets.recentDuration == 90)
        emptyPresets.primary()
        precondition(emptyPresets.phase == .paused)
        emptyPresets.startDuration(emptyPresets.recentDuration)
        precondition(emptyPresets.time == "01:30" && emptyPresets.phase == .running)
        emptyPresets.preset(Int.max)
        precondition(emptyPresets.countdown.duration == Countdown.maximumDuration)
        precondition(TimerStore.normalizedPreset(0) == nil && TimerStore.normalizedPreset(-1) == nil)
        emptyPresets.cancel()
        precondition(store.presets == TimerStore.defaultPresets.map(Optional.some))
        let statusButton = status.statusButton
        precondition(status.item == nil && statusButton?.window == nil && statusButton?.image?.isTemplate == true)
        store.expanded = false; refresh()
        precondition(statusButton?.title == "" && statusButton?.image?.size.width == 24)
        let hiddenSize = floatingPanel.frame.size
        var starts = 0
        let observer = store.objectWillChange.sink { starts += 1 }
        store.startDuration(7201)
        observer.cancel()
        precondition(starts == 1 && store.recentDuration == 7201)
        let deadline = store.countdown.deadline!
        store.tick(at: deadline.addingTimeInterval(-7200)); refresh()
        let icon = statusButton?.image
        store.tick(at: deadline.addingTimeInterval(-7199)); refresh()
        precondition(icon === statusButton?.image && statusButton?.toolTip == "Pomo — 1:59:59")
        precondition(floatingPanel.frame.size == hiddenSize)
        store.cancel()
        store.expanded = true; refresh()
        precondition(statusButton?.image?.isTemplate == true && statusButton?.image?.size.width == 50)
        store.select(600); refresh()
        precondition(statusButton?.accessibilityValue() as? String == "10:00")
        store.select(3600); refresh()
        precondition(statusButton?.accessibilityValue() as? String == "1h 00m")
        store.volume = 0
        store.preset(5); store.primary(); refresh()
        precondition(statusButton?.toolTip == "Pomo — 05:00 (paused)")
        store.cancel(); refresh()
        precondition(statusButton?.toolTip == "Pomo — 05:00")
        store.preset(5)
        precondition(store.phase == .running && store.time == "05:00")
        store.primary()
        precondition(store.phase == .paused)
        store.primary()
        precondition(store.phase == .running)
        store.restart()
        precondition(store.time == "05:00")
        store.cancel()
        precondition(store.phase == .idle)
        store.floating = true; refresh()
        precondition(floatingPanel.isVisible && floatingPanel.contentView != nil)
        guard let floating = floatingPanel,
              let menu = floating.makeMenu(),
              let choices = menu.item(withTitle: "Start Timer")?.submenu else {
            preconditionFailure("Missing floating timer menu")
        }
        precondition(choices.items.prefix(4).map(\.title) == store.enabledPresets.map { "\($0) min" })
        let menuRecent = store.recentDuration
        choices.performActionForItem(at: 0)
        precondition(store.phase == .running && store.countdown.duration == 300)
        let runningMenu = floating.makeMenu()!
        let runningChoices = runningMenu.item(withTitle: "Start Timer")!.submenu!
        let firstPreset = runningChoices.items[0]
        store.tick(at: Date().addingTimeInterval(2))
        refresh()
        precondition(store.countdown.remaining < 299)
        precondition(runningMenu.item(withTitle: "Start Timer")?.submenu?.items.first === firstPreset)
        runningChoices.performActionForItem(at: runningChoices.numberOfItems - 1)
        precondition(store.countdown.duration == menuRecent)
        store.cancel()
        print("PASS floating menu keeps preset items across countdown updates and starts recent")
        let initialSize = floatingPanel.frame.size
        let right = floatingPanel.frame.maxX
        for pointSize in [20.0, 72, TimerStore.defaultFloatingFontSize] {
            store.setFloatingFontSize(pointSize); refresh()
            precondition(floatingPanel.frame.size == TimerLayout.floatingSize(for: store.time, fontSize: pointSize))
            precondition(abs(floatingPanel.frame.maxX - right) < 1)
            if pointSize == 20 { precondition(floatingPanel.frame.height <= initialSize.height) }
            if pointSize == 72 { precondition(floatingPanel.frame.height > initialSize.height) }
        }
        let previousFrame = floatingPanel.frame
        let bounds = floatingPanel.screen!.visibleFrame
        floatingPanel.setFrameOrigin(NSPoint(x: bounds.minX + 8, y: bounds.minY + 8))
        store.setFloatingFontSize(72); refresh()
        precondition(bounds.contains(floatingPanel.frame))
        // AppKit can deliver another move after resizing, restarting the deferred save.
        let saveDeadline = Date().addingTimeInterval(2)
        repeat {
            RunLoop.main.run(until: Date().addingTimeInterval(0.02))
        } while positionSave != nil && Date() < saveDeadline
        if positionSave != nil {
            print("FAIL floating position save still pending after resize: \(floatingPanel.frame)")
            preconditionFailure("Floating position save timed out")
        }
        print("PASS floating position save completed after resize")
        let savedFrame = floatingPanel.frame
        store.setFloatingFontSize(20); refresh()
        floatingPanel.setFrameOrigin(NSPoint(x: bounds.midX, y: bounds.midY))
        restoreFloatingPosition()
        precondition(floatingPanel.frame.maxX == savedFrame.maxX && floatingPanel.frame.maxY == savedFrame.maxY)
        print("PASS restored floating position after changing font size")
        // Quit immediately after a drag, then reopen with a larger display.
        floatingPanel.setFrameOrigin(NSPoint(x: bounds.maxX - floatingPanel.frame.width - 8,
                                             y: bounds.maxY - floatingPanel.frame.height - 8))
        saveFloatingPosition()
        store.setFloatingFontSize(72); refresh()
        floatingPanel.setFrameOrigin(bounds.origin)
        restoreFloatingPosition()
        precondition(floatingPanel.frame.maxX == bounds.maxX - 8 && floatingPanel.frame.maxY == bounds.maxY - 8)
        store.setFloatingFontSize(TimerStore.defaultFloatingFontSize); refresh()
        floatingPanel.setFrame(previousFrame, display: true)
        store.floating = false; refresh()
        precondition(!floatingPanel.isVisible && floatingPanel.contentView == nil)
        print("PASS floating display edge placement and dismissal")
        // Simulate Control Center replacing its proxy after the first stable frame.
        let display = NSScreen.main!
        func statusWindow(at x: CGFloat) -> NSWindow {
            let rect = NSRect(x: x, y: display.frame.maxY - 22, width: 50, height: 22)
            return NSWindow(contentRect: rect, styleMask: .borderless, backing: .buffered, defer: false)
        }
        let first = statusWindow(at: display.visibleFrame.minX + 60)
        let replacement = statusWindow(at: display.visibleFrame.minX + 160)
        first.contentView = statusButton
        coordinator.showLaunchPanel()
        waitForPanel()
        precondition(coordinator.panelPresented && panel.frame.minX == first.frame.minX)
        first.contentView = nil
        replacement.contentView = statusButton
        RunLoop.main.run(until: Date().addingTimeInterval(0.8))
        precondition(panel.frame.minX == replacement.frame.minX && panel.frame.origin == coordinator.statusPanelOrigin)
        hidePanel(animated: false)
        replacement.contentView = nil
        precondition(coordinator.panelPositionTimer == nil)
        print("PASS launch dropdown follows the menu bar icon across status window replacement")
        showPanel()
        precondition(!coordinator.panelPresented)
        hidePanel(animated: false)
        RunLoop.main.run(until: Date().addingTimeInterval(0.1))
        precondition(!coordinator.panelPresented && coordinator.panelPositionTimer == nil && coordinator.globalMonitor == nil)
        showPanel()
        waitForPanel()
        precondition(panel.isVisible && panel.contentView != nil && coordinator.globalMonitor != nil)
        precondition(coordinator.statusPanelOrigin == nil && coordinator.panelPositionTimer != nil)
        panel.setFrameOrigin(NSPoint(x: -50000, y: -50000))
        coordinator.screenChanged()
        RunLoop.main.run(until: Date().addingTimeInterval(2.7))
        precondition(coordinator.panelPositionTimer == nil, "Stop polling when the anchor stays unavailable")
        precondition(NSScreen.screens.contains { $0.visibleFrame.contains(panel.frame) })
        precondition(panel.frame.size == TimerLayout.panelSize)
        precondition(floatingPanel.frame.size == TimerLayout.floatingSize(for: store.time, fontSize: store.floatingFontSize, finished: store.phase == .finished))
        precondition(NSScreen.screens.contains { $0.visibleFrame.contains(panel.frame) })
        PanelResizeValidation.run(panel: panel)
        animatePanelResizeDuringValidation = true
        PanelResizeValidation.run(panel: panel)
        animatePanelResizeDuringValidation = false
        func pressCommand(_ key: String, code: UInt16, shift: Bool = false) -> Bool {
            panel.performKeyEquivalent(with: NSEvent.keyEvent(with: .keyDown, location: .zero,
                modifierFlags: shift ? [.command, .shift] : .command, timestamp: ProcessInfo.processInfo.systemUptime,
                windowNumber: panel.windowNumber, context: nil, characters: key,
                charactersIgnoringModifiers: key, isARepeat: false, keyCode: code)!)
        }
        precondition(panel.firstResponder is NSTextView)
        precondition(pressCommand("1", code: 18))
        precondition(store.phase == .running && store.countdown.duration == 300)
        panel.makeFirstResponder(nil)
        panel.keyDown(with: NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [],
            timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: panel.windowNumber, context: nil,
            characters: "\r", charactersIgnoringModifiers: "\r", isARepeat: true, keyCode: 36)!)
        precondition(store.phase == .running, "Holding Return must not pause a newly started timer")
        store.presets[1] = nil
        RunLoop.main.run(until: Date().addingTimeInterval(0.1))
        precondition(!pressCommand("2", code: 19))
        precondition(pressCommand("4", code: 21))
        precondition(store.countdown.duration == 2700)
        let recent = store.recentDuration
        precondition(pressCommand("r", code: 15))
        precondition(store.countdown.duration == recent)
        precondition(pressCommand("=", code: 24))
        precondition(store.countdown.remaining > recent + 299)
        store.primary()
        precondition(pressCommand("-", code: 27))
        precondition(store.phase == .paused && abs(store.countdown.remaining - recent) < 1)
        precondition(pressCommand("+", code: 24, shift: true))
        precondition(store.phase == .paused && store.countdown.remaining > recent + 299)
        precondition(pressCommand("4", code: 21))
        precondition(store.phase == .running && store.countdown.duration == 2700,
                     "Selecting a preset while paused must replace the paused timer")
        precondition(pressCommand("r", code: 15))
        store.primary()
        precondition(store.phase == .paused)
        precondition(pressCommand("R", code: 15, shift: true))
        precondition(store.phase == .running && store.countdown.remaining == recent)
        precondition(pressCommand("f", code: 3) && store.floating)
        precondition(pressCommand("f", code: 3) && !store.floating)
        precondition(pressCommand("\u{7f}", code: 51) && store.phase == .idle)
        print("PASS panel shortcuts for presets, recent, time adjustments, restart, floating display and cancel")
        store.presets[1] = 10
        hidePanel(animated: false)
        showPanel(); waitForPanel()
        RunLoop.main.run(until: Date().addingTimeInterval(0.2))
        func pressEscape() {
            precondition(coordinator.panelPresented)
            panel.sendEvent(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [],
                timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: panel.windowNumber,
                context: nil, characters: "\u{1b}", charactersIgnoringModifiers: "\u{1b}",
                isARepeat: false, keyCode: 53)!)
            precondition(!coordinator.panelPresented && panel.contentView == nil && coordinator.globalMonitor == nil)
        }
        guard let editor = panel.firstResponder as? NSTextView else { preconditionFailure("Missing field editor") }
        editor.insertText("30s", replacementRange: NSRange(location: NSNotFound, length: 0))
        RunLoop.main.run(until: Date().addingTimeInterval(0.1))
        precondition(editor.string == "30s")
        pressEscape()
        showPanel(); waitForPanel()
        pressEscape()
        store.select(60); store.primary()
        showPanel(); waitForPanel()
        pressEscape()
        precondition(store.phase == .running)
        print("PASS Escape closes empty, editing and running panels without stopping the timer")
        store.floating = true; refresh()
        let floatingRight = floatingPanel.frame.maxX
        store.tick(at: Date().addingTimeInterval(61))
        RunLoop.main.run(until: Date().addingTimeInterval(0.1))
        precondition(store.phase == .finished && !coordinator.panelPresented && !panel.isVisible)
        precondition(floatingPanel.isVisible)
        refresh()
        precondition(floatingPanel.frame.size == TimerLayout.floatingSize(for: store.time, fontSize: store.floatingFontSize, finished: true))
        precondition(abs(floatingPanel.frame.maxX - floatingRight) < 1)
        for pointSize in [20.0, 72, TimerStore.defaultFloatingFontSize] {
            store.setFloatingFontSize(pointSize); refresh()
            precondition(floatingPanel.frame.size == TimerLayout.floatingSize(for: store.time, fontSize: pointSize, finished: true))
        }
        store.primary(); refresh()
        precondition(store.phase == .idle)
        precondition(floatingPanel.frame.size == TimerLayout.floatingSize(for: store.time, fontSize: store.floatingFontSize))
        store.floating = false; refresh()
        store.select(60); store.primary()
        store.tick(at: Date().addingTimeInterval(61))
        RunLoop.main.run(until: Date().addingTimeInterval(0.1))
        precondition(!coordinator.panelPresented && !panel.isVisible, "Expiry must not open a hidden panel, even without the floating display")
        store.cancel()
        store.primary()
        showPanel(); waitForPanel()
        store.tick(at: Date().addingTimeInterval(61))
        RunLoop.main.run(until: Date().addingTimeInterval(0.1))
        precondition(store.phase == .finished && coordinator.panelPresented && panel.isVisible, "Expiry must keep an already-open panel visible")
        store.primary()
        showPreferences()
        precondition(preferencesWindow?.isVisible == true)
        precondition(preferencesWindow?.contentView?.frame.size == TimerLayout.preferencesSize())
        preferencesWindow?.close()
        precondition(preferencesWindow?.contentView == nil)
        showPreferences()
        precondition(preferencesWindow?.contentView?.frame.size == TimerLayout.preferencesSize())
        preferencesWindow?.close()
        hidePanel(animated: false)
        print("PASS app integration: presets, pause/resume, restart/cancel, compact menu bar panel, floating windows, nonintrusive expiry, acknowledgement, preferences")
        UserDefaults.standard.removePersistentDomain(forName: "app.pomo.smoke")
    }

    private func runSchedulingChecks() {
        let suite = "app.pomo.scheduling-checks"
        let defaults = ValidationDefaults.make(suite)
        defer { defaults.removePersistentDomain(forName: suite) }
        var timer: TimerStore? = TimerStore(defaults: defaults, restore: false)
        timer!.volume = 0
        var changes = 0
        let observation = timer!.objectWillChange.sink { changes += 1 }
        defer { observation.cancel() }
        RunLoop.main.run(until: Date().addingTimeInterval(0.25))
        precondition(changes == 0, "Idle timers must not publish periodic updates")
        timer!.preset(5)
        let started = changes
        RunLoop.main.run(until: Date().addingTimeInterval(1.2))
        precondition(changes > started && timer!.countdown.remaining < 300)
        timer!.primary()
        let paused = changes
        RunLoop.main.run(until: Date().addingTimeInterval(1.2))
        precondition(changes == paused, "Paused timers must not publish periodic updates")
        timer!.restart()
        let restarted = changes
        RunLoop.main.run(until: Date().addingTimeInterval(1.2))
        precondition(changes > restarted, "Restart must resume automatic ticks")
        timer!.cancel()
        let cancelled = changes
        RunLoop.main.run(until: Date().addingTimeInterval(1.2))
        precondition(changes == cancelled, "Cancel must stop periodic updates")
        timer!.primary()
        weak var released: TimerStore?
        released = timer
        timer = nil
        precondition(released == nil, "The scheduled timer must not retain its store")

        var saved = Countdown()
        saved.select(60)
        saved.start(at: Date().addingTimeInterval(-59.7))
        defaults.set(try! JSONEncoder().encode(saved), forKey: "countdown")
        let manual = TimerStore(defaults: defaults, automaticallyTicks: false, soundPlaybackEnabled: false)
        precondition(manual.phase == .running)
        let restored = TimerStore(defaults: defaults)
        var completions = 0
        restored.onFinish = { completions += 1 }
        RunLoop.main.run(until: Date().addingTimeInterval(0.6))
        precondition(manual.phase == .running, "Restoring a timer must not force automatic ticks")
        precondition(restored.phase == .finished && completions == 1,
                     "A restored timer must expire at its fractional deadline")
        restored.cancel()
        let sleeping = TimerStore(defaults: defaults, restore: false, automaticallyTicks: false, soundPlaybackEnabled: false)
        sleeping.startDuration(10, at: Date().addingTimeInterval(-60))
        let missedDeadline = sleeping.countdown.deadline
        var alerts = 0
        sleeping.onFinish = { alerts += 1 }
        sleeping.tick()
        sleeping.tick()
        precondition(sleeping.phase == .finished && sleeping.countdown.finishedAt == missedDeadline)
        precondition(alerts == 1 && sleeping.completionStartedAt != nil)
        sleeping.cancel()
        print("PASS simulated wake reconciles missed deadline once")
        print("PASS timer scheduling: idle, running, pause, restart, cancel, release and restored expiry")
    }
}
