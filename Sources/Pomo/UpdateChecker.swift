import Foundation
import Combine
import TimerCore

@MainActor
final class UpdateChecker: ObservableObject {
    static let shared = UpdateChecker()
    struct Offer: Equatable {
        let version: String
        let download: URL
    }

    enum Result: Equatable {
        case unchecked, current
        case available(Offer)
    }

    enum Request: Equatable { case idle, checking, failed }

    private let defaults: UserDefaults
    private let installed: String?
    private let fetch: @MainActor () async throws -> Data
    private var timer: MainRunLoopTimer?
    @Published private(set) var result: Result = .unchecked
    @Published private(set) var request: Request = .idle
    @Published var automatic: Bool {
        didSet {
            defaults.set(automatic, forKey: "automaticUpdates")
            schedule()
        }
    }
    @Published var dismissed: String {
        didSet { defaults.set(dismissed, forKey: "dismissedUpdate") }
    }

    var panelOffer: Offer? {
        guard case let .available(offer) = result, offer.version != dismissed else { return nil }
        return offer
    }

    init(defaults: UserDefaults = .standard,
         installed: String? = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String,
         fetch: @escaping @MainActor () async throws -> Data = { try await UpdateChecker.fetchRelease() }) {
        self.defaults = defaults
        self.installed = installed
        self.fetch = fetch
        automatic = defaults.object(forKey: "automaticUpdates") as? Bool ?? true
        dismissed = defaults.string(forKey: "dismissedUpdate") ?? ""
    }

    func start() {
        if let data = defaults.data(forKey: "latestRelease") { try? apply(data) }
        schedule()
    }

    private func schedule() {
        timer = nil
        guard automatic, installed != nil, request != .checking else { return }
        let last = defaults.object(forKey: "lastUpdateCheck") as? Date ?? .distantPast
        let delay = min(86400, max(1, 86400 + last.timeIntervalSinceNow))
        timer = MainRunLoopTimer(fire: Date().addingTimeInterval(delay)) { [weak self] in
            self?.check()
        }
    }

    private func apply(_ data: Data) throws {
        guard let installed else { throw URLError(.unknown) }
        let release = try JSONDecoder().decode(PomoRelease.self, from: data)
        if let url = try release.download(after: installed) {
            result = .available(Offer(version: release.version, download: url))
        } else {
            result = .current
        }
    }

    func check() {
        guard request != .checking else { return }
        request = .checking
        timer = nil
        Task {
            do {
                let data = try await fetch()
                try apply(data)
                defaults.set(data, forKey: "latestRelease")
                request = .idle
            } catch {
                // Preserve the last successful result in both the panel and Settings.
                request = .failed
            }
            defaults.set(Date(), forKey: "lastUpdateCheck")
            schedule()
        }
    }

    private static func fetchRelease() async throws -> Data {
        let url = URL(string: "https://api.github.com/repos/julhoang/pomo/releases/latest")!
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 15)
        request.setValue("Pomo", forHTTPHeaderField: "User-Agent")
        request.httpShouldHandleCookies = false
        let (data, response) = try await URLSession.shared.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        return data
    }
}
