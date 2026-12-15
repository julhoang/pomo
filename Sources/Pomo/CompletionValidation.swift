import AppKit
import QuartzCore
import TimerCore

/// Exercise completion policies without playing audio or changing user preferences.
@MainActor
enum CompletionValidation {
    private static func checkEffects() {
        let window = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 100, height: 40),
                             styleMask: [.borderless], backing: .buffered, defer: false)
        let glow = CompletionEffect.EffectView(frame: window.contentView!.bounds)
        window.contentView!.addSubview(glow)
        let color = NSColor.red.cgColor
        glow.configure(.glow(start: Date(), radius: 10, continuous: false, peak: 0.28), color: color)
        let ring = glow.layer!.sublayers!.first!
        let pulse = ring.animation(forKey: "pulse") as? CAKeyframeAnimation
        let levels = pulse?.values as? [Double]
        precondition(levels?.filter { $0 == 0.28 }.count == 5 && levels?.last == 0.2)
        precondition(pulse?.duration == 12 && glow.hitTest(.zero) == nil)
        glow.configure(.glow(start: Date().addingTimeInterval(-15), radius: 10,
                             continuous: false, peak: 0.28), color: color)
        precondition(ring.animation(forKey: "pulse") == nil && ring.opacity == 0.2)

        let bar = CompletionEffect.EffectView(frame: NSRect(x: 0, y: 0, width: 100, height: 3))
        window.contentView!.addSubview(bar)
        bar.configure(.bar(deadline: Date().addingTimeInterval(15), duration: 30), color: color)
        let fill = bar.layer!.sublayers!.first!
        let drain = fill.animation(forKey: "drain") as? CABasicAnimation
        let width = (drain?.fromValue as? NSNumber)?.doubleValue ?? 0
        precondition((49...50).contains(width) && fill.bounds.width == 0 && bar.hitTest(.zero) == nil)
        bar.configure(.bar(deadline: Date().addingTimeInterval(-1), duration: 30), color: color)
        precondition(fill.animation(forKey: "drain") == nil)
        print("PASS five completion pulses, steady glow, deadline-based Stop bar and click-through overlays")
    }

    static func run() {
        checkEffects()
        let suite = "app.pomo.completion-checks"
        let defaults = ValidationDefaults.make(suite)
        defer { defaults.removePersistentDomain(forName: suite) }
        let fresh = ValidationDefaults.freshStore()
        precondition(fresh.autoMute && fresh.soundDuration == 10)
        precondition(fresh.autoStop && fresh.autoStopDelay == 30 && fresh.contrast)

        defaults.set(1e100, forKey: "volume")
        defaults.set(Data(#"{"phase":"running","duration":60,"remaining":60}"#.utf8), forKey: "countdown")
        let damaged = TimerStore(defaults: defaults, soundPlaybackEnabled: false)
        precondition(damaged.phase == .idle && damaged.volume == 1)
        defaults.set(Data(#"{"phase":"paused","duration":1e100,"remaining":60}"#.utf8), forKey: "countdown")
        defaults.set(-1.0, forKey: "volume")
        let oversized = TimerStore(defaults: defaults, soundPlaybackEnabled: false)
        precondition(oversized.phase == .idle && oversized.volume == 0)
        defaults.set(0.5, forKey: "volume")
        var overdue = Countdown()
        overdue.select(1)
        overdue.start(at: Date().addingTimeInterval(-90))
        defaults.set(try! JSONEncoder().encode(overdue), forKey: "countdown")
        defaults.set(Date().addingTimeInterval(-120), forKey: "completionStartedAt")
        let recovered = TimerStore(defaults: defaults, soundPlaybackEnabled: false)
        recovered.handleRestoredCompletion()
        precondition(recovered.phase == .finished && recovered.completionStartedAt!.timeIntervalSinceNow > -5)
        let relaunch = TimerStore(defaults: defaults, soundPlaybackEnabled: false)
        precondition(relaunch.completionStartedAt == recovered.completionStartedAt)
        recovered.cancel()
        print("PASS damaged preferences and overdue alarm recovery across relaunches")

        // Simulate the clock moving back an hour without changing system time.
        let shifted = TimerStore(defaults: defaults, restore: false, automaticallyTicks: false, soundPlaybackEnabled: false)
        shifted.startDuration(60, at: Date().addingTimeInterval(3600))
        shifted.adjust(by: -300)
        shifted.primary()
        shifted.prepareForQuit()
        let paused = TimerStore(defaults: defaults, soundPlaybackEnabled: false)
        precondition(paused.phase == .paused && paused.countdown == shifted.countdown)
        precondition(paused.countdown.totalDuration >= paused.countdown.remaining)
        paused.restart()
        precondition(paused.countdown.remaining == 60)
        paused.cancel()
        print("PASS paused timer survives clock rollback, adjustment, quit and relaunch")

        shifted.startDuration(0.25)
        precondition(shifted.recentDuration == 1 && shifted.countdown.remainingFraction == 1)
        shifted.cancel()

        let saved = TimerStore(defaults: defaults, restore: false, automaticallyTicks: false, soundPlaybackEnabled: false)
        precondition(!saved.autoMute && !saved.autoStop && !saved.contrast)
        defaults.set(true, forKey: "autoMute")
        defaults.set("Unknown", forKey: "alarmSound")
        let timer = TimerStore(defaults: defaults, restore: false, automaticallyTicks: false, soundPlaybackEnabled: false)
        precondition(timer.alarmSound == .classic)
        for sound in AlarmSound.allCases {
            guard let clip = sound.load() else { preconditionFailure("Missing alarm audio for \(sound)") }
            precondition(clip.duration > 0 && clip.duration < 2)
            timer.alarmSound = sound
            let reloaded = TimerStore(defaults: defaults, restore: false, automaticallyTicks: false, soundPlaybackEnabled: false)
            precondition(reloaded.alarmSound == sound)
        }
        print("PASS alarm sounds: bundled audio, repeat duration, selection persistence and fallback")
        precondition(timer.soundEnabled && timer.autoMute && timer.soundDuration == 5)
        precondition(!timer.autoStop && timer.autoStopDelay == 10 && timer.floatingOpacity == 1)
        timer.preset(5)
        precondition(!timer.floating)
        timer.showFloatingOnStart = true
        timer.startDuration(90)
        precondition(timer.floating)
        timer.floating = false
        timer.primary()
        timer.primary()
        precondition(!timer.floating)
        timer.restart()
        precondition(timer.floating)
        timer.cancel()
        timer.floating = false
        timer.primary()
        precondition(timer.floating)
        timer.cancel()
        timer.showFloatingOnStart = false
        let manual = TimerStore(defaults: defaults, restore: false, automaticallyTicks: false, soundPlaybackEnabled: false)
        precondition(manual.floating && !manual.showFloatingOnStart)
        manual.floating = false
        manual.restart()
        precondition(!manual.floating)
        manual.cancel()
        timer.setSoundDuration(0); precondition(timer.soundDuration == 1)
        timer.setAutoStopDelay(999); precondition(timer.autoStopDelay == 300)
        timer.setFloatingOpacity(0); precondition(timer.floatingOpacity == 0.25)
        timer.setFloatingOpacity(2); precondition(timer.floatingOpacity == 1)
        timer.setSoundDuration(.nan); precondition(timer.soundDuration == 10)
        timer.setSoundDuration(2); timer.setAutoStopDelay(4); timer.setFloatingOpacity(0.6)
        let restoredSettings = TimerStore(defaults: defaults, restore: false, automaticallyTicks: false, soundPlaybackEnabled: false)
        precondition(restoredSettings.soundDuration == 2 && restoredSettings.autoStopDelay == 4 && restoredSettings.floatingOpacity == 0.6)

        func finish() {
            timer.cancel(); timer.select(60); timer.primary()
            timer.tick(at: Date().addingTimeInterval(61))
        }
        timer.volume = 0.5
        timer.setSoundDuration(1)
        finish()
        precondition(timer.isAlarmPlaying)
        timer.tick(at: timer.completionStartedAt!.addingTimeInterval(1.01))
        precondition(!timer.isAlarmPlaying && timer.phase == .finished, "Muting must preserve the finished timer")

        timer.soundEnabled = false
        timer.autoStop = true; timer.setAutoStopDelay(2)
        var dismissed = 0
        timer.onAutoStop = { dismissed += 1 }
        timer.updateCompletion(at: timer.completionStartedAt!.addingTimeInterval(2.01))
        precondition(timer.phase == .idle && dismissed == 1 && timer.completionStartedAt == nil)

        timer.setAutoStopDelay(1)
        finish()
        precondition(!timer.isAlarmPlaying && timer.completionProgress != nil)
        RunLoop.main.run(until: Date().addingTimeInterval(1.15))
        precondition(timer.phase == .idle && dismissed == 2, "Silent completion must auto-dismiss on schedule")

        timer.autoStop = false; timer.soundEnabled = true
        finish()
        RunLoop.main.run(until: Date().addingTimeInterval(1.15))
        precondition(!timer.isAlarmPlaying && timer.phase == .finished, "Sound duration must expire without another countdown tick")

        timer.cancel()
        timer.soundEnabled = false; timer.autoStop = true
        finish(); timer.restart()
        RunLoop.main.run(until: Date().addingTimeInterval(1.15))
        precondition(timer.phase == .running && dismissed == 2, "Restart must cancel the previous dismissal")

        finish()
        defaults.set(Date().addingTimeInterval(-20), forKey: "completionStartedAt")
        let restored = TimerStore(defaults: defaults, soundPlaybackEnabled: false)
        var presented = false
        restored.onFinish = { presented = true }
        restored.handleRestoredCompletion()
        precondition(restored.phase == .idle && !presented && !restored.isAlarmPlaying, "An expired auto-stop must stay dismissed after relaunch")
        timer.cancel()
        print("PASS completion settings: persistence, bounds, sound duration, silent auto-stop, restart cancellation and restored deadlines")
    }
}

/// Explicit baselines prevent UserDefaults suites from inheriting app preferences.
@MainActor
enum ValidationDefaults {
    static func freshStore() -> TimerStore {
        // Ignore app preferences inherited by the validation suite.
        final class EmptyDefaults: UserDefaults {
            override func object(forKey defaultName: String) -> Any? { nil }
        }
        return TimerStore(defaults: EmptyDefaults(suiteName: "app.pomo.fresh-checks")!,
                          restore: false, automaticallyTicks: false, soundPlaybackEnabled: false)
    }

    static func make(_ suite: String) -> UserDefaults {
        let defaults = UserDefaults(suiteName: suite)!
        defaults.setPersistentDomain([
            "presets": TimerStore.defaultPresets, "volume": 0.5,
            "soundEnabled": true, "alarmSound": AlarmSound.classic.rawValue, "autoMute": false, "soundDuration": 5.0,
            "autoStop": false, "autoStopDelay": 10.0, "floatingOpacity": 1.0,
            "floatingFontSize": TimerStore.defaultFloatingFontSize, "recentDuration": 1020.0,
            "expanded": true, "contrast": false, "floating": false, "showFloatingOnStart": false,
            "countdown": try! JSONEncoder().encode(Countdown())
        ], forName: suite)
        return defaults
    }
}
