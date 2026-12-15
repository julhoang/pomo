import SwiftUI

@MainActor
enum SettingsStyle {
    static let rowHeight: CGFloat = 32
    static let controlGap: CGFloat = 10
    static let controlHeight: CGFloat = 24
    static let disabledOpacity = 0.55
    static let body = PopoverTypography.font(12, weight: .regular)
    static let label = PopoverTypography.font(11, weight: .medium)
    static let helper = PopoverTypography.font(10, weight: .regular)
}

struct UpdateButtonStyle: ButtonStyle {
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
