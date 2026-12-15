import AppKit
import Combine
import SwiftUI
import QuartzCore
import TimerCore

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private lazy var benchmarkSuite = "io.github.julhoang.pomo.benchmark." + UUID().uuidString
    lazy var store: TimerStore = {
        if benchmarking {
            return TimerStore(defaults: ValidationDefaults.make(benchmarkSuite), soundPlaybackEnabled: false)
        }
        if CommandLine.arguments.contains("--smoke") {
            let defaults = ValidationDefaults.make("app.pomo.smoke")
            return TimerStore(defaults: defaults, restore: false, automaticallyTicks: false)
        }
        return TimerStore()
    }()
    var animatePanelResizeDuringValidation = false
    private var normalLaunch = false
    private var refreshPending = false
    private(set) var positionSave: MainRunLoopTimer?
    private var floatingPresented = false
    private var visibilityVersions: [ObjectIdentifier: Int] = [:]
    private var appDefaults: UserDefaults {
        if benchmarking { return UserDefaults(suiteName: benchmarkSuite)! }
        return CommandLine.arguments.contains("--smoke") ? UserDefaults(suiteName: "app.pomo.smoke")! : .standard
    }
    private(set) var status: StatusItemController!
    private(set) var coordinator: PanelCoordinator!
    private(set) var panel: TimerPanel!
    private(set) var floatingPanel: FloatingTimerPanel!
    private lazy var shortcut = GlobalShortcut(defaults: appDefaults)
    private(set) var preferencesWindow: NSWindow?
    private var subscription: AnyCancellable?
    private var localMonitor: Any?

    func applicationDidFinishLaunching(_ notification: Notification) {
        if let index = CommandLine.arguments.firstIndex(of: "--render") {
            guard CommandLine.arguments.count > index + 1 else {
                fputs("Usage: Pomo --render DIRECTORY\n", stderr)
                exit(2)
            }
            VisualValidation.render(to: CommandLine.arguments[index + 1])
            NSApp.terminate(nil)
            return
        }
        normalLaunch = true
        NSApp.setActivationPolicy(.accessory)
        if !validationMode { UpdateChecker.shared.start() }
        status = StatusItemController(target: self, action: #selector(togglePanel))
        panel = TimerPanel(contentRect: NSRect(origin: .zero, size: TimerLayout.panelSize),
                           styleMask: [.borderless], backing: .buffered, defer: false)
        configurePanel(panel)
        coordinator = PanelCoordinator(panel: panel, statusButton: status.statusButton) { [weak self] visible, animated in
            guard let self else { return }
            self.setVisibility(self.panel, visible: visible, animated: animated)
        }
        panel.timerStore = store
        panel.dismissAction = { [weak self] in self?.hidePanel() }
        panel.primaryAction = { [weak self] in
            guard let self, self.store.phase != .idle else { return }
            self.store.primary()
        }
        panel.level = .popUpMenu
        panel.contentView = nil

        floatingPanel = FloatingTimerPanel(contentRect: NSRect(origin: .zero, size: TimerLayout.floatingSize(for: store.time, fontSize: store.floatingFontSize, finished: store.phase == .finished)),
                                styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        floatingPanel.timerStore = store
        floatingPanel.showTimer = { [weak self] in self?.showPanel() }
        configurePanel(floatingPanel)
        floatingPanel.level = .floating
        floatingPanel.isMovableByWindowBackground = true
        floatingPanel.delegate = self
        floatingPanel.contentView = nil
        restoreFloatingPosition()

        store.onAutoStop = { [weak self] in self?.hidePanel() }
        subscription = store.objectWillChange.sink { [weak self] _ in
            guard let self, !self.refreshPending else { return }
            self.refreshPending = true
            DispatchQueue.main.async { [weak self] in
                self?.refreshPending = false
                self?.refresh()
            }
        }
        if !validationMode { shortcut.enable { [weak self] in self?.showPanel() } }
        localMonitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .keyDown]) { [weak self] event in
            guard let self else { return event }
            if event.type == .keyDown, self.shortcut.recording, self.preferencesWindow?.isKeyWindow == true {
                self.shortcut.record(event)
                return nil
            }
            if event.type == .keyDown,
               event.modifierFlags.intersection([.command, .control, .option, .shift]) == .command {
                if event.charactersIgnoringModifiers == "," { self.showPreferences(); return nil }
                if event.charactersIgnoringModifiers == "q" { NSApp.terminate(nil); return nil }
            }
            if event.type != .keyDown, let window = event.window,
               window == self.floatingPanel || window == self.preferencesWindow { self.hidePanel() }
            return event
        }
        NotificationCenter.default.addObserver(self, selector: #selector(screenChanged), name: NSApplication.didChangeScreenParametersNotification, object: nil)
        DistributedNotificationCenter.default().addObserver(self, selector: #selector(revealTimer), name: .showPomo, object: nil)
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(didWake), name: NSWorkspace.didWakeNotification, object: nil)
        refresh()
        if benchmarking {
            TimerBenchmark.run(store)
            NSApp.terminate(nil)
            return
        }
        if CommandLine.arguments.contains("--smoke") {
            runSmokeChecks()
            NSApp.terminate(nil)
            return
        }
        DispatchQueue.main.async { [weak self] in self?.coordinator.showLaunchPanel() }
        store.handleRestoredCompletion()
    }

    private func configurePanel(_ window: NSPanel) {
        window.backgroundColor = .clear
        window.isOpaque = false
        window.hasShadow = true
        window.hidesOnDeactivate = false
        window.isReleasedWhenClosed = false
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        window.animationBehavior = .none
    }

    @objc private func togglePanel() {
        if NSApp.currentEvent?.type == .rightMouseUp {
            let menu = NSMenu()
            menu.addItem(withTitle: "Show Timer", action: #selector(showPanel), keyEquivalent: "").target = self
            menu.addItem(withTitle: store.floating ? "Hide Floating Display" : "Show Floating Display", action: #selector(toggleFloating), keyEquivalent: "").target = self
            menu.addItem(.separator())
            menu.addItem(withTitle: "Settings", action: #selector(showPreferences), keyEquivalent: ",").target = self
            menu.addItem(withTitle: "Quit Pomo", action: #selector(quit), keyEquivalent: "q").target = self
            if let button = status.statusButton { menu.popUp(positioning: nil, at: NSPoint(x: 0, y: button.bounds.minY), in: button) }
        } else if coordinator.isOpenOrPending { hidePanel() }
        else { showPanel() }
    }

    @objc func showPanel() { coordinator?.showPanel() }
    func hidePanel(animated: Bool = true) { coordinator.hidePanel(animated: animated) }

    private func setVisibility(_ window: NSWindow, visible: Bool, animated: Bool = true) {
        let key = ObjectIdentifier(window)
        let version = (visibilityVersions[key] ?? 0) + 1
        visibilityVersions[key] = version
        let animate = animated && !CommandLine.arguments.contains("--smoke")
            && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        if visible {
            // Reopening during the fade must discard the previous field editor and draft.
            if window === panel && window.isVisible { window.contentView = nil }
            installContentIfNeeded(for: window)
            if !window.isVisible { window.alphaValue = animate ? 0 : 1 }
            window.orderFrontRegardless()
        }
        guard animate else {
            window.alphaValue = 1
            if !visible { window.orderOut(nil); window.contentView = nil }
            return
        }
        NSAnimationContext.runAnimationGroup { context in
            context.duration = PomoMotion.windowFadeDuration
            context.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            window.animator().alphaValue = visible ? 1 : 0
        } completionHandler: { [weak self, weak window] in
            Task { @MainActor in
                guard let self, let window, self.visibilityVersions[key] == version else { return }
                if !visible { window.orderOut(nil); window.alphaValue = 1; window.contentView = nil }
            }
        }
    }

    private func installContentIfNeeded(for window: NSWindow) {
        // Hidden hosting views still observe the store. Create them on demand
        // and release them after dismissal to avoid background SwiftUI work.
        guard window.contentView == nil else { return }
        if window === panel {
            window.contentView = TimerPanelHostingView(rootView: TimerPanelView(store: store, preferences: { [weak self] in
                self?.showPreferences()
            }, resize: { [weak self] size in
                self?.resizePanel(to: size)
            }))
        } else if window === floatingPanel {
            let host = NSHostingView(rootView: FloatingTimerView(store: store, showTimer: { [weak self] in
                self?.showPanel()
            }))
            // AppKit owns resizing so SwiftUI cannot move the anchored corner.
            host.sizingOptions = []
            window.contentView = host
        }
    }

    private func resizePanel(to size: CGSize) {
        guard panel.frame.size != size else { return }
        var frame = panel.frame
        frame.origin.y += frame.height - size.height
        frame.size = size
        let animate = coordinator.panelPresented && (animatePanelResizeDuringValidation ||
            (!CommandLine.arguments.contains("--smoke") && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion))
        if animate {
            NSAnimationContext.runAnimationGroup { context in
                let expanding = size.height > panel.frame.height
                context.duration = expanding ? PomoMotion.panelResizeDuration : PomoMotion.panelCollapseDuration
                context.timingFunction = expanding ? CAMediaTimingFunction(controlPoints: 0.2, 0.8, 0.2, 1)
                                                   : CAMediaTimingFunction(name: .easeInEaseOut)
                panel.animator().setFrame(frame, display: true)
            }
        } else {
            panel.setFrame(frame, display: true)
        }
    }

    @objc func showPreferences() {
        hidePanel()
        if preferencesWindow == nil {
            let window = NSWindow(contentRect: NSRect(origin: .zero, size: TimerLayout.preferencesSize()),
                                  styleMask: [.titled, .closable, .fullSizeContentView], backing: .buffered, defer: false)
            window.title = "Pomo Settings"
            window.titleVisibility = .hidden
            window.titlebarAppearsTransparent = true
            window.backgroundColor = .clear
            window.isOpaque = false
            window.isReleasedWhenClosed = false
            window.standardWindowButton(.miniaturizeButton)?.isEnabled = false
            window.standardWindowButton(.zoomButton)?.isEnabled = false
            window.delegate = self
            window.contentView = nil
            window.center()
            preferencesWindow = window
        }
        if preferencesWindow?.contentView == nil {
            preferencesWindow?.contentView = NSHostingView(rootView: PreferencesView(store: store, shortcut: shortcut))
        }
        store.loginEnabled = ServiceLogin.isEnabled
        NSApp.activate(ignoringOtherApps: true)
        preferencesWindow?.makeKeyAndOrderFront(nil)
    }

    @objc private func toggleFloating() { store.floating.toggle() }
    @objc private func quit() { NSApp.terminate(nil) }
    @objc private func revealTimer() { showPanel() }
    @objc private func didWake() { store.tick(); refresh() }
    @objc private func screenChanged() { constrainFloating(); coordinator.screenChanged() }

    func refresh() {
        status.refresh(store)
        if store.floating { resizeFloatingPanel() }
        if store.floating != floatingPresented {
            floatingPresented = store.floating
            setVisibility(floatingPanel, visible: floatingPresented)
        }
        if let preferencesWindow, let contentView = preferencesWindow.contentView {
            let size = TimerLayout.preferencesSize(hasLoginError: store.loginError != nil)
            if contentView.frame.size != size { preferencesWindow.setContentSize(size) }
        }
    }

    private func resizeFloatingPanel() {
        let floatingSize = TimerLayout.floatingSize(for: store.time, fontSize: store.floatingFontSize, finished: store.phase == .finished)
        if floatingPanel.frame.size != floatingSize {
            // Keep the top-right corner anchored as the Stop control expands.
            var frame = floatingPanel.frame
            frame.origin.x += frame.width - floatingSize.width
            frame.origin.y += frame.height - floatingSize.height
            frame.size = floatingSize
            frame = constrainedFloatingFrame(frame)
            if floatingPanel.isVisible && !CommandLine.arguments.contains("--smoke")
                && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
                NSAnimationContext.runAnimationGroup { context in
                    context.duration = PomoMotion.floatingResizeDuration
                    context.timingFunction = CAMediaTimingFunction(controlPoints: 0.2, 0.8, 0.2, 1)
                    floatingPanel.animator().setFrame(frame, display: true)
                }
            } else {
                floatingPanel.setFrame(frame, display: true)
            }
        }
    }

    func restoreFloatingPosition() {
        if let offset = appDefaults.string(forKey: "floatingTopRightOffset"),
           let screen = NSScreen.screens.first(where: {
               ($0.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber) ==
                   (appDefaults.object(forKey: "floatingScreen") as? NSNumber)
           }) ?? NSScreen.main {
            let gap = NSPointFromString(offset)
            let visible = screen.visibleFrame
            floatingPanel.setFrameOrigin(NSPoint(x: visible.maxX - gap.x - floatingPanel.frame.width,
                                                 y: visible.maxY - gap.y - floatingPanel.frame.height))
        } else if let position = appDefaults.string(forKey: "floatingOrigin") {
            floatingPanel.setFrameOrigin(NSPointFromString(position))
        } else if let screen = NSScreen.main {
            floatingPanel.setFrameOrigin(NSPoint(x: screen.visibleFrame.maxX - floatingPanel.frame.width - 8,
                                                 y: screen.visibleFrame.maxY - floatingPanel.frame.height - 8))
        }
        constrainFloating()
    }

    private func constrainFloating() {
        guard let floatingPanel else { return }
        let frame = constrainedFloatingFrame(floatingPanel.frame)
        if frame != floatingPanel.frame { floatingPanel.setFrameOrigin(frame.origin) }
    }

    private func constrainedFloatingFrame(_ target: NSRect) -> NSRect {
        // Pick the screen before expanding so overlap can't pull us onto a neighbour.
        guard let visible = (floatingPanel.screen ?? NSScreen.main)?.visibleFrame else { return target }
        var frame = target
        frame.origin.x = max(visible.minX + 8, min(frame.minX, visible.maxX - frame.width - 8))
        frame.origin.y = max(visible.minY + 8, min(frame.minY, visible.maxY - frame.height - 8))
        return frame
    }

    func windowDidMove(_ notification: Notification) {
        guard notification.object as? NSWindow === floatingPanel else { return }
        positionSave = MainRunLoopTimer(fire: Date().addingTimeInterval(0.25)) { [weak self] in
            self?.saveFloatingPosition()
        }
    }

    func saveFloatingPosition() {
        positionSave = nil
        guard let screen = floatingPanel.screen ?? NSScreen.main else { return }
        let frame = floatingPanel.frame
        let gap = NSPoint(x: screen.visibleFrame.maxX - frame.maxX,
                          y: screen.visibleFrame.maxY - frame.maxY)
        appDefaults.set(screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")], forKey: "floatingScreen")
        appDefaults.set(NSStringFromPoint(gap), forKey: "floatingTopRightOffset")
    }

    func windowWillClose(_ notification: Notification) {
        if notification.object as? NSWindow === preferencesWindow {
            preferencesWindow?.contentView = nil
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        guard normalLaunch else { return }
        coordinator.hidePanel(animated: false)
        saveFloatingPosition()
        store.prepareForQuit()
        if let localMonitor { NSEvent.removeMonitor(localMonitor) }
        if benchmarking { appDefaults.removePersistentDomain(forName: benchmarkSuite) }
        if CommandLine.arguments.contains("--smoke") { appDefaults.removePersistentDomain(forName: "app.pomo.smoke") }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showPanel()
        return false
    }
}

// Keep ServiceManagement imports separate from view code.
import ServiceManagement
private enum ServiceLogin {
    static var isEnabled: Bool { SMAppService.mainApp.status == .enabled }
}
