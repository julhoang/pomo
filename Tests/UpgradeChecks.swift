import Foundation
import TimerCore

@main
@MainActor
struct UpgradeChecks {
    private static let prefix = "app.pomo.upgrade-checks."

    static func main() throws {
        let args = CommandLine.arguments
        if args.count == 1 {
            try runUpgrade()
            return
        }
        precondition(args.count == 3 && args[1].hasPrefix(prefix))
        let defaults = UserDefaults(suiteName: args[1])!
        switch args[2] {
        case "upgrade": checkPaused(defaults, firstLaunch: true)
        case "reopen": checkPaused(defaults, firstLaunch: false)
        case "quit": checkQuit(defaults)
        case "recovery": checkRecovery(defaults)
        case "repair": checkRepair(defaults)
        default: preconditionFailure("Unknown upgrade step")
        }
        precondition(defaults.synchronize(), "Could not flush test preferences")
    }

    static func runUpgrade() throws {
        let suite = prefix + UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }

        // Pin the v1.1.1 wire format independently of today's Codable and settings writers.
        let paused = #"{"phase":"paused","duration":600,"remaining":425.5,"adjustedDuration":900}"#
        let cached = #"{"tag_name":"v1.1.3","draft":false,"prerelease":false,"assets":[{"name":"Pomo.dmg"}]}"#
        defaults.setPersistentDomain([
            "countdown": Data(paused.utf8), "recentDuration": 91.0, "presets": [7, 0, 35, 60],
            "volume": 0.25, "alarmSound": "Zen", "soundEnabled": false, "autoMute": false,
            "soundDuration": 5.0, "autoStop": false, "autoStopDelay": 10.0,
            "floating": false, "showFloatingOnStart": false, "floatingOpacity": 0.75,
            "floatingFontSize": 36.0, "expanded": false, "contrast": false,
            "automaticUpdates": false, "latestRelease": Data(cached.utf8), "dismissedUpdate": "1.1.3"
        ], forName: suite)
        precondition(defaults.synchronize(), "Could not seed test preferences")

        for step in ["upgrade", "reopen", "quit", "recovery", "repair"] {
            let process = Process()
            process.executableURL = URL(fileURLWithPath: CommandLine.arguments[0])
            process.arguments = [suite, step]
            try process.run()
            process.waitUntilExit()
            if process.terminationStatus != 0 {
                throw NSError(domain: "UpgradeChecks", code: Int(process.terminationStatus),
                              userInfo: [NSLocalizedDescriptionKey: "Failed upgrade step: \(step)"])
            }
        }
    }

    static func restoredStore(_ defaults: UserDefaults) -> TimerStore {
        let store = TimerStore(defaults: defaults, automaticallyTicks: false, soundPlaybackEnabled: false)
        precondition(store.recentDuration == 91 && store.presets == [7, nil, 35, 60], "Lost preset or recent timer")
        precondition(store.alarmSound == .zen && !store.soundEnabled && store.volume == 0.25)
        precondition(!store.autoMute && store.soundDuration == 5 && !store.autoStop && store.autoStopDelay == 10)
        precondition(!store.expanded && !store.contrast && !store.floating && !store.showFloatingOnStart)
        precondition(store.floatingFontSize == 36)
        return store
    }

    static func checkPaused(_ defaults: UserDefaults, firstLaunch: Bool) {
        let store = restoredStore(defaults)
        let timer = store.countdown
        precondition(timer.phase == .paused && timer.deadline == nil && timer.duration == 600)
        precondition(timer.remaining == (firstLaunch ? 425.5 : 485.5), "Paused interval changed across launches")
        precondition(timer.totalDuration == (firstLaunch ? 900 : 960), "Lost adjusted progress")
        precondition(store.floatingOpacity == (firstLaunch ? 0.75 : 0.5))

        let updates = UpdateChecker(defaults: defaults, installed: "1.1.3") {
            preconditionFailure("Upgrade checks must stay offline")
        }
        precondition(!updates.automatic && updates.dismissed == "1.1.3")
        updates.start()
        precondition(updates.result == .current && updates.panelOffer == nil, "Offered an already installed update")

        if firstLaunch {
            store.adjust(by: 60)
            store.setFloatingOpacity(0.5)
            store.prepareForQuit()
            print("PASS upgrade: legacy paused timer, settings and cached update")
        } else {
            store.primary()
            precondition(store.phase == .running && store.countdown.deadline != nil && !store.floating)
            store.prepareForQuit()
            print("PASS upgrade: edited timer and preferences persist across processes")
        }
    }

    static func checkQuit(_ defaults: UserDefaults) {
        let store = restoredStore(defaults)
        precondition(store.phase == .idle && store.countdown.deadline == nil)
        precondition(store.countdown.duration == 600 && store.countdown.remaining == 600)
        precondition(store.floatingOpacity == 0.5)
        print("PASS upgrade: clean quit clears the running deadline and retains settings")
    }

    static func checkRecovery(_ defaults: UserDefaults) {
        // A crash can leave a running snapshot. JSONEncoder dates use the 2001 reference epoch.
        let running = #"{"phase":"running","duration":600,"remaining":600,"deadline":1600.25}"#
        defaults.set(Data(running.utf8), forKey: "countdown")
        defaults.set(Date(timeIntervalSinceReferenceDate: 100), forKey: "completionStartedAt")
        let snapshots = TimerPersistence(defaults: defaults)
        let deadline = Date(timeIntervalSinceReferenceDate: 1600.25)
        let runningState = snapshots.load(at: Date(timeIntervalSinceReferenceDate: 1300))
        precondition(runningState?.countdown.phase == .running && runningState?.countdown.deadline == deadline)
        precondition(runningState?.countdown.remaining == 300.25, "Used stale time instead of the saved deadline")
        let expired = snapshots.load(at: deadline.addingTimeInterval(60))
        precondition(expired?.countdown.phase == .finished && expired?.countdown.finishedAt == deadline)
        precondition(expired?.completionStart == nil, "Reused a previous alarm's completion time")
        print("PASS upgrade: interrupted countdown retains its exact deadline and expires while closed")

        defaults.set(Data("{".utf8), forKey: "countdown")
        let recovered = restoredStore(defaults)
        precondition(recovered.phase == .idle && recovered.completionStartedAt == nil)
        recovered.preset(7)
        recovered.primary()
        precondition(recovered.phase == .paused)
        recovered.prepareForQuit()
    }

    static func checkRepair(_ defaults: UserDefaults) {
        let store = restoredStore(defaults)
        precondition(store.phase == .paused && store.countdown.duration == 420)
        precondition(defaults.object(forKey: "completionStartedAt") == nil)
        print("PASS upgrade: damaged timer data can be replaced without losing settings")
    }
}
