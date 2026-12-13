import Foundation
import Combine
import TimerCore

@MainActor
final class UpdateChecker: ObservableObject {
    static let shared = UpdateChecker()
    private let defaults = UserDefaults.standard
    private let installed = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
    private var timer: Timer?
    @Published private(set) var download: URL?
    @Published private(set) var version = ""
    @Published private(set) var checking = false
    @Published private(set) var status = ""
    @Published var automatic = UserDefaults.standard.object(forKey: "automaticUpdates") as? Bool ?? true {
        didSet {
            defaults.set(automatic, forKey: "automaticUpdates")
            schedule()
        }
    }
    @Published var dismissed = UserDefaults.standard.string(forKey: "dismissedUpdate") ?? "" {
        didSet { defaults.set(dismissed, forKey: "dismissedUpdate") }
    }

    func start() {
        if let data = defaults.data(forKey: "latestRelease") { try? apply(data) }
        schedule()
    }

    private func schedule() {
        timer?.invalidate()
        guard automatic, installed != nil, !checking else { return }
        let last = defaults.object(forKey: "lastUpdateCheck") as? Date ?? .distantPast
        let delay = min(86400, max(1, 86400 + last.timeIntervalSinceNow))
        timer = Timer.scheduledTimer(withTimeInterval: delay, repeats: false) { _ in
            Task { @MainActor in
                if self.automatic { self.check() }
            }
        }
    }

    private func apply(_ data: Data) throws {
        guard let installed else { throw URLError(.unknown) }
        let release = try JSONDecoder().decode(PomoRelease.self, from: data)
        download = try release.download(after: installed)
        version = release.version
        status = download == nil ? "Pomo is up to date." : ""
    }

    func check() {
        guard !checking else { return }
        checking = true
        timer?.invalidate()
        Task {
            defer {
                defaults.set(Date(), forKey: "lastUpdateCheck")
                checking = false
                schedule()
            }
            do {
                let url = URL(string: "https://api.github.com/repos/julhoang/pomo/releases/latest")!
                var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 15)
                request.setValue("Pomo", forHTTPHeaderField: "User-Agent")
                request.httpShouldHandleCookies = false
                let (data, response) = try await URLSession.shared.data(for: request)
                guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
                try apply(data)
                defaults.set(data, forKey: "latestRelease")
            } catch {
                status = "Couldn’t check for updates."
            }
        }
    }
}
