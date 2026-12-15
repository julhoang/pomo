import AppKit

@MainActor
final class PanelCoordinator: NSObject {
    private let panel: TimerPanel
    private weak var statusButton: NSButton?
    private let setVisibility: (Bool, Bool) -> Void
    private(set) var panelPresented = false
    private var launchTrackingDeadline: Date?
    private let anchorNotifications = [NSWindow.didMoveNotification, NSWindow.didResizeNotification, NSWindow.didChangeScreenNotification]
    private(set) var panelPositionTimer: MainRunLoopTimer?
    private var panelPresentationDeadline: Date?
    private var previousPanelOrigin: NSPoint?
    private(set) var globalMonitor: Any?

    init(panel: TimerPanel, statusButton: NSButton?, setVisibility: @escaping (Bool, Bool) -> Void) {
        self.panel = panel
        self.statusButton = statusButton
        self.setVisibility = setVisibility
    }

    var isOpenOrPending: Bool { panelPresented || panelPresentationDeadline != nil }

    func screenChanged() {
        if panelPresented && statusPanelOrigin == nil {
            panel.setFrameOrigin(fallbackPanelOrigin)
        } else if isOpenOrPending {
            updatePanelPosition()
        }
    }

    func showLaunchPanel() {
        guard !panelPresented, panelPositionTimer == nil else { return }
        // A replacement status window can appear without notifying the old one.
        launchTrackingDeadline = Date().addingTimeInterval(2)
        showPanel()
    }

    func showPanel() {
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
            panelPresentationDeadline = Date().addingTimeInterval(validationMode ? 0.05 : 1)
            previousPanelOrigin = nil
            panelPositionTimer = MainRunLoopTimer(fire: Date().addingTimeInterval(0.05), interval: 0.05) { [weak self] in
                self?.updatePanelPosition()
            }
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
        let origin = statusPanelOrigin
        if panelPresented {
            if Date() >= (launchTrackingDeadline ?? .distantPast) {
                panelPositionTimer = nil
            }
            if let origin, panel.frame.origin != origin { panel.setFrameOrigin(origin) }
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
        panelPositionTimer = nil
        // Control Center can replace the button's proxy window across displays.
        for name in anchorNotifications {
            NotificationCenter.default.addObserver(self, selector: #selector(anchorMoved(_:)), name: name, object: nil)
        }
        if awaitingAnchor || launchTrackingDeadline != nil {
            // Bound retries when macOS never supplies an anchor. Window notifications remain active.
            launchTrackingDeadline = launchTrackingDeadline ?? Date().addingTimeInterval(2)
            panelPositionTimer = MainRunLoopTimer(fire: Date().addingTimeInterval(0.5), interval: 0.5,
                                                  tolerance: 0.1) { [weak self] in
                self?.updatePanelPosition()
            }
        }
        panel.setFrameOrigin(origin)
        panelPresented = true
        setVisibility(true, true)
        NSApp.activate(ignoringOtherApps: true)
        panel.makeKeyAndOrderFront(nil)
        statusButton?.highlight(true)
    }

    func hidePanel(animated: Bool = true) {
        launchTrackingDeadline = nil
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
        setVisibility(false, animated)
    }
}
