import Foundation

/// Schedule just the next displayed second. A nil deadline cancels any pending tick.
@MainActor
final class TimerScheduler {
    private var ticker: MainRunLoopTimer?

    func schedule(deadline: Date?, tick: @escaping @MainActor @Sendable () -> Void) {
        ticker = nil
        guard let deadline else { return }
        let remaining = max(0, deadline.timeIntervalSinceNow)
        let fireDate = deadline.addingTimeInterval(-max(0, ceil(remaining) - 1))
        ticker = MainRunLoopTimer(fire: fireDate, tolerance: fireDate == deadline ? 0 : 0.05, action: tick)
    }
}
