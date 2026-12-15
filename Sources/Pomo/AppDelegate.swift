import AppKit
import Combine
import SwiftUI
import QuartzCore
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

final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private lazy var benchmarkSuite = "io.github.julhoang.pomo.benchmark." + UUID().uuidString
    lazy var store: TimerStore = {
        if benchmarking {
            return TimerStore(defaults: ValidationDefaults.make(benchmarkSuite), soundPlaybackEnabled: false)
        }
        if CommandLine.arguments.contains("--smoke") {
            let defaults = ValidationDefaults.make("app.pomo.smoke")
            return TimerStore(defaults: defaults, restore: false)
        }
        return TimerStore()
    }()
    private var animatePanelResizeDuringValidation = false
    private var normalLaunch = false
    private var refreshPending = false
    private var positionSave: Timer?
    private var statusTooltip = ""
    private var statusSignature = ""
    private var panelPresented = false
    private var launchTrackingDeadline: Date?
    private let anchorNotifications = [NSWindow.didMoveNotification, NSWindow.didResizeNotification, NSWindow.didChangeScreenNotification]
    private var panelPositionTimer: Timer?
    private var panelPresentationDeadline: Date?
    private var previousPanelOrigin: NSPoint?
    private var floatingPresented = false
    private var visibilityVersions: [ObjectIdentifier: Int] = [:]
    private var appDefaults: UserDefaults {
        if benchmarking { return UserDefaults(suiteName: benchmarkSuite)! }
        return CommandLine.arguments.contains("--smoke") ? UserDefaults(suiteName: "app.pomo.smoke")! : .standard
    }
    private var item: NSStatusItem?
    private var statusButton: NSButton?
    private var panel: TimerPanel!
    private var floatingPanel: NSPanel!
    private lazy var shortcut = GlobalShortcut(defaults: appDefaults)
    private var preferencesWindow: NSWindow?
    private var subscription: AnyCancellable?
    private var globalMonitor: Any?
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
        if validationMode {
            // A real status item can register Pomo under the tool running the checks.
            statusButton = NSButton(frame: .zero)
        } else {
            UpdateChecker.shared.start()
            let status = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
            status.autosaveName = "PomoStatusItem"
            status.isVisible = true
            item = status
            statusButton = status.button
        }
        statusButton?.title = ""
        statusButton?.imagePosition = .imageOnly
        statusButton?.target = self
        statusButton?.action = #selector(togglePanel)
        statusButton?.sendAction(on: [.leftMouseUp, .rightMouseUp])
        statusButton?.setAccessibilityLabel("Pomo")

        panel = TimerPanel(contentRect: NSRect(origin: .zero, size: TimerLayout.panelSize),
                           styleMask: [.borderless], backing: .buffered, defer: false)
        configurePanel(panel)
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
        DispatchQueue.main.async { [weak self] in self?.showLaunchPanel() }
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
            if let button = statusButton { menu.popUp(positioning: nil, at: NSPoint(x: 0, y: button.bounds.minY), in: button) }
        } else if panelPresented || panelPresentationDeadline != nil { hidePanel() }
        else { showPanel() }
    }

    private func showLaunchPanel() {
        guard !panelPresented, panelPositionTimer == nil else { return }
        // A replacement status window can appear without notifying the old one.
        launchTrackingDeadline = Date().addingTimeInterval(2)
        showPanel()
    }

    @objc func showPanel() {
        guard panel != nil else { return }
        if panelPresented {
            updatePanelPosition()
            NSApp.activate(ignoringOtherApps: true)
            panel.makeKeyAndOrderFront(nil)
            return
        }
        if panelPositionTimer == nil {
            globalMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
                guard let self, !self.panel.frame.contains(NSEvent.mouseLocation) else { return }
                self.hidePanel()
            }
            panelPresentationDeadline = Date().addingTimeInterval(1)
            previousPanelOrigin = nil
            let timer = Timer(timeInterval: 0.05, repeats: true) { [weak self] _ in
                self?.updatePanelPosition()
            }
            panelPositionTimer = timer
            RunLoop.main.add(timer, forMode: .common)
        }
        updatePanelPosition()
    }

    private var statusPanelOrigin: NSPoint? {
        guard let button = statusButton, let window = button.window else { return nil }
        let anchor = window.convertToScreen(button.convert(button.bounds, to: nil))
        // Use geometry rather than the proxy window's screen, which can still
        // point at the wrong display while the status item is being placed.
        return NSScreen.screens.compactMap {
            TimerLayout.panelOrigin(anchor: anchor, screen: $0.frame, visible: $0.visibleFrame, size: panel.frame.size)
        }.first
    }

    private func updatePanelPosition() {
        let origin = statusPanelOrigin ?? (validationMode ? fallbackPanelOrigin : nil)
        if panelPresented {
            if let origin {
                if Date() >= (launchTrackingDeadline ?? .distantPast) {
                    panelPositionTimer?.invalidate()
                    panelPositionTimer = nil
                }
                if panel.frame.origin != origin { panel.setFrameOrigin(origin) }
            }
            return
        }
        guard let deadline = panelPresentationDeadline else { return }
        // Wait for two matching samples so first launch doesn't show the panel
        // at the fallback corner while Control Center lays out the menu bar.
        if let origin, previousPanelOrigin == origin {
            presentPanel(at: origin)
        } else if Date() >= deadline {
            presentPanel(at: origin ?? fallbackPanelOrigin, awaitingAnchor: origin == nil)
        }
        previousPanelOrigin = origin
    }

    private var fallbackPanelOrigin: NSPoint {
        let pointerScreen = NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? NSScreen.main
        let fallback = pointerScreen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        return TimerLayout.fallbackOrigin(visible: fallback, size: panel.frame.size)
    }

    @objc private func anchorMoved(_ notification: Notification) {
        guard panelPresented, let window = notification.object as? NSWindow,
              window === statusButton?.window else { return }
        updatePanelPosition()
    }

    private func presentPanel(at origin: NSPoint, awaitingAnchor: Bool = false) {
        panelPresentationDeadline = nil
        panelPositionTimer?.invalidate()
        panelPositionTimer = nil
        // Control Center can replace the button's proxy window across displays.
        for name in anchorNotifications {
            NotificationCenter.default.addObserver(self, selector: #selector(anchorMoved(_:)), name: name, object: nil)
        }
        if awaitingAnchor || launchTrackingDeadline != nil {
            let timer = Timer(timeInterval: 0.5, repeats: true) { [weak self] _ in self?.updatePanelPosition() }
            timer.tolerance = 0.1
            panelPositionTimer = timer
            RunLoop.main.add(timer, forMode: .common)
        }
        panel.setFrameOrigin(origin)
        panelPresented = true
        setVisibility(panel, visible: true)
        NSApp.activate(ignoringOtherApps: true)
        panel.makeKeyAndOrderFront(nil)
        statusButton?.highlight(true)
    }

    private func hidePanel(animated: Bool = true) {
        launchTrackingDeadline = nil
        panelPositionTimer?.invalidate()
        panelPositionTimer = nil
        if let globalMonitor {
            NSEvent.removeMonitor(globalMonitor)
            self.globalMonitor = nil
        }
        panelPresentationDeadline = nil
        previousPanelOrigin = nil
        guard panelPresented else { return }
        panelPresented = false
        for name in anchorNotifications {
            NotificationCenter.default.removeObserver(self, name: name, object: nil)
        }
        statusButton?.highlight(false)
        setVisibility(panel, visible: false, animated: animated)
    }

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
            guard let self, let window, self.visibilityVersions[key] == version else { return }
            if !visible { window.orderOut(nil); window.alphaValue = 1; window.contentView = nil }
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
        let animate = panelPresented && (animatePanelResizeDuringValidation ||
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

    @objc private func showPreferences() {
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
    @objc private func screenChanged() { constrainFloating(); if panelPresented || panelPositionTimer != nil { updatePanelPosition() } }

    private func refresh() {
        guard statusButton != nil else { return }
        updateStatusItem()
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

    private func updateStatusItem() {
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

    private func restoreFloatingPosition() {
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
        positionSave?.invalidate()
        let timer = Timer(timeInterval: 0.25, repeats: false) { [weak self] _ in
            self?.saveFloatingPosition()
        }
        positionSave = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    private func saveFloatingPosition() {
        positionSave?.invalidate()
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
        panelPositionTimer?.invalidate()
        saveFloatingPosition()
        store.prepareForQuit()
        if let globalMonitor { NSEvent.removeMonitor(globalMonitor) }
        if let localMonitor { NSEvent.removeMonitor(localMonitor) }
        if benchmarking { appDefaults.removePersistentDomain(forName: benchmarkSuite) }
        if CommandLine.arguments.contains("--smoke") { appDefaults.removePersistentDomain(forName: "app.pomo.smoke") }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showPanel()
        return false
    }

    private func runSmokeChecks() {
        // Preserve the last completed check if a release-build precondition traps in CI.
        setbuf(stdout, nil)
        runSchedulingChecks()
        CompletionValidation.run()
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
            while !panelPresented && Date() < timeout {
                RunLoop.main.run(until: Date().addingTimeInterval(0.02))
            }
        }
        let presetDefaults = ValidationDefaults.make("app.pomo.preset-checks")
        defer { presetDefaults.removePersistentDomain(forName: "app.pomo.preset-checks") }
        presetDefaults.set([7, 12, 30], forKey: "presets")
        let migrated = TimerStore(defaults: presetDefaults, restore: false)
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
        let reloaded = TimerStore(defaults: presetDefaults, restore: false)
        precondition(reloaded.presets == [7, 12, 30, 60])
        precondition(reloaded.floatingFontSize == 36)
        presetDefaults.set(999.0, forKey: "floatingFontSize")
        precondition(TimerStore(defaults: presetDefaults, restore: false).floatingFontSize == 72)
        reloaded.volume = 0
        reloaded.preset(reloaded.presets[3])
        precondition(reloaded.phase == .running && reloaded.time == "1:00:00")
        reloaded.prepareForQuit()
        let relaunched = TimerStore(defaults: presetDefaults)
        precondition(relaunched.phase == .idle, "Quitting must clear the running deadline")
        precondition(relaunched.presets == reloaded.presets)
        reloaded.presets = [nil, 12, nil, 60]
        let optionalPresets = TimerStore(defaults: presetDefaults, restore: false)
        precondition(optionalPresets.presets == [nil, 12, nil, 60])
        precondition(optionalPresets.enabledPresets == [12, 60])
        optionalPresets.preset(nil)
        precondition(optionalPresets.phase == .idle)
        optionalPresets.presets = [nil, nil, nil, nil]
        let emptyPresets = TimerStore(defaults: presetDefaults, restore: false)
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
        precondition(item == nil && statusButton?.window == nil && statusButton?.image?.isTemplate == true)
        store.expanded = false; refresh()
        precondition(statusButton?.title == "" && statusButton?.image?.size.width == 24)
        precondition(TimerPanelView.duration(0.25) == "1 sec")
        precondition(TimerPanelView.shortDuration(30) == "30s")
        precondition(TimerPanelView.shortDuration(90) == "1m30s")
        precondition(TimerPanelView.shortDuration(1020) == "17m")
        precondition(TimerPanelView.shortDuration(3600) == "1h")
        precondition(TimerPanelView.shortDuration(3605) == "1h5s")
        precondition(TimerPanelView.shortDuration(3661) == "1h1m1s")
        for (input, expected) in [
            ("5m", "5 min"), ("30s", "30 sec"), ("1h", "1 hr"),
            ("1h30", "1 hr 30 min"), ("90m", "1 hr 30 min"), ("1h10m", "1 hr 10 min"),
            ("1m30s", "1 min 30 sec"), ("1h59s", "1 hr 59 sec"), ("1h30m15s", "1 hr 30 min 15 sec")
        ] {
            precondition(Countdown.parse(input).map(TimerPanelView.duration) == expected, input)
        }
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
        guard let floating = floatingPanel as? FloatingTimerPanel,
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
        RunLoop.main.run(until: Date().addingTimeInterval(0.4))
        precondition(positionSave == nil)
        let savedFrame = floatingPanel.frame
        store.setFloatingFontSize(20); refresh()
        floatingPanel.setFrameOrigin(NSPoint(x: bounds.midX, y: bounds.midY))
        restoreFloatingPosition()
        precondition(floatingPanel.frame.maxX == savedFrame.maxX && floatingPanel.frame.maxY == savedFrame.maxY)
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
        // Simulate Control Center replacing its proxy after the first stable frame.
        let display = NSScreen.main!
        func statusWindow(at x: CGFloat) -> NSWindow {
            let rect = NSRect(x: x, y: display.frame.maxY - 22, width: 50, height: 22)
            return NSWindow(contentRect: rect, styleMask: .borderless, backing: .buffered, defer: false)
        }
        let first = statusWindow(at: display.visibleFrame.minX + 60)
        let replacement = statusWindow(at: display.visibleFrame.minX + 160)
        first.contentView = statusButton
        showLaunchPanel()
        waitForPanel()
        precondition(panelPresented && panel.frame.minX == first.frame.minX)
        first.contentView = nil
        replacement.contentView = statusButton
        RunLoop.main.run(until: Date().addingTimeInterval(0.8))
        precondition(panel.frame.minX == replacement.frame.minX && panel.frame.origin == statusPanelOrigin)
        hidePanel(animated: false)
        replacement.contentView = nil
        precondition(panelPositionTimer == nil)
        print("PASS launch dropdown follows the menu bar icon across status window replacement")
        showPanel()
        precondition(!panelPresented)
        hidePanel(animated: false)
        RunLoop.main.run(until: Date().addingTimeInterval(0.1))
        precondition(!panelPresented && panelPositionTimer == nil && globalMonitor == nil)
        showPanel()
        waitForPanel()
        precondition(panel.isVisible && panel.contentView != nil && globalMonitor != nil)
        if let origin = statusPanelOrigin { precondition(panel.frame.origin == origin) }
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
            precondition(panelPresented && panelPositionTimer == nil)
            panel.sendEvent(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [],
                timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: panel.windowNumber,
                context: nil, characters: "\u{1b}", charactersIgnoringModifiers: "\u{1b}",
                isARepeat: false, keyCode: 53)!)
            precondition(!panelPresented && panel.contentView == nil && globalMonitor == nil)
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
        precondition(store.phase == .finished && !panelPresented && !panel.isVisible)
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
        precondition(!panelPresented && !panel.isVisible, "Expiry must not open a hidden panel, even without the floating display")
        store.cancel()
        store.primary()
        showPanel(); waitForPanel()
        store.tick(at: Date().addingTimeInterval(61))
        RunLoop.main.run(until: Date().addingTimeInterval(0.1))
        precondition(store.phase == .finished && panelPresented && panel.isVisible, "Expiry must keep an already-open panel visible")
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
        var timer: TimerStore? = TimerStore(defaults: defaults)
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
        let restored = TimerStore(defaults: defaults)
        var completions = 0
        restored.onFinish = { completions += 1 }
        RunLoop.main.run(until: Date().addingTimeInterval(0.6))
        precondition(restored.phase == .finished && completions == 1,
                     "A restored timer must expire at its fractional deadline")
        restored.cancel()
        print("PASS timer scheduling: idle, running, pause, restart, cancel, release and restored expiry")
    }
}

// Keep ServiceManagement imports separate from view code.
import ServiceManagement
private enum ServiceLogin {
    static var isEnabled: Bool { SMAppService.mainApp.status == .enabled }
}
