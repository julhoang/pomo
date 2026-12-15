import Foundation
import Darwin

@MainActor
enum TimerBenchmark {
    private static func usage() -> (cpu: Double, wakeups: UInt64, peak: Double) {
        var stats = rusage()
        precondition(getrusage(RUSAGE_SELF, &stats) == 0)
        var info = rusage_info_v2()
        let result = withUnsafeMutablePointer(to: &info) { pointer in
            pointer.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) {
                proc_pid_rusage(getpid(), RUSAGE_INFO_V2, $0)
            }
        }
        precondition(result == 0)
        let cpu = Double(stats.ru_utime.tv_sec + stats.ru_stime.tv_sec)
            + Double(stats.ru_utime.tv_usec + stats.ru_stime.tv_usec) / 1e6
        return (cpu, info.ri_interrupt_wkups, Double(stats.ru_maxrss) / 1048576)
    }

    static func run(_ store: TimerStore) {
        print("POMO_READY")
        fflush(stdout)
        var metrics: [String: Double] = [:]
        func sample(_ phase: String) {
            RunLoop.main.run(until: Date().addingTimeInterval(1))
            let start = ProcessInfo.processInfo.systemUptime
            let before = usage()
            RunLoop.main.run(until: Date().addingTimeInterval(5))
            let after = usage()
            let duration = ProcessInfo.processInfo.systemUptime - start
            metrics[phase + "_cpu_pct"] = 100 * (after.cpu - before.cpu) / duration
            metrics[phase + "_wakeups_s"] = Double(after.wakeups - before.wakeups) / duration
        }

        sample("idle")
        store.startDuration(60)
        sample("running")
        store.primary()
        precondition(store.phase == .paused)
        sample("paused")
        store.cancel()
        var finished: Date?
        store.onFinish = { finished = Date() }
        store.startDuration(2)
        let deadline = store.countdown.deadline!
        RunLoop.main.run(until: deadline.addingTimeInterval(2))
        guard let finished else { fatalError("Timer did not expire within two seconds of its deadline") }
        metrics["expiry_ms"] = abs(finished.timeIntervalSince(deadline)) * 1000
        metrics["peak_mib"] = usage().peak
        let data = try! JSONEncoder().encode(metrics)
        print(String(decoding: data, as: UTF8.self))
        fflush(stdout)
    }
}
