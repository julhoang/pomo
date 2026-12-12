import Darwin
import Foundation

// Stage on the destination volume so an update can swap whole bundles atomically.
let files = FileManager.default
let source = URL(fileURLWithPath: "dist/Pomo.app")
let applications = URL(fileURLWithPath: "/Applications", isDirectory: true)
let destination = applications.appendingPathComponent("Pomo.app")

func checkIdentity(_ app: URL) throws {
    let info = app.appendingPathComponent("Contents/Info.plist")
    let data = try Data(contentsOf: info)
    let plist = try PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any]
    guard plist?["CFBundleIdentifier"] as? String == "app.pomo.mac" else {
        throw InstallError("Unexpected bundle identifier at \(app.path)")
    }
}

struct InstallError: LocalizedError {
    let errorDescription: String?
    init(_ message: String) { errorDescription = message }
}

do {
    try checkIdentity(source)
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
        try checkIdentity(destination)
        guard renamex_np(candidate.path, destination.path, UInt32(RENAME_SWAP)) == 0 else {
            throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
        }
    } else {
        try files.moveItem(at: candidate, to: destination)
    }
    print("Installed \(destination.path). If Pomo is running, quit and reopen it from Finder.")
} catch {
    fputs("Could not install Pomo: \(error.localizedDescription)\n", stderr)
    exit(1)
}
