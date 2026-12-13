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
check("Duration entry and validation") {
    for (input, output) in [("25", 1500.0), (" 90 ", 5400), ("1:30:00", 5400), ("04:32", 272), ("1.5", 90), ("25s", 25), ("1h30", 5400), ("2 hrs", 7200), ("00:30", 30), ("10080", Countdown.maximumDuration)] {
        try expect(Countdown.parse(input) == output, "Incorrect parsing for \(input)")
    }
    for invalid in ["", "0", "-5", "nan", "inf", "1:60", "1::00", "1:00:60", "1:2:3:4", "10081", "coffee", "until 13pm", "until 2:60pm", "0s", "1h coffee"] {
        try expect(Countdown.parse(invalid) == nil, "Should reject \(invalid)")
    }
}
check("Local end time rolls forward to the next day") {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(secondsFromGMT: 0)!
    let now = calendar.date(from: DateComponents(year: 2026, month: 12, day: 12, hour: 14))!
    for entry in ["until 3pm", "UNTIL 12:59 AM", "until  09:00pm"] {
        for length in 1..<entry.count {
            let prefix = String(entry.prefix(length))
            try expect(Countdown.isIncompleteEndTime(prefix))
            try expect(Countdown.parse(prefix) == nil)
        }
        try expect(!Countdown.isIncompleteEndTime(entry))
    }
    for typo in ["", "untli", "until3", "until x", "until 00", "until 13", "until 3:6", "until 3:1p", "until 3px", "coffee"] {
        try expect(!Countdown.isIncompleteEndTime(typo))
    }
    try expect(Countdown.parse("until 3pm", now: now, calendar: calendar) == 3600)
    try expect(Countdown.parse("until 1:30pm", now: now, calendar: calendar) == 84600)
    var timer = Countdown()
    timer.select(25); timer.start(at: start)
    timer.tick(at: start.addingTimeInterval(25))
    try expect(timer.phase == .finished)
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
check("Countdown formatting") {
    for (seconds, output) in [(0.0, "00:00"), (272, "04:32"), (3600, "1:00:00"), (90061, "25:01:01"), (.infinity, "00:00")] {
        try expect(Countdown.formatted(seconds) == output)
    }
}
print("\(passed) timer checks passed.")
