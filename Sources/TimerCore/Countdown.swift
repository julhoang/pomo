import Foundation

public struct Countdown: Codable, Equatable {
    public enum Phase: String, Codable { case idle, running, paused, finished }
    public static let maximumDuration: TimeInterval = 7 * 24 * 60 * 60
    public private(set) var phase: Phase = .idle
    public private(set) var duration: TimeInterval = 25 * 60
    private var adjustedDuration: TimeInterval?
    public var totalDuration: TimeInterval { adjustedDuration ?? duration }
    public var remainingFraction: Double {
        guard totalDuration > 0 else { return 0 }
        return min(1, max(0, remaining / totalDuration))
    }
    public private(set) var remaining: TimeInterval = 25 * 60
    public private(set) var deadline: Date?
    // The alarm may start later if the Mac was asleep at the deadline.
    public private(set) var finishedAt: Date?

    public init() {}

    // Keep the first deadline exact. Restart and recent use the whole seconds shown to the user.
    public init?(runningFor seconds: TimeInterval, at now: Date) {
        guard seconds > 0, seconds <= Self.maximumDuration else { return nil }
        duration = ceil(seconds)
        // Progress uses the precise first interval, including subsecond deadlines.
        if seconds != duration { adjustedDuration = seconds }
        remaining = seconds
        start(at: now)
    }

    public mutating func select(_ seconds: TimeInterval) {
        guard (phase == .idle || phase == .paused), seconds.isFinite else { return }
        phase = .idle
        deadline = nil
        duration = min(Self.maximumDuration, max(1, seconds.rounded()))
        adjustedDuration = nil
        remaining = duration
    }

    public mutating func start(at now: Date = Date()) {
        guard phase == .idle || phase == .paused else { return }
        deadline = now.addingTimeInterval(remaining)
        phase = .running
    }

    public mutating func tick(at now: Date = Date()) {
        guard phase == .running, let deadline else { return }
        remaining = max(0, deadline.timeIntervalSince(now))
        if remaining == 0 {
            finishedAt = deadline
            phase = .finished
            self.deadline = nil
        }
    }

    public mutating func adjust(by seconds: TimeInterval, at now: Date = Date()) {
        guard seconds.isFinite else { return }
        tick(at: now)
        guard phase == .running || phase == .paused else { return }
        let next = min(Self.maximumDuration, max(0, remaining + seconds))
        // A backward clock correction can put the deadline farther away than
        // the original duration. Never carry negative elapsed time into an edit.
        let elapsed = max(0, totalDuration - remaining)
        adjustedDuration = elapsed + next
        remaining = next
        if next == 0 {
            phase = .finished
            finishedAt = now
            deadline = nil
        } else if phase == .running {
            deadline = now.addingTimeInterval(next)
        }
    }

    public mutating func pause(at now: Date = Date()) {
        guard phase == .running else { return }
        tick(at: now)
        guard phase == .running else { return }
        // A paused snapshot must fit the same range as a newly selected timer.
        remaining = min(remaining, Self.maximumDuration)
        if remaining > totalDuration { adjustedDuration = remaining }
        phase = .paused
        deadline = nil
    }

    public mutating func restart(at now: Date = Date()) {
        finishedAt = nil
        adjustedDuration = nil
        remaining = duration
        deadline = now.addingTimeInterval(duration)
        phase = .running
    }

    public mutating func cancel() {
        phase = .idle
        finishedAt = nil
        adjustedDuration = nil
        remaining = duration
        deadline = nil
    }

    public static func formatted(_ seconds: TimeInterval) -> String {
        let value = seconds.isFinite ? Int(ceil(min(max(seconds, 0), maximumDuration))) : 0
        if value >= 3600 {
            return String(format: "%d:%02d:%02d", value / 3600, value / 60 % 60, value % 60)
        }
        return String(format: "%02d:%02d", value / 60, value % 60)
    }

    private static let hourUnit = #"h(?:rs?|ours?)?"#
    private static let minuteUnit = #"m(?:ins?|inutes?)?"#
    private static let secondUnit = #"s(?:ecs?|econds?)?"#
    private static let quantity = try! NSRegularExpression(
        pattern: #"^(\d+(?:\.\d+)?)\s*(\#(secondUnit)|\#(minuteUnit)|\#(hourUnit))?$"#
    )
    private static let hoursMinutes = try! NSRegularExpression(
        pattern: #"^(\d+)\s*\#(hourUnit)\s*(\d+)\s*(?:\#(minuteUnit))?$"#
    )
    // Match plain minutes and hoursMinutes first so only a minute unit implies trailing seconds.
    private static let durationWithSeconds = try! NSRegularExpression(
        pattern: #"^(?:(\d+)\s*\#(hourUnit)\s*)?(?:(\d+)\s*\#(minuteUnit)\s*)?(\d+)(?:\s*\#(secondUnit))?$"#
    )
    private static let endTime = try! NSRegularExpression(pattern: #"^until\s+(\d{1,2})(?::(\d{2}))?\s*(am|pm)?$"#)

    // A 24-hour deadline needs minutes. A 12-hour deadline can end with am or pm.
    private static let partialEndTime = try! NSRegularExpression(
        pattern: #"^until\s+(?:(?:[01]?\d|2[0-3])(?::[0-5]?)?|(?:0?[1-9]|1[0-2])(?::[0-5][0-9])?\s*[ap])$"#
    )

    public static func isIncompleteEndTime(_ text: String) -> Bool {
        let value = text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !value.isEmpty else { return false }
        return "until".hasPrefix(value) ||
            partialEndTime.firstMatch(in: value, range: NSRange(value.startIndex..., in: value)) != nil
    }

    public enum ParsedInput: Equatable {
        case valid(TimeInterval)
        case tooShort, tooLong, invalidDuration, invalidDeadline

        public var seconds: TimeInterval? {
            guard case let .valid(seconds) = self else { return nil }
            return seconds
        }
    }

    /// Plain numbers are minutes; accepts units, colon times, and local end times.
    public static func parse(_ text: String, now: Date = Date(), calendar: Calendar = .current) -> TimeInterval? {
        parseInput(text, now: now, calendar: calendar).seconds
    }

    public static func parseInput(_ text: String, now: Date = Date(), calendar: Calendar = .current) -> ParsedInput {
        let input = text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !input.isEmpty else { return .invalidDuration }
        let negative = input.hasPrefix("-")
        let value = negative ? String(input.dropFirst()) : input
        func captures(_ regex: NSRegularExpression) -> [String]? {
            guard let match = regex.firstMatch(in: value, range: NSRange(value.startIndex..., in: value)) else { return nil }
            return (1..<match.numberOfRanges).map { index in
                Range(match.range(at: index), in: value).map { String(value[$0]) } ?? ""
            }
        }
        let seconds: TimeInterval
        if let parts = captures(quantity),
           let number = Double(parts[0]) {
            let multiplier: Double = parts[1].hasPrefix("s") ? 1 : parts[1].hasPrefix("h") ? 3600 : 60
            seconds = number * multiplier
        } else if let parts = captures(hoursMinutes),
                  let hours = Double(parts[0]), let minutes = Double(parts[1]) {
            seconds = hours * 3600 + minutes * 60
        } else if let parts = captures(durationWithSeconds),
                  let hours = Double(parts[0].isEmpty ? "0" : parts[0]),
                  let minutes = Double(parts[1].isEmpty ? "0" : parts[1]),
                  let remainder = Double(parts[2]) {
            seconds = hours * 3600 + minutes * 60 + remainder
        } else if input.hasPrefix("unt") {
            guard let parts = captures(endTime) else { return .invalidDeadline }
            guard let hour = Int(parts[0]),
                  let minute = Int(parts[1].isEmpty ? "0" : parts[1]), minute < 60 else { return .invalidDeadline }
            let hour24: Int
            if parts[2].isEmpty {
                guard !parts[1].isEmpty, (0...23).contains(hour) else { return .invalidDeadline }
                hour24 = hour
            } else {
                guard (1...12).contains(hour) else { return .invalidDeadline }
                hour24 = hour % 12 + (parts[2] == "pm" ? 12 : 0)
            }
            guard let end = calendar.nextDate(after: now, matching: DateComponents(hour: hour24, minute: minute, second: 0), matchingPolicy: .nextTime) else { return .invalidDeadline }
            let interval = end.timeIntervalSince(now)
            return interval > 0 && interval <= maximumDuration ? .valid(interval) : .invalidDeadline
        } else {
            let parts = value.split(separator: ":", omittingEmptySubsequences: false)
            guard (2...3).contains(parts.count),
                  parts.allSatisfy({ !$0.isEmpty && $0.allSatisfy(\.isNumber) }) else { return .invalidDuration }
            let values = parts.compactMap { Double($0) }
            guard values.count == parts.count, values.dropFirst().allSatisfy({ $0 < 60 }) else { return .invalidDuration }
            seconds = values.reduce(0) { $0 * 60 + $1 }
        }
        guard !negative, seconds >= 1 else { return .tooShort }
        guard seconds <= maximumDuration else { return .tooLong }
        return .valid(seconds.rounded())
    }
}
