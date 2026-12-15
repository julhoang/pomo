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

@MainActor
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
    var animatePanelResizeDuringValidation = false
    private var normalLaunch = false
    private var refreshPending = false
    private(set) var positionSave: Timer?
    private var statusTooltip = ""
    private var statusSignature = ""
    private(set) var panelPresented = false
    private var launchTrackingDeadline: Date?
    private let anchorNotifications = [NSWindow.didMoveNotification, NSWindow.didResizeNotification, NSWindow.didChangeScreenNotification]
    private(set) var panelPositionTimer: Timer?
    private var panelPresentationDeadline: Date?
    private var previousPanelOrigin: NSPoint?
    private var floatingPresented = false
    private var visibilityVersions: [ObjectIdentifier: Int] = [:]
    private var appDefaults: UserDefaults {
        if benchmarking { return UserDefaults(suiteName: benchmarkSuite)! }
        return CommandLine.arguments.contains("--smoke") ? UserDefaults(suiteName: "app.pomo.smoke")! : .standard
    }
    private(set) var item: NSStatusItem?
    private(set) var statusButton: NSButton?
    private(set) var panel: TimerPanel!
    private(set) var floatingPanel: NSPanel!
    private lazy var shortcut = GlobalShortcut(defaults: appDefaults)
    private(set) var preferencesWindow: NSWindow?
    private var subscription: AnyCancellable?
    private(set) var globalMonitor: Any?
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

    func showLaunchPanel() {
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
                MainActor.assumeIsolated { self?.updatePanelPosition() }
            }
            panelPositionTimer = timer
            RunLoop.main.add(timer, forMode: .common)
        }
        updatePanelPosition()
    }

    var statusPanelOrigin: NSPoint? {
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
            let timer = Timer(timeInterval: 0.5, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated { self?.updatePanelPosition() }
            }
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

    func hidePanel(animated: Bool = true) {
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
    @objc private func screenChanged() { constrainFloating(); if panelPresented || panelPositionTimer != nil { updatePanelPosition() } }

    func refresh() {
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
        positionSave?.invalidate()
        let timer = Timer(timeInterval: 0.25, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.saveFloatingPosition() }
        }
        positionSave = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    func saveFloatingPosition() {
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
}

// Keep ServiceManagement imports separate from view code.
import ServiceManagement
private enum ServiceLogin {
    static var isEnabled: Bool { SMAppService.mainApp.status == .enabled }
}
