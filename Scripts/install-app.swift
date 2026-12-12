import AppKit
import Darwin
import Foundation

// Stage on the destination volume so an update can swap whole bundles atomically.
let files = FileManager.default
let source = URL(fileURLWithPath: "dist/Pomo.app")
let applications = URL(fileURLWithPath: "/Applications", isDirectory: true)
let destination = applications.appendingPathComponent("Pomo.app")
let force = CommandLine.arguments.dropFirst().contains("--force")

let bundleID = "io.github.julhoang.pomo"
let developmentID = "app.pomo.mac"

func quitInstalledPomo(identifier: String) throws {
    func waitForExit(_ app: NSRunningApplication) -> Bool {
        let deadline = Date().addingTimeInterval(3)
        while !app.isTerminated && deadline.timeIntervalSinceNow > 0 {
            RunLoop.current.run(until: Date().addingTimeInterval(0.05))
        }
        return app.isTerminated
    }

    let apps = NSRunningApplication.runningApplications(withBundleIdentifier: identifier)
    for app in apps where app.bundleURL?.standardizedFileURL.path == destination.path {
        print("Quitting \(destination.path)…")
        app.terminate()
        if !waitForExit(app) {
            app.forceTerminate()
            guard waitForExit(app) else {
                throw InstallError("Pomo is still running. Quit it and retry.")
            }
        }
    }
}

func checkedIdentifier(_ app: URL, allowDevelopment: Bool = false) throws -> String {
    let info = app.appendingPathComponent("Contents/Info.plist")
    let data = try Data(contentsOf: info)
    let plist = try PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any]
    guard let identifier = plist?["CFBundleIdentifier"] as? String,
          identifier == bundleID || (allowDevelopment && identifier == developmentID) else {
        throw InstallError("Unexpected bundle identifier at \(app.path)")
    }
    return identifier
}

struct InstallError: LocalizedError {
    let errorDescription: String?
    init(_ message: String) { errorDescription = message }
}

do {
    _ = try checkedIdentifier(source)
    let staging = applications.appendingPathComponent(".pomo-install-\(UUID().uuidString)")
    try files.createDirectory(at: staging, withIntermediateDirectories: false)
    defer { try? files.removeItem(at: staging) }
    let candidate = staging.appendingPathComponent("Pomo.app")
    try files.copyItem(at: source, to: candidate)
    let verify = Process()
    verify.executableURL = URL(fileURLWithPath: "/usr/bin/codesign")
    verify.arguments = ["--verify", "--strict", candidate.path]
    try verify.run()
    verify.waitUntilExit()
    guard verify.terminationStatus == 0 else { throw InstallError("Signature verification failed") }

    if files.fileExists(atPath: destination.path) {
        guard try destination.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink == false else {
            throw InstallError("Refusing to replace a symlink at \(destination.path)")
        }
        let installedID = try checkedIdentifier(destination, allowDevelopment: true)
        if force { try quitInstalledPomo(identifier: installedID) }
        guard renamex_np(candidate.path, destination.path, UInt32(RENAME_SWAP)) == 0 else {
            throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
        }
    } else {
        try files.moveItem(at: candidate, to: destination)
    }
    let nextStep = force ? "Open Pomo from Finder." : "If Pomo is running, quit and reopen it from Finder."
    print("Installed \(destination.path). \(nextStep)")
} catch {
    fputs("Could not install Pomo: \(error.localizedDescription)\n", stderr)
    exit(1)
}
