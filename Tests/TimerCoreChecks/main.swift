import Foundation
import TimerCore

struct CheckFailure: Error, CustomStringConvertible {
    let description: String
}
var passed = 0
func check(_ name: String, _ body: () throws -> Void) {
    do { try body(); passed += 1; print("PASS \(name)") }
    catch { fputs("FAIL \(name): \(error)\n", stderr); exit(1) }
}
func expect(_ condition: @autoclosure () -> Bool, _ message: String = "Unexpected result") throws {
    if !condition() { throw CheckFailure(description: message) }
}
let start = Date(timeIntervalSince1970: 1_000_000)

check("Only newer stable Pomo releases offer the versioned DMG") {
    func release(_ tag: String, draft: Bool = false, preview: Bool = false, file: String = "Pomo.dmg") throws -> URL? {
        let json = #"{"tag_name":"\#(tag)","draft":\#(draft),"prerelease":\#(preview),"assets":[{"name":"\#(file)"}]}"#
        return try JSONDecoder().decode(PomoRelease.self, from: Data(json.utf8)).download(after: "1.9.0")
    }
    let next = try release("v1.10.0")
    try expect(next?.absoluteString == "https://github.com/julhoang/pomo/releases/download/v1.10.0/Pomo.dmg")
    for result in try [release("1.9.0"), release("v1.8.9"), release("v2.0.0", draft: true),
                       release("v2.0.0", preview: true)] {
        try expect(result == nil)
    }
    for (tag, file) in [("v2.0.0", "other.dmg"), ("v2.0.0/other", "Pomo.dmg")] {
        do {
            _ = try release(tag, file: file)
            throw CheckFailure(description: "Accepted invalid release")
        } catch is URLError {}
    }
}

check("Deadline accuracy without regular ticks") {
    var timer = Countdown()
    timer.select(300); timer.start(at: start)
    timer.tick(at: start.addingTimeInterval(272.3))
    try expect(abs(timer.remaining - 27.7) < 0.001)
    try expect(Countdown.formatted(timer.remaining) == "00:28")
    timer.tick(at: start.addingTimeInterval(1000))
    try expect(timer.phase == .finished && timer.remaining == 0 && timer.deadline == nil)
}
check("Finished time survives late ticks and relaunch") {
    var timer = Countdown()
    timer.select(60); timer.start(at: start)
    timer.tick(at: start.addingTimeInterval(500))
    let data = try JSONEncoder().encode(timer)
    var restored = try JSONDecoder().decode(Countdown.self, from: data)
    try expect(restored.finishedAt == start.addingTimeInterval(60))
    restored.restart(at: start)
    try expect(restored.finishedAt == nil)
    restored.pause(at: start.addingTimeInterval(60))
    try expect(restored.finishedAt == start.addingTimeInterval(60))
    restored.cancel()
    try expect(restored.finishedAt == nil)
}
check("Adjust live deadlines and restore paused adjustments without changing restart") {
    var timer = Countdown()
    timer.select(600)
    timer.start(at: start)
    timer.adjust(by: 300, at: start.addingTimeInterval(100))
    try expect(timer.deadline == start.addingTimeInterval(900) && timer.remaining == 800)
    timer.pause(at: start.addingTimeInterval(120))
    timer.adjust(by: -300, at: start.addingTimeInterval(500))
    try expect(timer.phase == .paused && timer.deadline == nil && timer.remaining == 480)
    timer.adjust(by: 300)
    let data = try JSONEncoder().encode(timer)
    var saved = try JSONDecoder().decode(Countdown.self, from: data)
    try expect(saved.remaining == 780 && saved.totalDuration == 900)
    saved.restart(at: start)
    try expect(saved.remaining == 600 && saved.totalDuration == 600)
}
check("Progress tracks the adjusted duration through pause, restart and expiry") {
    var timer = Countdown()
    timer.select(600)
    timer.start(at: start)
    let now = start.addingTimeInterval(120)
    timer.adjust(by: 300, at: now)
    try expect(timer.remainingFraction == 780.0 / 900)
    timer.pause(at: now)
    timer.adjust(by: -300, at: now)
    try expect(timer.remainingFraction == 0.8)
    timer.start(at: now)
    timer.tick(at: now.addingTimeInterval(180))
    try expect(timer.remainingFraction == 0.5)
    timer.restart(at: now)
    try expect(timer.remainingFraction == 1 && timer.totalDuration == 600)
    timer.adjust(by: -600, at: now)
    try expect(timer.remainingFraction == 0)
}
check("Clock rollback keeps adjusted timers valid through pause and restore") {
    let earlier = start.addingTimeInterval(-3600)
    var timer = Countdown(runningFor: 60, at: start)!
    timer.adjust(by: -300, at: earlier)
    try expect(timer.remaining == 3360 && timer.totalDuration == 3360, "Invalid total after rollback")
    try expect(timer.remainingFraction == 1 && timer.deadline == earlier.addingTimeInterval(3360))
    timer.pause(at: earlier.addingTimeInterval(60))
    let data = try JSONEncoder().encode(timer)
    var restored = try JSONDecoder().decode(Countdown.self, from: data)
    try expect(restored.phase == .paused && restored.remaining == 3300)
    try expect(restored.remainingFraction == 3300.0 / 3360)
    restored.start(at: start)
    restored.tick(at: start.addingTimeInterval(4000))
    try expect(restored.phase == .finished && restored.finishedAt == start.addingTimeInterval(3300))
    restored.restart(at: start)
    try expect(restored.remaining == 60 && restored.totalDuration == 60)
}
check("Pausing after a clock rollback respects the seven-day limit") {
    var timer = Countdown(runningFor: Countdown.maximumDuration, at: start)!
    timer.pause(at: start.addingTimeInterval(-3600))
    try expect(timer.phase == .paused && timer.remaining == Countdown.maximumDuration)
    timer.adjust(by: 300)
    try expect(timer.totalDuration == Countdown.maximumDuration && timer.remainingFraction == 1)
}
check("Time adjustments honor expiry and the seven-day limit") {
    var timer = Countdown()
    timer.select(Countdown.maximumDuration)
    timer.start(at: start)
    timer.adjust(by: 300, at: start)
    try expect(timer.remaining == Countdown.maximumDuration)
    timer.cancel()
    timer.select(60)
    timer.start(at: start)
    timer.adjust(by: 300, at: start.addingTimeInterval(61))
    try expect(timer.phase == .finished && timer.finishedAt == start.addingTimeInterval(60))
    timer.restart(at: start)
    timer.pause(at: start)
    timer.adjust(by: -300, at: start)
    try expect(timer.phase == .finished && timer.remaining == 0 && timer.finishedAt == start)
}
check("Pause, resume, restart and cancel") {
    var timer = Countdown()
    timer.select(1500); timer.start(at: start)
    timer.pause(at: start.addingTimeInterval(100))
    try expect(timer.phase == .paused)
    timer.tick(at: start.addingTimeInterval(10000))
    try expect(timer.remaining == 1400)
    timer.start(at: start.addingTimeInterval(10000))
    timer.tick(at: start.addingTimeInterval(10100))
    try expect(timer.remaining == 1300)
    timer.restart(at: start.addingTimeInterval(10100))
    try expect(timer.remaining == 1500 && timer.phase == .running)
    timer.cancel()
    try expect(timer.phase == .idle && timer.remaining == 1500 && timer.deadline == nil)
}
check("Pause at the exact expiry boundary") {
    var timer = Countdown()
    timer.select(60); timer.start(at: start)
    timer.pause(at: start.addingTimeInterval(60))
    try expect(timer.phase == .finished)
    timer.start(at: start.addingTimeInterval(61))
    try expect(timer.phase == .finished)
}
check("Restore an expired timer after sleep or relaunch") {
    var timer = Countdown()
    timer.select(300); timer.start(at: start)
    var restored = try JSONDecoder().decode(Countdown.self, from: JSONEncoder().encode(timer))
    restored.tick(at: start.addingTimeInterval(301))
    try expect(restored.phase == .finished)
}
check("Restore a paused timer without consuming time") {
    var timer = Countdown()
    timer.select(300); timer.start(at: start); timer.pause(at: start.addingTimeInterval(100))
    var restored = try JSONDecoder().decode(Countdown.self, from: JSONEncoder().encode(timer))
    restored.tick(at: start.addingTimeInterval(100000))
    try expect(restored.phase == .paused && restored.remaining == 200)
}
check("Selection is locked while active and clamps idle durations") {
    var timer = Countdown()
    timer.select(300); timer.start(at: start); timer.select(600)
    try expect(timer.duration == 300)
    timer.cancel(); timer.select(-5)
    try expect(timer.duration == 1)
    timer.select(1_000_000)
    try expect(timer.duration == Countdown.maximumDuration)
    timer.select(.nan)
    try expect(timer.duration == Countdown.maximumDuration)
}
check("Expanded and compact duration labels") {
    try expect(DurationText.expanded(0.25) == "1 sec")
    try expect(DurationText.compact(30) == "30s")
    try expect(DurationText.compact(90) == "1m30s")
    try expect(DurationText.compact(1020) == "17m")
    try expect(DurationText.compact(3600) == "1h")
    try expect(DurationText.compact(3605) == "1h5s")
    try expect(DurationText.compact(3661) == "1h1m1s")
    for (input, expected) in [
        ("4m30", "4 min 30 sec"), ("5m", "5 min"), ("30s", "30 sec"), ("1h", "1 hr"),
        ("1h30", "1 hr 30 min"), ("90m", "1 hr 30 min"), ("1h10m", "1 hr 10 min"),
        ("1m30s", "1 min 30 sec"), ("1h59s", "1 hr 59 sec"), ("1h30m15s", "1 hr 30 min 15 sec")
    ] {
        try expect(Countdown.parse(input).map(DurationText.expanded) == expected, input)
    }
}
check("Duration entry and validation") {
    for (input, output) in [("25", 1500.0), (" 90 ", 5400), ("1:30:00", 5400), ("04:32", 272), ("1.5", 90), ("25s", 25), ("1h30", 5400), ("2 hrs", 7200), ("00:30", 30), ("10080", Countdown.maximumDuration)] {
        try expect(Countdown.parse(input) == output, "Incorrect parsing for \(input)")
    }
    for invalid in ["", "0", "-5", "nan", "inf", "1:60", "1::00", "1:00:60", "1:2:3:4", "10081", "coffee", "until 13pm", "until 2:60pm", "0s", "1h coffee"] {
        try expect(Countdown.parse(invalid) == nil, "Should reject \(invalid)")
    }
}
check("Duration entry accepts explicit and implied seconds") {
    for (input, output) in [
        ("4m30", 270.0), ("4m5", 245), ("1h4m30", 3870), ("1h2m3", 3723),
        ("1m30s", 90), ("1h5s", 3605), ("1h1m1s", 3661),
        ("1 hr 2 mins 3 secs", 3723), ("167h59m59s", Countdown.maximumDuration - 1)
    ] {
        try expect(Countdown.parse(input) == output, "Incorrect parsing for \(input)")
    }
    for invalid in ["168h1s", "168h0m1", "4m30m", "4m3 0", "1m2h3s", "1m2m3s"] {
        try expect(Countdown.parse(invalid) == nil, "Should reject \(invalid)")
    }
}
check("Duration entry accepts full unit names and consistent abbreviations") {
    for (input, output) in [
        ("90 minutes", 5400.0), ("2 hours", 7200), ("1 hour 30 minutes", 5400),
        ("1 hr 30 mins", 5400), ("1 hrs 30 min", 5400), ("1.5 hours", 5400),
        ("1 minute 1 second", 61), ("2 seconds", 2), ("1 hour 1 minute 30 seconds", 3690)
    ] {
        try expect(Countdown.parse(input) == output, "Incorrect parsing for \(input)")
    }
    try expect(Countdown.parse("169 hours") == nil)
    try expect(Countdown.parse("10 minutes 2 hours") == nil)
}
check("Local end time rolls forward to the next day") {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(secondsFromGMT: 0)!
    let now = calendar.date(from: DateComponents(year: 2026, month: 12, day: 12, hour: 14))!
    for entry in ["until 3pm", "UNTIL 12:59 AM", "until  09:00pm"] {
        for length in 1..<entry.count {
            let prefix = String(entry.prefix(length))
            let complete24HourPrefixes = ["UNTIL 12:59", "until  09:00"]
            let complete = complete24HourPrefixes.contains(prefix.trimmingCharacters(in: .whitespaces))
            try expect(Countdown.isIncompleteEndTime(prefix) == !complete, "Unexpected partial state for \(prefix)")
            try expect((Countdown.parse(prefix, now: now, calendar: calendar) != nil) == complete)
        }
        try expect(!Countdown.isIncompleteEndTime(entry))
    }
    for typo in ["", "untli", "until3", "until x", "until 24", "until 3:6", "until 3:1p", "until 3px", "coffee"] {
        try expect(!Countdown.isIncompleteEndTime(typo))
    }
    try expect(Countdown.parse("until 3pm", now: now, calendar: calendar) == 3600)
    try expect(Countdown.parse("until 1:30pm", now: now, calendar: calendar) == 84600)
    var timer = Countdown()
    timer.select(25); timer.start(at: start)
    timer.tick(at: start.addingTimeInterval(25))
    try expect(timer.phase == .finished)
}
check("24-hour deadlines require minutes and roll over at midnight") {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(secondsFromGMT: 0)!
    let now = calendar.date(from: DateComponents(year: 2026, month: 12, day: 12, hour: 14))!
    for (input, output) in [("until 15:30", 5400.0), ("until 13:30", 84600), ("until 00:00", 36000), ("until 9:30", 70200)] {
        try expect(Countdown.parse(input, now: now, calendar: calendar) == output, "Incorrect parsing for \(input)")
        try expect(!Countdown.isIncompleteEndTime(input))
    }
    for partial in ["until 00", "until 15", "until 15:", "until 15:3"] {
        try expect(Countdown.isIncompleteEndTime(partial))
        try expect(Countdown.parse(partial, now: now, calendar: calendar) == nil)
    }
    for invalid in ["until 24:00", "until 15:60", "until 15:30pm", "until 00:00am"] {
        try expect(!Countdown.isIncompleteEndTime(invalid))
        try expect(Countdown.parse(invalid, now: now, calendar: calendar) == nil)
    }
    try expect(Countdown.parse("15:30") == 930)
}
check("Editing a paused timer selects a new duration without resuming") {
    var timer = Countdown()
    timer.select(300); timer.start(at: start)
    timer.pause(at: start.addingTimeInterval(30))
    try expect(timer.remaining == 270)
    timer.select(2460)
    try expect(timer.phase == .idle && timer.remaining == 2460 && timer.duration == 2460)
    try expect(timer.deadline == nil)
    timer.start(at: start.addingTimeInterval(100))
    try expect(timer.phase == .running && timer.remaining == 2460)
}
check("Local deadlines retain the exact minute at fractional start times") {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(secondsFromGMT: 0)!
    let target = calendar.date(from: DateComponents(year: 2026, month: 12, day: 12, hour: 15))!
    for interval in [60.75, 30.25, 1.001, 0.25] {
        let now = target.addingTimeInterval(-interval)
        let seconds = Countdown.parse("until 3pm", now: now, calendar: calendar)
        try expect(seconds == target.timeIntervalSince(now),
                   "Lost precision at \(interval) seconds")
        var timer = Countdown(runningFor: seconds!, at: now)!
        try expect(timer.deadline == target && timer.duration == ceil(interval))
        try expect(timer.remainingFraction == 1, "Nonzero initial progress for \(interval) seconds")
        var paused = timer
        let midpoint = now.addingTimeInterval(seconds! / 2)
        paused.pause(at: midpoint)
        try expect(abs(paused.remainingFraction - 0.5) < 0.000001)
        paused.adjust(by: 300, at: midpoint)
        try expect(abs(paused.totalDuration - (seconds! + 300)) < 0.000001)
        paused.restart(at: midpoint)
        try expect(paused.totalDuration == ceil(interval) && paused.remainingFraction == 1)
        timer.tick(at: target.addingTimeInterval(-0.001))
        try expect(timer.phase == .running)
        timer.tick(at: target)
        try expect(timer.phase == .finished && timer.finishedAt == target)
    }
}
check("Duration hints distinguish range errors from invalid formats") {
    for input in ["0", "0.9s", "-5m", "00:00", "0h0m0s"] {
        try expect(Countdown.parseInput(input) == .tooShort, input)
    }
    for input in ["10081", "169h", "168h1s", "168:00:01", "604800.1s"] {
        try expect(Countdown.parseInput(input) == .tooLong, input)
    }
    try expect(Countdown.parseInput("1s") == .valid(1))
    try expect(Countdown.parseInput("168h") == .valid(Countdown.maximumDuration))
    try expect(Countdown.parseInput("1:60") == .invalidDuration)
    try expect(Countdown.parseInput("until 25:00") == .invalidDeadline)
}
check("Typed durations respect the minimum before rounding") {
    try expect(Countdown.parse("0.9s") == nil)
    try expect(Countdown.parse("0.01") == nil)
    try expect(Countdown.parse("1.5s") == 2)
}
check("Local deadlines account for daylight saving transitions") {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "America/New_York")!
    for (month, day, hours) in [(3, 8, 2), (11, 1, 4)] {
        let midnight = calendar.date(from: DateComponents(year: 2026, month: month, day: day))!
        try expect(Countdown.parse("until 3am", now: midnight, calendar: calendar) == Double(hours * 3600))
    }
}
check("Every whole-minute preset round trips through display and input") {
    for minutes in 1...10080 {
        let seconds = Double(minutes * 60)
        try expect(Countdown.parse(Countdown.formatted(seconds)) == seconds)
    }
}
check("Countdown formatting") {
    for (seconds, output) in [(0.0, "00:00"), (272, "04:32"), (3600, "1:00:00"), (90061, "25:01:01"), (.infinity, "00:00")] {
        try expect(Countdown.formatted(seconds) == output)
    }
}
print("\(passed) timer checks passed.")
