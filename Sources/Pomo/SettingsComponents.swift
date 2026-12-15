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
    let result: UpdateChecker.Result
    let request: UpdateChecker.Request
    let check: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            if case let .available(offer) = result {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Pomo \(offer.version) is available")
                        .font(PopoverTypography.font(12, weight: .medium))
                    if request == .failed {
                        Button("Check failed. Try again", action: check)
                            .font(SettingsStyle.helper).buttonStyle(.link)
                    } else {
                        Text(request == .checking ? "Checking for updates…" : "Restart required after update")
                            .font(SettingsStyle.helper)
                            .foregroundColor(colors.muted)
                    }
                }
                Spacer(minLength: 0)
                Link("Update Now", destination: offer.download)
                    .buttonStyle(UpdateButtonStyle(primary: true))
                    .help("Download the Pomo disk image from GitHub to install manually.")
            } else {
                if request == .checking {
                    ProgressView().controlSize(.small).accessibilityHidden(true)
                }
                Text(message).foregroundColor(request == .failed ? colors.danger : colors.muted)
                Spacer(minLength: 0)
                Button(request == .failed ? "Try Again" : "Check Now", action: check)
                    .buttonStyle(UpdateButtonStyle())
                    .disabled(request == .checking)
            }
        }
        .font(PopoverTypography.font(11, weight: .regular))
        .frame(minHeight: 42)
    }

    private var message: String {
        switch request {
        case .checking: return "Checking for updates…"
        case .failed: return "Couldn’t check for updates"
        case .idle: return result == .current ? "You’re up to date" : "Not checked yet"
        }
    }
}
