import Foundation

/// Retain this token for the lifetime of the scheduled callback.
final class MainRunLoopTimer {
    private let timer: Timer

    @MainActor
    init(fire: Date, interval: TimeInterval = 0, tolerance: TimeInterval = 0,
         action: @escaping @MainActor @Sendable () -> Void) {
        timer = Timer(fire: fire, interval: interval, repeats: interval > 0) { _ in
            // Only the main run loop below can fire this timer.
            MainActor.assumeIsolated { action() }
        }
        timer.tolerance = tolerance
        RunLoop.main.add(timer, forMode: .common)
    }

    deinit { timer.invalidate() }
}
