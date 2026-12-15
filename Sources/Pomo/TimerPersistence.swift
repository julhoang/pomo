import Foundation
import TimerCore

/// Keep both existing defaults keys readable across upgrades.
struct TimerPersistence {
    let defaults: UserDefaults

    func load(at now: Date = Date()) -> (countdown: Countdown, completionStart: Date?)? {
        guard let data = defaults.data(forKey: "countdown"),
              var saved = try? JSONDecoder().decode(Countdown.self, from: data),
              Self.canRestore(saved, at: now) else { return nil }
        // A running timer that expired while closed gets a fresh alarm on launch.
        let start = saved.phase == .finished ? defaults.object(forKey: "completionStartedAt") as? Date : nil
        saved.tick(at: now)
        return (saved, start.flatMap { $0 <= now ? $0 : nil })
    }

    func save(_ timer: Countdown, completionStart: Date?) {
        guard let data = try? JSONEncoder().encode(timer) else { return }
        defaults.set(data, forKey: "countdown")
        if let completionStart {
            defaults.set(completionStart, forKey: "completionStartedAt")
        } else {
            defaults.removeObject(forKey: "completionStartedAt")
        }
    }

    // Codable verifies field types, but a running snapshot also needs a usable deadline.
    private static func canRestore(_ timer: Countdown, at now: Date) -> Bool {
        guard (1...Countdown.maximumDuration).contains(timer.duration),
              (0...Countdown.maximumDuration).contains(timer.remaining),
              timer.totalDuration >= 0, timer.totalDuration < Double(Int.max),
              (timer.phase == .running) == (timer.deadline != nil),
              (timer.phase == .finished) == (timer.remaining == 0) else { return false }
        if let deadline = timer.deadline, deadline.timeIntervalSince(now) > Countdown.maximumDuration { return false }
        return timer.phase == .finished || timer.totalDuration > 0
    }
}
