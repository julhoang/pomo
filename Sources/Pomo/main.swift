import AppKit

extension Notification.Name {
    static let showPomo = Notification.Name("io.github.julhoang.pomo.show")
}

let application = NSApplication.shared
let benchmarking = CommandLine.arguments.contains("--benchmark")
let validationMode = benchmarking || CommandLine.arguments.contains("--smoke") || CommandLine.arguments.contains("--render")
if !validationMode,
   let existing = NSRunningApplication.runningApplications(withBundleIdentifier: "io.github.julhoang.pomo")
    .first(where: { $0.processIdentifier != ProcessInfo.processInfo.processIdentifier }) {
    DistributedNotificationCenter.default().postNotificationName(.showPomo, object: nil, userInfo: nil, deliverImmediately: true)
    existing.activate(options: [.activateIgnoringOtherApps])
    exit(0)
}
let delegate = MainActor.assumeIsolated { AppDelegate() }
application.delegate = delegate
application.run()
