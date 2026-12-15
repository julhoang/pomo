import AppKit
import SwiftUI
import TimerCore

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
                            SettingsNumberControl(value: Binding(get: { store.soundDuration }, set: { store.setSoundDuration($0) }),
                                                  range: TimerStore.completionDelayRange, unit: "s", label: "Sound duration")
                                .disabled(!store.soundEnabled || !store.autoMute)
                            Toggle("", isOn: $store.autoMute).labelsHidden().accessibilityLabel("Limit sound duration").frame(width: 28)
                        }.frame(height: SettingsStyle.rowHeight).disabled(!store.soundEnabled)
                            .help("Mute the sound after this delay, keeping the finished timer visible.")
                        separator
                        HStack(spacing: SettingsStyle.controlGap) {
                            Text("Dismiss after")
                            Spacer(minLength: 8)
                            SettingsNumberControl(value: Binding(get: { store.autoStopDelay }, set: { store.setAutoStopDelay($0) }),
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
                            SettingsNumberControl(value: Binding(get: { store.floatingFontSize }, set: { store.setFloatingFontSize($0) }),
                                                  range: TimerStore.floatingFontSizeRange, unit: "pt", label: "Floating font size")
                        }.frame(height: SettingsStyle.rowHeight)
                        separator
                        sliderRow("Opacity", value: Binding(get: { store.floatingOpacity }, set: { store.setFloatingOpacity($0) }),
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
                        UpdateStatusRow(result: updates.result, request: updates.request, check: updates.check)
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
