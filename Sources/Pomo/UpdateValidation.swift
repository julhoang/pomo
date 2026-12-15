import Foundation

@MainActor
enum UpdateValidation {
    static func run() {
        let suite = "app.pomo.update-checks"
        let defaults = ValidationDefaults.make(suite)
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(false, forKey: "automaticUpdates")
        func release(_ version: String) -> Data {
            Data(#"{"tag_name":"v\#(version)","draft":false,"prerelease":false,"assets":[{"name":"Pomo.dmg"}]}"#.utf8)
        }
        defaults.set(release("1.2.0"), forKey: "latestRelease")
        var attempts = 0
        let checker = UpdateChecker(defaults: defaults, installed: "1.1.2") {
            attempts += 1
            if attempts == 1 { throw URLError(.notConnectedToInternet) }
            return release(attempts == 2 ? "1.3.0" : "1.1.2")
        }
        func refresh() {
            checker.check()
            precondition(checker.request == .checking)
            let timeout = Date().addingTimeInterval(2)
            while checker.request == .checking && Date() < timeout {
                RunLoop.main.run(until: Date().addingTimeInterval(0.01))
            }
            precondition(checker.request != .checking)
        }
        checker.start()
        guard let cached = checker.panelOffer else { preconditionFailure("Missing cached offer") }
        refresh()
        precondition(checker.request == .failed && checker.result == .available(cached))
        precondition(checker.panelOffer == cached)
        checker.dismissed = cached.version
        precondition(checker.panelOffer == nil && checker.result == .available(cached))
        refresh()
        guard let newer = checker.panelOffer else { preconditionFailure("Retry did not refresh the offer") }
        precondition(newer.version == "1.3.0" && checker.result == .available(newer) && checker.request == .idle)
        refresh()
        precondition(checker.result == .current && checker.panelOffer == nil)
        print("PASS cached update, offline retry, panel dismissal and Settings availability")
    }
}
