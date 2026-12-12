import AppKit

extension Notification.Name {
    static let showPomo = Notification.Name("app.pomo.mac.show")
}

let application = NSApplication.shared
let validationMode = CommandLine.arguments.contains("--smoke") || CommandLine.arguments.contains("--render")
if !validationMode,
   let existing = NSRunningApplication.runningApplications(withBundleIdentifier: "app.pomo.mac")
    .first(where: { $0.processIdentifier != ProcessInfo.processInfo.processIdentifier }) {
    DistributedNotificationCenter.default().postNotificationName(.showPomo, object: nil, userInfo: nil, deliverImmediately: true)
    existing.activate(options: [.activateIgnoringOtherApps])
    exit(0)
}
let delegate = AppDelegate()
application.delegate = delegate
application.run()
