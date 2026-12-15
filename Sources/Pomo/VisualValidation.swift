import AppKit
import SwiftUI
import QuartzCore
import TimerCore

/// Deterministic snapshots of the actual production views, without editing user preferences.
@MainActor
enum VisualValidation {
    static func render(to directory: String) {
        do {
            try FileManager.default.createDirectory(atPath: directory, withIntermediateDirectories: true)
            let defaults = ValidationDefaults.make("app.pomo.visual-validation")
            let store = TimerStore(defaults: defaults, restore: false, automaticallyTicks: false)
            store.volume = 0
            store.select(3600)
            snapshot(TimerPanelView(store: store, preferences: {}), size: TimerLayout.panelSize(expanded: store.phase != .idle), dark: true, path: directory + "/idle-dark.png")
            snapshot(TimerPanelView(store: store, preferences: {}), size: TimerLayout.panelSize(expanded: store.phase != .idle), dark: false, path: directory + "/idle-light.png")
            snapshot(TimerPanelView(store: store, preferences: {}, initialInput: "1h30"), size: TimerLayout.panelSize(expanded: true), dark: false, path: directory + "/input-light.png")
            snapshot(TimerPanelView(store: store, preferences: {}, initialInput: "coffee"), size: TimerLayout.panelSize(expanded: true), dark: false, path: directory + "/invalid-input-light.png")
            snapshot(TimerPanelView(store: store, preferences: {}, initialInput: "until 13pm"), size: TimerLayout.panelSize(expanded: true), dark: true, path: directory + "/invalid-input-dark.png")
            store.select(272)
            store.primary()
            snapshot(TimerPanelView(store: store, preferences: {}), size: TimerLayout.panelSize(expanded: store.phase != .idle), dark: false, path: directory + "/running-light.png")
            snapshot(TimerPanelView(store: store, preferences: {}), size: TimerLayout.panelSize(expanded: store.phase != .idle), dark: true, path: directory + "/running-dark.png")
            snapshot(FloatingTimerView(store: store, showTimer: {}), size: TimerLayout.floatingSize(for: store.time, fontSize: store.floatingFontSize), dark: false, path: directory + "/floating.png")
            store.primary()
            snapshot(TimerPanelView(store: store, preferences: {}), size: TimerLayout.panelSize(expanded: store.phase != .idle), dark: true, path: directory + "/paused-dark.png")
            snapshot(FloatingTimerView(store: store, showTimer: {}), size: TimerLayout.floatingSize(for: store.time, fontSize: store.floatingFontSize), dark: false, path: directory + "/floating-paused.png")
            store.primary()
            store.tick(at: Date().addingTimeInterval(300))
            snapshot(TimerPanelView(store: store, preferences: {}), size: TimerLayout.panelSize(expanded: true), dark: false, path: directory + "/finished-light.png")
            snapshot(TimerPanelView(store: store, preferences: {}), size: TimerLayout.panelSize(expanded: true), dark: true, path: directory + "/finished-dark.png")
            snapshot(FloatingTimerView(store: store, showTimer: {}), size: TimerLayout.floatingSize(for: store.time, fontSize: store.floatingFontSize, finished: true), dark: false, path: directory + "/floating-finished.png")
            store.autoStop = true
            for dark in [false, true] {
                let appearance = dark ? "dark" : "light"
                snapshot(TimerPanelView(store: store, preferences: {}), size: TimerLayout.panelSize(expanded: true),
                         dark: dark, reduced: true, path: directory + "/finished-reduced-\(appearance).png")
                snapshot(PreferencesView(store: store), size: TimerLayout.preferencesSize(),
                         dark: dark, reduced: true, path: directory + "/preferences-reduced-\(appearance).png")
            }
            snapshot(FloatingTimerView(store: store, showTimer: {}),
                     size: TimerLayout.floatingSize(for: store.time, fontSize: store.floatingFontSize, finished: true),
                     dark: false, reduced: true, path: directory + "/floating-reduced.png")
            store.autoStop = false
            for pointSize in [20.0, 72] {
                store.setFloatingFontSize(pointSize)
                snapshot(FloatingTimerView(store: store, showTimer: {}), size: TimerLayout.floatingSize(for: store.time, fontSize: pointSize, finished: true), dark: false, path: directory + "/floating-finished-\(Int(pointSize))pt.png")
            }
            store.setFloatingFontSize(TimerStore.defaultFloatingFontSize)
            store.cancel()
            store.select(Countdown.maximumDuration)
            snapshot(FloatingTimerView(store: store, showTimer: {}), size: TimerLayout.floatingSize(for: store.time, fontSize: store.floatingFontSize), dark: false, path: directory + "/floating-long-duration.png")
            for pointSize in [20.0, 72] {
                store.setFloatingFontSize(pointSize)
                snapshot(FloatingTimerView(store: store, showTimer: {}), size: TimerLayout.floatingSize(for: store.time, fontSize: pointSize), dark: false, path: directory + "/floating-long-\(Int(pointSize))pt.png")
            }
            store.setFloatingFontSize(TimerStore.defaultFloatingFontSize)
            store.volume = 0.5
            let fresh = ValidationDefaults.freshStore()
            snapshot(PreferencesView(store: fresh), size: TimerLayout.preferencesSize(), dark: false,
                     path: directory + "/preferences-first-install.png")
            store.contrast = true
            snapshot(PreferencesView(store: store), size: TimerLayout.preferencesSize(), dark: true, path: directory + "/preferences-dark.png")
            snapshot(PreferencesView(store: store), size: TimerLayout.preferencesSize(), dark: false, path: directory + "/preferences-light.png")
            let offer = UpdateChecker.Offer(version: "1.2.0", download: URL(string: "https://github.com/julhoang/pomo")!)
            let updateStates: [(UpdateChecker.Result, UpdateChecker.Request)] = [
                (.unchecked, .idle), (.current, .idle), (.unchecked, .checking),
                (.available(offer), .idle), (.unchecked, .failed), (.available(offer), .failed)
            ]
            for dark in [false, true] {
                let rows = VStack(spacing: 0) {
                    ForEach(updateStates.indices, id: \.self) { index in
                        UpdateStatusRow(result: updateStates[index].0, request: updateStates[index].1, check: {})
                    }
                }.padding(.horizontal, 12)
                    .background(dark ? Color(white: 0.16) : Color(white: 0.97))
                snapshot(rows, size: CGSize(width: TimerLayout.preferencesWidth - 40, height: 252),
                         dark: dark, path: directory + "/updates-\(dark ? "dark" : "light").png")
            }
            store.loginError = "Allow Pomo in System Settings → General → Login Items."
            snapshot(PreferencesView(store: store), size: TimerLayout.preferencesSize(hasLoginError: true), dark: false, path: directory + "/preferences-login-error.png")
            store.loginError = nil
            store.autoMute = true; store.autoStop = true
            store.setFloatingOpacity(0.5)
            snapshot(PreferencesView(store: store), size: TimerLayout.preferencesSize(), dark: false, path: directory + "/preferences-configured.png")
            snapshot(FloatingTimerView(store: store, showTimer: {}).background(Color(white: 0.8)), size: TimerLayout.floatingSize(for: store.time, fontSize: store.floatingFontSize), dark: false, path: directory + "/floating-opacity-50.png")
            store.soundEnabled = false
            snapshot(PreferencesView(store: store), size: TimerLayout.preferencesSize(), dark: false, path: directory + "/preferences-silent.png")
            store.autoMute = false; store.autoStop = false; store.setFloatingOpacity(1)
            snapshot(PreferencesView(store: store, showShortcuts: true), size: TimerLayout.preferencesSize(), dark: false, path: directory + "/shortcuts.png")
            let normalPresets = store.presets
            store.presets = [10080, 10080, 10080, 10080]
            snapshot(PreferencesView(store: store), size: TimerLayout.preferencesSize(), dark: false, path: directory + "/preferences-long-presets.png")
            snapshot(TimerPanelView(store: store, preferences: {}), size: TimerLayout.panelSize(expanded: store.phase != .idle), dark: false, path: directory + "/panel-long-presets.png")
            let normalRecent = store.recentDuration
            store.presets = [10080, 10079, 10078, 10077]
            store.startDuration(Countdown.maximumDuration - 1)
            store.cancel()
            snapshot(TimerPanelView(store: store, preferences: {}), size: TimerLayout.panelSize, dark: false, path: directory + "/panel-long-presets-and-recent.png")
            snapshot(TimerPanelView(store: store, preferences: {}, initialInput: "167h59m59s"), size: TimerLayout.panelSize(expanded: true), dark: true, path: directory + "/panel-long-presets-and-recent-selected.png")
            store.startDuration(normalRecent)
            store.cancel()
            store.presets = [5, nil, 25, nil]
            snapshot(PreferencesView(store: store), size: TimerLayout.preferencesSize(), dark: false, path: directory + "/preferences-optional-presets.png")
            snapshot(TimerPanelView(store: store, preferences: {}), size: TimerLayout.panelSize, dark: false, path: directory + "/panel-optional-presets.png")
            store.presets = [nil, nil, nil, nil]
            snapshot(TimerPanelView(store: store, preferences: {}), size: TimerLayout.panelSize, dark: false, path: directory + "/panel-no-presets.png")
            store.presets = [nil, nil, nil, 45]
            snapshot(TimerPanelView(store: store, preferences: {}), size: TimerLayout.panelSize, dark: false, path: directory + "/panel-fourth-preset-only.png")
            store.presets = normalPresets
            motionSnapshots(store: store, directory: directory)
            defaults.removePersistentDomain(forName: "app.pomo.visual-validation")
            print("Rendered production views to \(directory)")
        } catch { fputs("Render failed: \(error)\n", stderr) }
    }

    private static func motionSnapshots(store: TimerStore, directory: String) {
        store.cancel(); store.select(270)
        let host = TimerPanelHostingView(rootView:
            TimerPanelView(store: store, preferences: {})
                .environment(\.colorScheme, .light)
                .background(Color(white: 0.97))
        )
        host.frame = NSRect(origin: .zero, size: TimerLayout.panelSize(expanded: true))
        let window = NSWindow(contentRect: host.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        window.contentView = host
        window.backgroundColor = .clear
        window.isOpaque = false
        window.setFrameOrigin(NSPoint(x: -10000, y: -10000))
        window.orderFront(nil)
        RunLoop.main.run(until: Date().addingTimeInterval(0.1))
        for phase in ["start", "pause"] {
            store.primary()
            let beginning = Date()
            for delay in [0.02, 0.14, 0.28, 0.56] {
                RunLoop.main.run(until: beginning.addingTimeInterval(delay))
                host.layoutSubtreeIfNeeded()
                window.displayIfNeeded()
                CATransaction.flush()
                writePNG(host, path: directory + "/motion-\(phase)-\(Int(delay * 1000))ms.png")
            }
        }
        window.orderOut(nil)
    }

    private static func snapshot<V: View>(_ view: V, size: NSSize, dark: Bool, reduced: Bool = false, path: String) {
        let root = view.environment(\.colorScheme, dark ? .dark : .light)
            .environment(\.previewReducedEffects, reduced)
        let host: NSView
        if view is TimerPanelView {
            host = TimerPanelHostingView(rootView: root)
        } else {
            host = NSHostingView(rootView: root)
        }
        host.frame = NSRect(origin: .zero, size: size)
        host.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        let window = NSWindow(contentRect: host.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        window.contentView = host
        window.backgroundColor = .clear
        window.isOpaque = false
        window.setFrameOrigin(NSPoint(x: -10000, y: -10000))
        window.orderFront(nil)
        host.layoutSubtreeIfNeeded()
        window.displayIfNeeded()
        CATransaction.flush()
        RunLoop.main.run(until: Date().addingTimeInterval(0.35))
        if reduced {
            func checkReduced(_ view: NSView) {
                precondition(!(view is CompletionEffect.EffectView), "Reduced motion must skip animated layers")
                precondition(!(view is NSVisualEffectView), "Reduced transparency must skip glass")
                view.subviews.forEach(checkReduced)
            }
            checkReduced(host)
        }
        writePNG(host, path: path)
        window.orderOut(nil)
    }

    private static func writePNG(_ host: NSView, path: String) {
        guard let bitmap = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { return }
        host.cacheDisplay(in: host.bounds, to: bitmap)
        if let data = bitmap.representation(using: .png, properties: [:]) {
            try? data.write(to: URL(fileURLWithPath: path))
        }
    }
}
