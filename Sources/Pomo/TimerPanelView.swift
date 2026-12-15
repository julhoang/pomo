import AppKit
import SwiftUI
import TimerCore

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
            chip(DurationText.compact(store.recentDuration), icon: "clock.arrow.circlepath", recent: true,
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
            Button("Recent (\(DurationText.compact(store.recentDuration)))") {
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
                return DurationText.expanded(seconds) + " · ends " + clock(now.addingTimeInterval(seconds))
            }
        }
        if store.phase == .finished {
            guard let end = store.countdown.finishedAt ?? store.completionStartedAt else { return "Finished" }
            return "Finished at " + clock(end)
        }
        if store.phase == .paused { return DurationText.expanded(store.countdown.totalDuration) + " · paused" }
        return DurationText.expanded(store.countdown.totalDuration) + " · ends " + clock(store.countdown.deadline ?? Date())
    }
    private func clock(_ date: Date) -> String { date.formatted(date: .omitted, time: .shortened) }
    private func start() {
        let now = Date()
        guard let seconds = Countdown.parse(draft, now: now) else { return }
        store.startDuration(seconds, at: now)
    }
    private func primary() { if idle { start() } else { store.primary() } }
}
