import SwiftUI

struct SettingsToggleStyle: ToggleStyle {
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

struct SettingsNumberControl: View {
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

struct PresetEditor: View {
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
        else if let number = Int(text), number >= 0 { value = TimerStore.normalizedPreset(number) }
        editing = false
    }
    private func arrow(_ name: String, change: Int) -> some View {
        Button {
            if editing { commit() }
            value = TimerStore.normalizedPreset((value ?? 0) + change)
        } label: {
            Image(systemName: name).font(.system(size: 8, weight: .semibold))
                .frame(width: 23, height: height / 2).contentShape(Rectangle())
        }.buttonStyle(PomoTextButtonStyle()).accessibilityLabel("\(change > 0 ? "Increase" : "Decrease") preset \(index + 1)")
    }
}

struct SettingsSlider: View {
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
