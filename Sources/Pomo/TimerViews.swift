import AppKit
import SwiftUI
import TimerCore

private struct PomoPalette {
    let dark: Bool

    private func rgb(_ hex: Int) -> Color {
        Color(.sRGB, red: Double(hex >> 16) / 255, green: Double((hex >> 8) & 255) / 255,
              blue: Double(hex & 255) / 255)
    }

    var ink: Color { rgb(dark ? 0xF2F2F4 : 0x1A1A1A) }
    var onInk: Color { rgb(dark ? 0x15171C : 0xF4F2EE) }
    var muted: Color { rgb(dark ? 0xA9ADB6 : 0x4A4740) }
    var field: Color { .white.opacity(dark ? 0.08 : 0.6) }
    var selected: Color { .white.opacity(dark ? 0.18 : 1) }
    var line: Color { dark ? .white.opacity(0.14) : ink.opacity(0.1) }
    var tint: Color { dark ? .white.opacity(0.1) : ink.opacity(0.06) }
    var invalid: Color { dark ? .white.opacity(0.14) : rgb(0xD8D4CB) }
    var danger: Color { rgb(dark ? 0xFF8A80 : 0xB3261E) }
    var accent: Color { rgb(dark ? 0xFF7A59 : 0xD9482B) }
    var glowOpacity: Double { dark ? 0.35 : 0.28 }
    var highlight: Color { .white.opacity(dark ? 0.14 : 0.7) }

    var glass: some View {
        GeometryReader { proxy in
            // Project the corners onto the prototype's 160-degree gradient axis.
            let angle = CGFloat.pi / 9
            let w = max(1, proxy.size.width), h = max(1, proxy.size.height)
            let length = w * sin(angle) + h * cos(angle)
            let dx = length * sin(angle) / (2 * w), dy = length * cos(angle) / (2 * h)
            LinearGradient(colors: dark
                ? [rgb(0x2E313A).opacity(0.8), rgb(0x1E2129).opacity(0.72)]
                : [.white.opacity(0.8), .white.opacity(0.68)],
                startPoint: UnitPoint(x: 0.5 - dx, y: 0.5 - dy),
                endPoint: UnitPoint(x: 0.5 + dx, y: 0.5 + dy))
        }
    }
}

struct TimerPanelView: View {
    @ObservedObject private var updates = UpdateChecker.shared
    @ObservedObject var store: TimerStore
    var preferences: () -> Void
    var resize: (CGSize) -> Void = { _ in }
    var initialInput: String = ""
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @State private var draft = ""
    @FocusState private var inputFocused: Bool
    @State private var settling = false

    private var dark: Bool { scheme == .dark }
    private var idle: Bool { store.phase == .idle }
    private var hasInput: Bool { !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    private var expanded: Bool { !idle || (hasInput && !Countdown.isIncompleteEndTime(draft)) }
    private var showUpdate: Bool {
        idle && !hasInput && updates.download != nil && updates.dismissed != updates.version
    }
    private var size: CGSize {
        var result = TimerLayout.panelSize(expanded: expanded)
        if showUpdate { result.height += 32 }
        return result
    }
    private var colors: PomoPalette { PomoPalette(dark: dark) }
    private var ink: Color { colors.ink }
    private var secondary: Color { colors.muted }
    private var outline: Color { store.contrast ? ink.opacity(0.45) : colors.line }
    // Pause and resume keep the same controls in place.
    private var finished: Bool { store.phase == .finished }
    private var layerPhase: Countdown.Phase { store.phase == .paused ? .running : store.phase }
    private var motion: Animation? {
        guard !reduceMotion else { return nil }
        return expanded ? .timingCurve(0.2, 0.8, 0.2, 1, duration: PomoMotion.panelResizeDuration)
                        : .easeInOut(duration: PomoMotion.panelCollapseDuration)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            let now = Date()
            let input = idle ? Countdown.parseInput(draft, now: now) : .invalidDuration
            let parsed = input.seconds
            inputBox(parsed)
            if expanded {
                Group {
                    if idle, parsed != nil {
                        // The preview can cross a minute boundary while the draft stays unchanged.
                        TimelineView(.periodic(from: now, by: 1)) { _ in
                            let instant = Date()
                            Text(hint(Countdown.parseInput(draft, now: instant), now: instant))
                        }
                    } else {
                        Text(hint(input, now: now))
                    }
                }
                    .font(PopoverTypography.font(11, weight: .medium))
                    .foregroundColor(idle && parsed == nil ? colors.danger : secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.9)
                    .frame(height: 14, alignment: .leading)
                    .padding(.top, 8)
                    .id(idle)
                    .transition(.popoverSwap(y: idle ? -4 : 4, delay: 0.08, reduced: reduceMotion))
            }
            controls(parsed)
                .id(layerPhase)
                .transition(.popoverSwap(y: idle ? -6 : 6, delay: 0.1, reduced: reduceMotion))
                .padding(.top, 8)
            if showUpdate, let url = updates.download {
                HStack {
                    Text("Pomo \(updates.version) available").lineLimit(1)
                    Spacer()
                    Link("Download", destination: url).foregroundColor(.accentColor)
                    Button { updates.dismissed = updates.version } label: {
                        Image(systemName: "xmark").frame(width: 22, height: 22)
                    }.buttonStyle(.plain).accessibilityLabel("Dismiss this update")
                }.font(PopoverTypography.font(12, weight: .medium)).frame(height: 32)
            }
        }
        .padding(16)
        .animation(motion, value: expanded)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: layerPhase)
        .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity, alignment: .topLeading)
        .foregroundColor(ink)
        .background {
            ZStack {
                if !reduceTransparency { FrostedPanelBackground() }
                if reduceTransparency {
                    dark ? Color(white: 0.12) : Color(white: 0.94)
                } else {
                    colors.glass
                    RoundedRectangle(cornerRadius: TimerLayout.panelCornerRadius, style: .continuous)
                        .inset(by: 1)
                        .strokeBorder(colors.highlight, lineWidth: 1)
                        .mask(alignment: .top) { Rectangle().frame(height: 2) }
                }
            }
        }
        .onAppear { draft = initialInput; resize(size); inputFocused = idle }
        .onChange(of: size) { resize($0) }
        .onChange(of: store.phase) { phase in
            if phase == .idle { draft = ""; inputFocused = true }
            else { inputFocused = false }
        }
    }

    private func inputBox(_ parsed: Double?) -> some View {
        HStack(spacing: 8) {
            if idle {
                ZStack(alignment: .leading) {
                    if !hasInput {
                        Text("Type a time, like 25s or 1h30")
                            .font(PopoverTypography.font(12, weight: .light))
                            .foregroundColor(secondary).allowsHitTesting(false)
                            .transition(reduceMotion ? .identity : .opacity.animation(.easeIn(duration: 0.12)))
                    }
                    TextField("", text: $draft)
                        .textFieldStyle(.plain)
                        .font(PopoverTypography.font(18, weight: .light))
                        .focused($inputFocused)
                        .onSubmit(start)
                        .accessibilityLabel("Timer length, for example 25s or 1h30")
                }
                .transition(.fieldSwap(reduced: reduceMotion))
            } else {
                Text(store.time)
                    .font(PopoverTypography.font(18, weight: .light)).monospacedDigit()
                    .lineLimit(1).minimumScaleFactor(0.7)
                    .accessibilityLabel("Time remaining, \(store.time)")
                    .id(finished)
                    .transition(.fieldSwap(reduced: reduceMotion))
                Spacer(minLength: 0)
            }
            Button(action: primary) {
                HStack(spacing: 6) {
                    if !idle {
                        Text(primaryTitle)
                    } else if hasInput {
                        Text("Start").fixedSize()
                            .transition(reduceMotion ? .identity : .asymmetric(
                                insertion: .offset(x: -6).combined(with: .opacity)
                                    .animation(.easeOut(duration: 0.18).delay(0.06)),
                                removal: .opacity.animation(.easeIn(duration: 0.08))))
                    }
                    if idle { Text("↵").frame(width: 12) }
                }
                .font(PopoverTypography.font(12, weight: .semibold))
                .padding(.horizontal, 10)
                .frame(height: 24)
                .clipped()
                .foregroundColor(idle && parsed == nil ? (hasInput ? secondary : ink) : colors.onInk)
                .background(RoundedRectangle(cornerRadius: 7)
                    .fill(idle && parsed == nil ? (hasInput ? colors.invalid : colors.tint) : ink))
            }
            .buttonStyle(PomoTextButtonStyle())
            .disabled(idle && parsed == nil)
            .accessibilityLabel(idle ? "Start timer" : primaryTitle + " timer")
            .keyboardShortcut(inputFocused ? nil : KeyboardShortcut(.space, modifiers: []))
            .id(layerPhase)
            .transition(.popoverSwap(y: idle ? -6 : 6, delay: 0.06, reduced: reduceMotion))
        }
        .padding(.leading, 12).padding(.trailing, 8)
        .frame(height: 40)
        .background(colors.field)
        .overlay(alignment: .bottomLeading) {
            if !idle {
                GeometryReader { proxy in
                    Rectangle().fill(colors.accent)
                        .frame(width: proxy.size.width * progress, height: 3)
                        .animation(reduceMotion ? nil : .linear(duration: 1), value: progress)
                }.frame(height: 3).allowsHitTesting(false)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .overlay {
            if finished, let start = store.completionStartedAt {
                CompletionGlow(colors: colors, start: start.addingTimeInterval(0.4))
            }
        }
        .overlay {
            RoundedRectangle(cornerRadius: 10)
                .strokeBorder(idle && inputFocused ? ink : outline, lineWidth: 1)
        }
        .scaleEffect(settling && finished && !reduceMotion ? 1.03 : 1)
        .task(id: finished && !reduceMotion) {
            guard finished && !reduceMotion else { settling = false; return }
            withAnimation(.easeOut(duration: 0.16)) { settling = true }
            try? await Task.sleep(nanoseconds: 160_000_000)
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.24)) { settling = false }
        }
    }

    private func controls(_ parsed: Double?) -> some View {
        Group {
            if idle {
                // Give the recent pill its full text width, using less padding when the row is crowded.
                ViewThatFits(in: .horizontal) {
                    idleControls(parsed, compact: false)
                    idleControls(parsed, compact: true)
                }
            } else {
                HStack(spacing: 8) {
                    chip("Restart", icon: "arrow.clockwise") { store.restart() }
                    if store.phase == .finished {
                        chip("+5 min") { store.startDuration(300) }
                    } else {
                        Button("Cancel") { store.cancel() }
                            .font(PopoverTypography.font(12, weight: .medium))
                            .foregroundColor(secondary).buttonStyle(PomoTextButtonStyle())
                            .padding(.horizontal, 10)
                    }
                    Spacer(minLength: 0)
                    moreMenu
                }
            }
        }.frame(height: 28)
    }

    private func idleControls(_ parsed: Double?, compact: Bool) -> some View {
        let padding: CGFloat = compact ? 5 : 12
        return HStack(spacing: compact ? 4 : 8) {
            ForEach(Array(store.enabledPresets.prefix(3).enumerated()), id: \.offset) { _, minutes in
                chip("\(minutes)m", selected: parsed == Double(minutes * 60), padding: padding) {
                    store.preset(minutes)
                }
                .fixedSize(horizontal: !compact, vertical: false)
            }
            Spacer(minLength: 0)
            chip(Self.shortDuration(store.recentDuration), icon: "clock.arrow.circlepath", recent: true,
                 selected: parsed == store.recentDuration, padding: padding) {
                store.startDuration(store.recentDuration)
            }
            .fixedSize(horizontal: true, vertical: false)
            moreMenu
        }
    }

    private var moreMenu: some View {
        Menu {
            ForEach(store.presets.indices, id: \.self) { index in
                if let minutes = store.presets[index] {
                    Button("\(minutes) minute timer") { store.preset(minutes) }
                        .keyboardShortcut(KeyEquivalent(Character(String(index + 1))))
                }
            }
            Button("Recent (\(Self.shortDuration(store.recentDuration)))") {
                store.startDuration(store.recentDuration)
            }
            .keyboardShortcut("r")
            Divider()
            if !idle {
                Button("Restart") { store.restart() }.keyboardShortcut("r", modifiers: [.command, .shift])
                Button("Cancel Timer") { store.cancel() }.keyboardShortcut(.delete, modifiers: .command)
                Button("Add 5 Minutes") { store.adjust(by: 300) }.keyboardShortcut("+")
                if !finished {
                    Button("Subtract 5 Minutes") { store.adjust(by: -300) }.keyboardShortcut("-")
                }
                Divider()
            }
            Button("Settings", action: preferences).keyboardShortcut(",", modifiers: .command)
            Divider()
            Button(store.floating ? "Hide Floating Display" : "Show Floating Display") { store.floating.toggle() }
                .keyboardShortcut("f")
            Divider()
            Button("About Pomo") { NSApp.orderFrontStandardAboutPanel(nil) }
            Button("Quit Pomo") { NSApp.terminate(nil) }.keyboardShortcut("q", modifiers: .command)
        } label: {
            Text("⋯").font(PopoverTypography.font(16, weight: .medium))
                .foregroundColor(secondary).frame(width: 28, height: 28)
        }
        .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
        .accessibilityLabel("More options")
    }

    private func chip(_ title: String, icon: String? = nil, recent: Bool = false,
                      selected: Bool = false, padding: CGFloat = 12, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if let icon { Image(systemName: icon).font(.system(size: 12)) }
                Text(title).lineLimit(1).minimumScaleFactor(recent ? 1 : 0.65)
            }
            .font(PopoverTypography.font(12, weight: .medium)).monospacedDigit()
            .padding(.horizontal, padding).frame(height: 28)
            .background(Capsule(style: .circular).fill(selected ? colors.selected : (recent ? colors.tint : colors.field)))
            .overlay(Capsule(style: .circular).strokeBorder(selected ? ink : outline, lineWidth: selected ? 2 : 1))
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.15), value: selected)
            .contentShape(Capsule())
        }.buttonStyle(PomoTextButtonStyle())
        .accessibilityLabel(recent ? "Recent: " + title : title)
    }

    private var primaryTitle: String {
        switch store.phase {
        case .idle: return "Start"
        case .running: return "Pause"
        case .paused: return "Resume"
        case .finished: return "Stop"
        }
    }
    private var progress: Double {
        1 - store.countdown.remainingFraction
    }
    private func hint(_ input: Countdown.ParsedInput, now: Date) -> String {
        if idle {
            switch input {
            case .tooShort: return "Enter a duration of at least 1 second"
            case .tooLong: return "Enter a duration of 7 days or less"
            case .invalidDeadline: return "Cannot parse time - Try until 3pm or until 15:30"
            case .invalidDuration: return "Cannot parse time - Try 25s, 10m or 1h30"
            case .valid(let seconds):
                return Self.duration(ceil(seconds)) + " · ends " + clock(now.addingTimeInterval(seconds))
            }
        }
        if store.phase == .finished {
            guard let end = store.countdown.finishedAt ?? store.completionStartedAt else { return "Finished" }
            return "Finished at " + clock(end)
        }
        if store.phase == .paused { return Self.duration(store.countdown.totalDuration) + " · paused" }
        return Self.duration(store.countdown.totalDuration) + " · ends " + clock(store.countdown.deadline ?? Date())
    }
    private func clock(_ date: Date) -> String { date.formatted(date: .omitted, time: .shortened) }
    static func duration(_ seconds: Double) -> String {
        let value = Int(seconds.rounded()), h = value / 3600, m = value / 60 % 60, s = value % 60
        var parts: [String] = []
        if h > 0 { parts.append("\(h) hr") }
        if m > 0 { parts.append("\(m) min") }
        if s > 0 || value == 0 { parts.append("\(s) sec") }
        return parts.joined(separator: " ")
    }
    static func shortDuration(_ seconds: Double) -> String {
        let value = Int(seconds.rounded())
        let hours = value / 3600, minutes = value / 60 % 60, seconds = value % 60
        return (hours > 0 ? "\(hours)h" : "") + (minutes > 0 ? "\(minutes)m" : "")
            + (seconds > 0 || value == 0 ? "\(seconds)s" : "")
    }
    private func start() {
        let now = Date()
        guard let seconds = Countdown.parse(draft, now: now) else { return }
        store.startDuration(seconds, at: now)
    }
    private func primary() { if idle { start() } else { store.primary() } }
}

private struct CompletionGlow: View {
    let colors: PomoPalette
    let start: Date
    var floatingRadius: CGFloat? = nil
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var opacity = 0.0
    private let steadyOpacity = 0.2

    var body: some View {
        let spread: CGFloat = floatingRadius != nil || reduceMotion || opacity > 0 ? 8 : 0
        RoundedRectangle(cornerRadius: (floatingRadius ?? 10) + spread / 2,
                         style: floatingRadius == nil ? .circular : .continuous)
            .stroke(colors.accent.opacity(reduceMotion ? steadyOpacity : opacity), lineWidth: spread)
            .padding(-spread / 2)
            .allowsHitTesting(false)
            .task(id: reduceMotion ? nil : start) {
                guard !reduceMotion else { return }
                // Use the original completion time so reopening a window skips elapsed pulses.
                if start > Date() { try? await Task.sleep(for: .seconds(start.timeIntervalSinceNow)) }
                let steps = 2 * PomoMotion.glowPulseCount
                for step in 1...steps {
                    guard !Task.isCancelled else { return }
                    let end = start.addingTimeInterval(Double(step) * PomoMotion.glowHalfPeriod)
                    let duration = end.timeIntervalSinceNow
                    guard duration > 0 else { continue }
                    let peak = !step.isMultiple(of: 2)
                    withAnimation(.easeInOut(duration: duration)) {
                        opacity = peak ? colors.glowOpacity : (step == steps ? steadyOpacity : 0)
                    }
                    try? await Task.sleep(for: .seconds(duration))
                }
                if !Task.isCancelled { opacity = steadyOpacity }
            }
    }
}

struct FloatingTimerView: View {
    @ObservedObject var store: TimerStore
    var showTimer: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var metrics: FloatingTimerMetrics { FloatingTimerMetrics(fontSize: store.floatingFontSize) }
    private var finished: Bool { store.phase == .finished }
    private var size: CGSize { TimerLayout.floatingSize(for: store.time, fontSize: store.floatingFontSize, finished: finished) }
    private var motion: Animation? {
        reduceMotion ? nil : .timingCurve(0.2, 0.8, 0.2, 1, duration: PomoMotion.floatingResizeDuration)
    }
    var toggleLabel: String {
        switch store.phase {
        case .idle: return "Start timer"
        case .running: return "Pause timer"
        case .paused: return "Resume timer"
        case .finished: return "Stop"
        }
    }

    var body: some View {
        HStack(spacing: metrics.gap) {
            Text(store.time)
                .font(PopoverTypography.font(metrics.fontSize, weight: .light)).monospacedDigit()
                .foregroundColor(.white).opacity(store.phase == .paused ? 0.55 : 1)
                .lineLimit(1).minimumScaleFactor(0.9)
                .frame(width: PopoverTypography.countdownWidth(store.time, fontSize: metrics.fontSize))
                .contentShape(Rectangle())
                .onTapGesture(count: 2, perform: showTimer)
                .onTapGesture { if !finished { store.primary() } }
                .accessibilityLabel(finished ? "Time is up" : "\(toggleLabel), \(store.time)")
                .accessibilityAddTraits(finished ? [] : .isButton)
                .accessibilityAction { if !finished { store.primary() } }
            if finished {
                stopButton
                    .transition(.opacity.combined(with: .move(edge: .trailing)))
            }
        }
        .padding(.leading, metrics.sidePadding).padding(.trailing, finished ? metrics.trailingPadding : metrics.sidePadding)
        .frame(width: size.width - TimerLayout.floatingInset * 2, height: metrics.height)
        .background(RoundedRectangle(cornerRadius: metrics.cornerRadius, style: .continuous).fill(.black))
        .overlay {
            if finished, let start = store.completionStartedAt {
                CompletionGlow(colors: PomoPalette(dark: false), start: start, floatingRadius: metrics.cornerRadius)
            }
        }
        .padding(TimerLayout.floatingInset)
        .frame(width: size.width, height: size.height)
        .opacity(store.floatingOpacity)
        .animation(motion, value: finished)
        .animation(motion, value: store.floatingFontSize)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: store.phase)
        .help((finished ? "Click Stop to dismiss." : "Click the time to " + toggleLabel.lowercased() + ".")
              + " Drag to move. Double-click to show the timer. Right-click for controls.")
    }

    private var stopButton: some View {
        Button { store.primary() } label: {
            HStack(spacing: metrics.stopIconGap) {
                RoundedRectangle(cornerRadius: 3).fill(.black).frame(width: metrics.stopIconSize, height: metrics.stopIconSize)
                Text("Stop").font(PopoverTypography.font(metrics.stopFontSize, weight: .semibold))
            }
            .foregroundColor(.black)
            .frame(width: metrics.stopWidth, height: metrics.stopHeight)
            .background(RoundedRectangle(cornerRadius: metrics.stopCornerRadius).fill(.white))
            .overlay(alignment: .bottomLeading) {
                if let progress = store.completionProgress {
                    TimelineView(.explicit((0...Int(progress.duration)).map { progress.deadline.addingTimeInterval(Double($0) - progress.duration) })) { context in
                        let remaining = min(1, max(0, progress.deadline.timeIntervalSince(context.date) / progress.duration))
                        Capsule().fill(PomoPalette(dark: false).accent)
                            .frame(width: (metrics.stopWidth - metrics.progressInset * 2) * remaining, height: 3)
                            .animation(reduceMotion ? nil : .linear(duration: PomoMotion.stopBarDuration), value: remaining)
                    }
                    .padding(.leading, metrics.progressInset).padding(.bottom, 5)
                }
            }
        }
        .buttonStyle(PomoTextButtonStyle())
        .accessibilityLabel("Dismiss finished timer")
    }
}

private enum SettingsStyle {
    static let rowHeight: CGFloat = 32
    static let controlGap: CGFloat = 10
    static let controlHeight: CGFloat = 24
    static let disabledOpacity = 0.55
    static let body = PopoverTypography.font(12, weight: .regular)
    static let label = PopoverTypography.font(11, weight: .medium)
    static let helper = PopoverTypography.font(10, weight: .regular)
}

private struct UpdateButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var enabled
    var primary = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(SettingsStyle.label)
            .foregroundColor(primary ? .white : .primary)
            .padding(.horizontal, 12).frame(height: SettingsStyle.controlHeight)
            .background(RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(primary ? Color.blue : Color.primary.opacity(0.09)))
            .opacity(enabled ? 1 : SettingsStyle.disabledOpacity)
            .modifier(PressFeedback(pressed: configuration.isPressed))
    }
}

struct UpdateStatusRow: View {
    @Environment(\.colorScheme) private var scheme
    private var colors: PomoPalette { PomoPalette(dark: scheme == .dark) }
    let status: UpdateChecker.Status
    let check: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            if case let .available(version, url) = status {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Pomo \(version) is available")
                        .font(PopoverTypography.font(12, weight: .medium))
                    Text("Restart required after update")
                        .font(SettingsStyle.helper)
                        .foregroundColor(colors.muted)
                }
                Spacer(minLength: 0)
                Link("Update Now", destination: url)
                    .buttonStyle(UpdateButtonStyle(primary: true))
                    .help("Download the Pomo disk image from GitHub to install manually.")
            } else {
                if status == .checking {
                    ProgressView().controlSize(.small).accessibilityHidden(true)
                }
                Text(message).foregroundColor(status == .failed ? colors.danger : colors.muted)
                Spacer(minLength: 0)
                Button(status == .failed ? "Try Again" : "Check Now", action: check)
                    .buttonStyle(UpdateButtonStyle())
                    .disabled(status == .checking)
            }
        }
        .font(PopoverTypography.font(11, weight: .regular))
        .frame(minHeight: 42)
    }

    private var message: String {
        switch status {
        case .unchecked: return "Not checked yet"
        case .checking: return "Checking for updates…"
        case .current: return "You’re up to date"
        case .failed: return "Couldn’t check for updates"
        case .available: return ""
        }
    }
}

struct PreferencesView: View {
    @ObservedObject private var updates = UpdateChecker.shared
    @ObservedObject var shortcut: GlobalShortcut
    @State private var showShortcuts = false

    init(store: TimerStore, shortcut: GlobalShortcut = GlobalShortcut(), showShortcuts: Bool = false) {
        self.store = store
        self.shortcut = shortcut
        _showShortcuts = State(initialValue: showShortcuts)
    }

    @ObservedObject var store: TimerStore
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    private var dark: Bool { scheme == .dark }
    private var colors: PomoPalette { PomoPalette(dark: dark) }
    private var ink: Color { colors.ink }
    private var secondary: Color { colors.muted }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Pomo Settings").font(PopoverTypography.font(16, weight: .semibold))
                .padding(.horizontal, 24).padding(.top, 38)
            Picker("Settings", selection: $showShortcuts) {
                Text("General").tag(false)
                Text("Shortcuts").tag(true)
            }.pickerStyle(.segmented).labelsHidden().padding(.horizontal, 20)
            if showShortcuts { shortcutSettings } else { generalSettings }
        }
        .font(SettingsStyle.body)
        .toggleStyle(SettingsToggleStyle())
        .foregroundColor(ink)
        .frame(width: TimerLayout.preferencesWidth, height: TimerLayout.preferencesSize().height)
        .background {
            ZStack {
                if !reduceTransparency { FrostedPanelBackground() }
                if reduceTransparency {
                    dark ? Color(white: 0.12) : Color(white: 0.96)
                } else {
                    colors.glass
                }
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .strokeBorder(Color.white.opacity(dark ? 0.18 : 0.55), lineWidth: 1)
                .allowsHitTesting(false)
        }
        .ignoresSafeArea()
        .onDisappear { store.stopVolumePreview() }
    }

    private var generalSettings: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    section("Timer presets", detail: "Minutes") {
                        HStack(spacing: 12) {
                            ForEach(store.presets.indices, id: \.self) { index in
                                PresetEditor(value: $store.presets[index], index: index)
                            }
                        }.padding(.top, 11).padding(.bottom, 8)
                        Text("Leave a field blank to hide a preset.")
                            .font(SettingsStyle.helper).foregroundColor(secondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.bottom, 10)
                    }
                    section("When time is up") {
                        Toggle("Play sound", isOn: $store.soundEnabled).frame(height: SettingsStyle.rowHeight)
                        separator
                        HStack(spacing: SettingsStyle.controlGap) {
                            Text("Alarm sound").opacity(store.soundEnabled ? 1 : SettingsStyle.disabledOpacity)
                            Spacer()
                            Picker("Alarm sound", selection: $store.alarmSound) {
                                ForEach(AlarmSound.allCases, id: \.self) { sound in
                                    Text(sound.rawValue).tag(sound)
                                }
                            }.labelsHidden().pickerStyle(.menu).frame(width: 112, alignment: .trailing)
                            Button { store.previewAlarm() } label: {
                                Image(systemName: "play.fill")
                                    .font(.system(size: 10, weight: .medium))
                                    .foregroundColor(ink)
                                    .offset(x: 0.5)
                                    .frame(width: 26, height: SettingsStyle.controlHeight)
                                    .background(RoundedRectangle(cornerRadius: 7).fill(ink.opacity(0.06)))
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(PomoTextButtonStyle())
                            .opacity(!store.soundEnabled || store.volume <= 0 || store.isAlarmPlaying ? SettingsStyle.disabledOpacity : 1)
                            .accessibilityLabel("Preview alarm sound")
                            .help("Preview the selected sound at the current volume.")
                            .disabled(store.volume <= 0 || store.isAlarmPlaying)
                        }.frame(height: SettingsStyle.rowHeight).disabled(!store.soundEnabled)
                        separator
                        sliderRow("Volume", value: $store.volume, label: "Alarm volume", onEditingEnded: { store.previewAlarm() })
                            .disabled(!store.soundEnabled).opacity(store.soundEnabled ? 1 : SettingsStyle.disabledOpacity)
                            .help("Release the volume slider to hear a short preview.")
                        separator
                        HStack(spacing: SettingsStyle.controlGap) {
                            Text("Silence after").opacity(store.soundEnabled ? 1 : SettingsStyle.disabledOpacity)
                            Spacer(minLength: 8)
                            SettingsNumberControl(value: Binding(get: { store.soundDuration }, set: store.setSoundDuration),
                                                  range: TimerStore.completionDelayRange, unit: "s", label: "Sound duration")
                                .disabled(!store.soundEnabled || !store.autoMute)
                            Toggle("", isOn: $store.autoMute).labelsHidden().accessibilityLabel("Limit sound duration").frame(width: 28)
                        }.frame(height: SettingsStyle.rowHeight).disabled(!store.soundEnabled)
                            .help("Mute the sound after this delay, keeping the finished timer visible.")
                        separator
                        HStack(spacing: SettingsStyle.controlGap) {
                            Text("Dismiss after")
                            Spacer(minLength: 8)
                            SettingsNumberControl(value: Binding(get: { store.autoStopDelay }, set: store.setAutoStopDelay),
                                                  range: TimerStore.completionDelayRange, unit: "s", label: "Auto-stop delay")
                                .disabled(!store.autoStop)
                            Toggle("", isOn: $store.autoStop).labelsHidden().accessibilityLabel("Auto stop finished timer").frame(width: 28)
                        }.frame(height: SettingsStyle.rowHeight)
                            .help("Dismiss the finished timer and silence its alarm after this delay.")
                    }
                    section("Floating display") {
                        Toggle("Show when a timer starts", isOn: $store.showFloatingOnStart).frame(height: SettingsStyle.rowHeight)
                        separator
                        HStack {
                            Text("Font size")
                            Spacer()
                            SettingsNumberControl(value: Binding(get: { store.floatingFontSize }, set: store.setFloatingFontSize),
                                                  range: TimerStore.floatingFontSizeRange, unit: "pt", label: "Floating font size")
                        }.frame(height: SettingsStyle.rowHeight)
                        separator
                        sliderRow("Opacity", value: Binding(get: { store.floatingOpacity }, set: store.setFloatingOpacity),
                                  range: TimerStore.floatingOpacityRange, label: "Floating display opacity")
                    }
                    section("Menu bar") {
                        HStack {
                            Text("Display")
                            Spacer()
                            menuBarPicker
                        }.frame(height: SettingsStyle.rowHeight)
                        separator
                        Toggle("Increase contrast", isOn: $store.contrast).frame(height: SettingsStyle.rowHeight)
                            .help("Strengthen the menu bar icon and timer panel outlines.")
                    }
                    section("General") {
                        Toggle("Launch at login", isOn: Binding(get: { store.loginEnabled }, set: { store.setLogin($0) }))
                            .frame(height: SettingsStyle.rowHeight)
                        if let error = store.loginError {
                            Text(error).font(SettingsStyle.helper)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .foregroundColor(secondary).fixedSize(horizontal: false, vertical: true)
                                .padding(.bottom, 8)
                        }
                    }
                    section("Updates") {
                        Toggle("Check GitHub daily for updates", isOn: $updates.automatic)
                            .frame(height: SettingsStyle.rowHeight)
                        separator
                        UpdateStatusRow(status: updates.status, check: updates.check)
                    }
                }.padding(.horizontal, 20).padding(.bottom, 20).id("settings-bottom")
            }
            .onChange(of: store.loginError) { error in
                if error != nil { proxy.scrollTo("settings-bottom", anchor: .bottom) }
            }
            .onAppear {
                if store.loginError != nil { proxy.scrollTo("settings-bottom", anchor: .bottom) }
            }
        }
    }

    private var shortcutSettings: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                section("Global shortcut", detail: "From any app") {
                    HStack {
                        Text("Open timer")
                        Spacer()
                        Button(shortcut.recording ? "Press keys…" : shortcut.binding?.label ?? "Set shortcut") {
                            shortcut.recording.toggle()
                        }
                        .help("Click to record a new shortcut")
                        if shortcut.binding != nil {
                            Button { shortcut.set(nil) } label: { Image(systemName: "xmark.circle") }
                                .buttonStyle(PomoTextButtonStyle()).accessibilityLabel("Disable global shortcut")
                        }
                        Button("Reset") { shortcut.set(.standard) }
                    }.frame(height: 34)
                    Text(shortcut.error ?? (shortcut.recording
                        ? "Press Control or Option with a letter or number. Esc cancels."
                        : "Click the shortcut to change it. Reset restores ⌃⌥T."))
                        .font(SettingsStyle.helper).foregroundColor(shortcut.error == nil ? secondary : colors.danger)
                        .frame(maxWidth: .infinity, alignment: .leading).fixedSize(horizontal: false, vertical: true)
                        .padding(.bottom, 6)
                }
                section("Timer panel", detail: "When open") {
                    shortcutRow("Start typed duration", "Return")
                    shortcutRow("Start, pause, resume or stop alarm", "Space")
                    separator
                    shortcutRow("Start preset by slot", "⌘1 – ⌘4")
                    shortcutRow("Start recent duration", "⌘R")
                    separator
                    shortcutRow("Restart original timer", "⇧⌘R")
                    shortcutRow("Cancel timer", "⌘⌫")
                    shortcutRow("Add 5 minutes", "⌘+")
                    shortcutRow("Subtract 5 minutes", "⌘−")
                    separator
                    shortcutRow("Toggle floating display", "⌘F")
                    shortcutRow("Close panel", "Esc")
                    shortcutRow("Open Settings", "⌘,")
                    shortcutRow("Quit Pomo", "⌘Q")
                }
                Text("Space works outside text entry. Adjusting time keeps a paused timer paused. Subtracting the remaining time finishes the timer.")
                    .font(SettingsStyle.helper).foregroundColor(secondary).fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 4)
            }.padding(.horizontal, 20).padding(.bottom, 20)
        }
        .onDisappear { shortcut.recording = false }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didResignKeyNotification)) { _ in
            shortcut.recording = false
        }
    }

    private func shortcutRow(_ title: String, _ keys: String) -> some View {
        HStack {
            Text(title)
            Spacer()
            Text(keys).font(.system(size: 12, weight: .medium))
                .padding(.horizontal, 6).padding(.vertical, 2)
                .background(RoundedRectangle(cornerRadius: 5).fill(ink.opacity(0.06)))
        }.frame(height: 27)
    }

    private func section<Content: View>(_ title: String, detail: String? = nil,
                                       @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack {
                Text(title).font(PopoverTypography.font(11, weight: .semibold))
                Spacer()
                if let detail { Text(detail).font(SettingsStyle.helper) }
            }.foregroundColor(secondary).padding(.horizontal, 4)
            VStack(spacing: 0, content: content)
                .padding(.horizontal, 12).padding(.vertical, 4)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(dark ? Color.white.opacity(0.05) : Color.white.opacity(0.55)))
                .overlay {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(ink.opacity(0.07), lineWidth: 1).allowsHitTesting(false)
                }
        }
    }
    private var separator: some View { Rectangle().fill(ink.opacity(0.06)).frame(height: 1) }
    private func sliderRow(_ title: String, value: Binding<Double>, range: ClosedRange<Double> = 0...1,
                           label: String, onEditingEnded: @escaping () -> Void = {}) -> some View {
        HStack(spacing: SettingsStyle.controlGap) {
            Text(title).frame(width: 66, alignment: .leading)
            SettingsSlider(value: value, range: range, label: label, onEditingEnded: onEditingEnded)
            Text("\(Int((value.wrappedValue * 100).rounded()))%")
                .font(SettingsStyle.label).monospacedDigit()
                .foregroundColor(secondary).frame(width: 34, alignment: .trailing)
        }.frame(height: SettingsStyle.rowHeight)
    }
    private var menuBarPicker: some View {
        HStack(spacing: 2) {
            menuBarOption("Icon", expanded: false)
            menuBarOption("Time", expanded: true)
        }
        .padding(2)
        .background(RoundedRectangle(cornerRadius: 8).fill(ink.opacity(0.05)))
    }
    private func menuBarOption(_ title: String, expanded: Bool) -> some View {
        Button { store.expanded = expanded } label: {
            Text(title).font(SettingsStyle.label)
                .frame(width: 48, height: 22)
                .background(RoundedRectangle(cornerRadius: 6)
                    .fill(store.expanded == expanded ? (dark ? Color.white.opacity(0.15) : Color.white) : .clear))
        }
        .buttonStyle(PomoTextButtonStyle())
        .accessibilityLabel("\(title) in menu bar").accessibilityValue(store.expanded == expanded ? "Selected" : "Not selected")
    }
}

private struct SettingsToggleStyle: ToggleStyle {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.isEnabled) private var enabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    func makeBody(configuration: Configuration) -> some View {
        Button { configuration.isOn.toggle() } label: {
            HStack(spacing: 0) {
                configuration.label
                Spacer(minLength: 0)
                Capsule()
                    .fill(configuration.isOn ? (scheme == .dark ? Color(white: 0.9) : Color(white: 0.1)) : Color.primary.opacity(0.12))
                    .frame(width: 28, height: 16)
                    .overlay(alignment: configuration.isOn ? .trailing : .leading) {
                        Circle().fill(configuration.isOn && scheme == .dark ? Color(white: 0.1) : .white)
                            .frame(width: 12, height: 12).padding(2)
                    }
            }.frame(minHeight: 28).contentShape(Rectangle())
        }
        .buttonStyle(PomoTextButtonStyle()).opacity(enabled ? 1 : SettingsStyle.disabledOpacity)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.14), value: configuration.isOn)
        .accessibilityValue(configuration.isOn ? "On" : "Off")
    }
}

private struct SettingsNumberControl: View {
    @Binding var value: Double
    var range: ClosedRange<Double>
    var unit: String
    var label: String
    @Environment(\.isEnabled) private var enabled
    var body: some View {
        HStack(spacing: 2) {
            adjust("minus", by: -1)
            TextField("", value: $value, format: .number.precision(.fractionLength(0)))
                .textFieldStyle(.plain).multilineTextAlignment(.center)
                .frame(width: 28).accessibilityLabel(label)
            Text(unit).font(SettingsStyle.helper).foregroundColor(.secondary)
            adjust("plus", by: 1)
        }
        .font(SettingsStyle.label).monospacedDigit()
        .frame(height: SettingsStyle.controlHeight)
        .background(RoundedRectangle(cornerRadius: 7).fill(Color.primary.opacity(0.04)))
        .opacity(enabled ? 1 : SettingsStyle.disabledOpacity)
        .help("\(Int(range.lowerBound))–\(Int(range.upperBound)) \(unit)")
    }
    private func adjust(_ image: String, by amount: Double) -> some View {
        let atLimit = amount > 0 ? value >= range.upperBound : value <= range.lowerBound
        return Button { value = min(range.upperBound, max(range.lowerBound, value + amount)) } label: {
            Image(systemName: image).font(.system(size: 9, weight: .medium))
                .frame(width: 24, height: SettingsStyle.controlHeight)
                .contentShape(Rectangle())
        }.buttonStyle(PomoTextButtonStyle()).foregroundColor(.secondary)
            .disabled(atLimit).opacity(enabled && atLimit ? SettingsStyle.disabledOpacity : 1)
            .accessibilityLabel("\(amount > 0 ? "Increase" : "Decrease") \(label)")
    }
}

private struct PresetEditor: View {
    @Binding var value: Int?
    var index: Int
    @State private var editing = false
    @State private var draft = ""
    @FocusState private var focused: Bool
    private let height: CGFloat = 36
    private let line = Color.primary.opacity(0.07)

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 9, style: .continuous)
        HStack(spacing: 0) {
            if editing {
                TextField("—", text: $draft).textFieldStyle(.plain).multilineTextAlignment(.center)
                    .font(PopoverTypography.font(draft.count >= 4 ? 10 : 14, weight: .medium))
                    .focused($focused).onSubmit(commit)
                    .onExitCommand { editing = false }
                    .onChange(of: focused) { if !$0 { commit() } }
                    .accessibilityLabel("Preset \(index + 1), minutes; leave blank to hide")
            } else {
                Button { draft = value.map(String.init) ?? ""; editing = true; focused = true } label: {
                    Text(value.map(String.init) ?? "—").foregroundColor(value == nil ? .secondary : .primary)
                        .lineLimit(1).minimumScaleFactor(0.6)
                        .padding(.horizontal, 2)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .contentShape(Rectangle())
                }.buttonStyle(PomoTextButtonStyle()).accessibilityLabel("Preset \(index + 1), " + (value.map { "\($0) minutes" } ?? "unused"))
            }
            VStack(spacing: 0) {
                arrow("chevron.up", change: 1)
                arrow("chevron.down", change: -1)
            }
            .foregroundColor(.primary.opacity(0.7))
            .background(Color.primary.opacity(0.025))
            .overlay(alignment: .leading) { line.frame(width: 1).allowsHitTesting(false) }
            .overlay { line.frame(height: 1).allowsHitTesting(false) }
        }
        .font(PopoverTypography.font(14, weight: .medium)).monospacedDigit()
        .frame(maxWidth: .infinity).frame(height: height)
        .background(Color.primary.opacity(0.018))
        .clipShape(shape)
        .overlay { shape.strokeBorder(focused ? Color.accentColor : line, lineWidth: 1).allowsHitTesting(false) }
        .onDisappear { if editing { commit() } }
        .help("Click to edit. Leave blank to hide this preset.")
        .contextMenu {
            Button("Clear preset") { editing = false; value = nil }.disabled(value == nil)
        }
    }
    private func commit() {
        guard editing else { return }
        let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.isEmpty { value = nil }
        else if let number = Int(text), number >= 0 { value = number == 0 ? nil : min(10080, number) }
        editing = false
    }
    private func arrow(_ name: String, change: Int) -> some View {
        Button { if editing { commit() }; let number = min(10080, max(0, (value ?? 0) + change)); value = number == 0 ? nil : number } label: {
            Image(systemName: name).font(.system(size: 8, weight: .semibold))
                .frame(width: 23, height: height / 2).contentShape(Rectangle())
        }.buttonStyle(PomoTextButtonStyle()).accessibilityLabel("\(change > 0 ? "Increase" : "Decrease") preset \(index + 1)")
    }
}

private struct SettingsSlider: View {
    @Binding var value: Double
    var range: ClosedRange<Double>
    var label: String
    var onEditingEnded: () -> Void = {}
    @Environment(\.isEnabled) private var enabled
    private var fraction: Double { (value - range.lowerBound) / (range.upperBound - range.lowerBound) }
    var body: some View {
        GeometryReader { proxy in
            let travel = max(1, proxy.size.width - 14)
            ZStack(alignment: .leading) {
                Capsule().fill(Color.primary.opacity(0.1)).frame(height: 3)
                Capsule().fill(Color.primary.opacity(0.75)).frame(width: 7 + fraction * travel, height: 3)
                Circle().fill(.white).frame(width: 14, height: 14)
                    .shadow(color: .black.opacity(0.15), radius: 1.5, y: 1)
                    .offset(x: fraction * travel)
            }
            .frame(height: proxy.size.height).contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { position in
                guard enabled else { return }
                let fraction = min(1, max(0, (position.location.x - 7) / travel))
                value = range.lowerBound + fraction * (range.upperBound - range.lowerBound)
            }.onEnded { _ in
                if enabled { onEditingEnded() }
            })
        }
        .frame(height: SettingsStyle.controlHeight)
        .accessibilityElement().accessibilityLabel(label)
        .accessibilityValue("\(Int((value * 100).rounded())) percent")
        .accessibilityAdjustableAction {
            guard enabled else { return }
            value = min(range.upperBound, max(range.lowerBound, value + ($0 == .increment ? 0.05 : -0.05)))
            onEditingEnded()
        }
    }
}
