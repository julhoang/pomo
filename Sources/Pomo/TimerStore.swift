import Foundation
import Combine
import ServiceManagement
import TimerCore

@MainActor
final class TimerStore: ObservableObject {
    static let floatingFontSizeRange = 20.0...72.0
    nonisolated static let defaultFloatingFontSize = 20.0
    private static let defaultSoundDuration = 10.0
    private static let defaultAutoStopDelay = 30.0
    static let completionDelayRange = 1.0...300.0
    static let floatingOpacityRange = 0.25...1.0
    static let maximumPresetMinutes = Int(Countdown.maximumDuration / 60)

    static func normalizedPreset(_ minutes: Int?) -> Int? {
        guard let minutes, minutes > 0 else { return nil }
        return min(minutes, maximumPresetMinutes)
    }

    static let defaultPresets = [5, 10, 25, 45]
    @Published private(set) var countdown = Countdown()
    // Zero encodes an unused slot in UserDefaults, which cannot store nil array elements.
    @Published var presets: [Int?] { didSet { defaults.set(presets.map { $0 ?? 0 }, forKey: "presets") } }
    @Published var volume: Double {
        didSet {
            defaults.set(volume, forKey: "volume")
            player.setVolume(volume)
            updateCompletion()
        }
    }
    @Published var alarmSound: AlarmSound {
        didSet {
            defaults.set(alarmSound.rawValue, forKey: "alarmSound")
            stopVolumePreview()
            if isAlarmPlaying {
                stopSound()
                updateCompletion()
            }
        }
    }
    @Published var soundEnabled: Bool {
        didSet {
            defaults.set(soundEnabled, forKey: "soundEnabled")
            if !soundEnabled { stopVolumePreview() }
            updateCompletion()
        }
    }
    @Published var autoMute: Bool { didSet { defaults.set(autoMute, forKey: "autoMute"); updateCompletion() } }
    @Published private(set) var soundDuration: Double
    @Published var autoStop: Bool { didSet { defaults.set(autoStop, forKey: "autoStop"); updateCompletion() } }
    @Published private(set) var autoStopDelay: Double
    @Published private(set) var floatingOpacity: Double
    @Published private(set) var completionStartedAt: Date?
    @Published private(set) var isAlarmPlaying = false
    @Published var expanded: Bool { didSet { defaults.set(expanded, forKey: "expanded") } }
    @Published var contrast: Bool { didSet { defaults.set(contrast, forKey: "contrast") } }
    @Published var floating: Bool { didSet { defaults.set(floating, forKey: "floating") } }
    @Published var showFloatingOnStart: Bool {
        didSet { defaults.set(showFloatingOnStart, forKey: "showFloatingOnStart") }
    }
    @Published private(set) var floatingFontSize: Double
    // Updated only alongside a published countdown replacement.
    private(set) var recentDuration: Double
    @Published var loginEnabled = SMAppService.mainApp.status == .enabled
    @Published var loginError: String?
    var onFinish: (() -> Void)?
    var onAutoStop: (() -> Void)?
    private let defaults: UserDefaults
    private let snapshots: TimerPersistence
    private let scheduler: TimerScheduler?
    private let player: AlarmPlayer
    private var alarmTimer: MainRunLoopTimer?
    private var completionTimer: MainRunLoopTimer?

    init(defaults: UserDefaults = .standard, restore: Bool = true,
         automaticallyTicks: Bool = true, soundPlaybackEnabled: Bool = true) {
        self.defaults = defaults
        snapshots = TimerPersistence(defaults: defaults)
        scheduler = automaticallyTicks ? TimerScheduler() : nil
        player = AlarmPlayer(enabled: soundPlaybackEnabled)
        alarmSound = defaults.string(forKey: "alarmSound").flatMap(AlarmSound.init(rawValue:)) ?? .classic
        soundEnabled = defaults.object(forKey: "soundEnabled") == nil ? true : defaults.bool(forKey: "soundEnabled")
        soundDuration = Self.bounded(defaults.object(forKey: "soundDuration") as? Double ?? Self.defaultSoundDuration, to: Self.completionDelayRange, fallback: Self.defaultSoundDuration).rounded()
        autoStop = defaults.object(forKey: "autoStop") as? Bool ?? true
        autoStopDelay = Self.bounded(defaults.object(forKey: "autoStopDelay") as? Double ?? Self.defaultAutoStopDelay, to: Self.completionDelayRange, fallback: Self.defaultAutoStopDelay).rounded()
        floatingOpacity = Self.bounded(defaults.object(forKey: "floatingOpacity") as? Double ?? 1, to: Self.floatingOpacityRange, fallback: 1)
        floatingFontSize = Self.normalizedFloatingFontSize(
            defaults.object(forKey: "floatingFontSize") as? Double ?? Self.defaultFloatingFontSize
        )
        let recent = defaults.double(forKey: "recentDuration")
        recentDuration = recent.isFinite && recent >= 1 && recent <= Countdown.maximumDuration ? recent : 1020
        let savedPresets = defaults.array(forKey: "presets") as? [Int] ?? []
        // Keep existing customized slots when upgrading from three presets.
        presets = Self.defaultPresets.indices.map { index in
            let minutes = index < savedPresets.count ? savedPresets[index] : Self.defaultPresets[index]
            return Self.normalizedPreset(minutes)
        }
        volume = Self.bounded(defaults.object(forKey: "volume") as? Double ?? 0.5, to: 0...1, fallback: 0.5)
        autoMute = defaults.object(forKey: "autoMute") as? Bool ?? true
        expanded = defaults.object(forKey: "expanded") == nil ? true : defaults.bool(forKey: "expanded")
        contrast = defaults.object(forKey: "contrast") as? Bool ?? true
        floating = defaults.object(forKey: "floating") as? Bool ?? true
        showFloatingOnStart = defaults.object(forKey: "showFloatingOnStart") as? Bool ?? true
        if restore, let snapshot = snapshots.load() {
            countdown = snapshot.countdown
            completionStartedAt = snapshot.completionStart
        }
        scheduleTick()
    }

    private static func bounded(_ value: Double, to range: ClosedRange<Double>, fallback: Double) -> Double {
        value.isFinite ? min(range.upperBound, max(range.lowerBound, value)) : fallback
    }

    func setSoundDuration(_ seconds: Double) {
        soundDuration = Self.bounded(seconds, to: Self.completionDelayRange, fallback: Self.defaultSoundDuration).rounded()
        defaults.set(soundDuration, forKey: "soundDuration")
        updateCompletion()
    }

    func setAutoStopDelay(_ seconds: Double) {
        autoStopDelay = Self.bounded(seconds, to: Self.completionDelayRange, fallback: Self.defaultAutoStopDelay).rounded()
        defaults.set(autoStopDelay, forKey: "autoStopDelay")
        updateCompletion()
    }

    func setFloatingOpacity(_ opacity: Double) {
        floatingOpacity = Self.bounded(opacity, to: Self.floatingOpacityRange, fallback: 1)
        defaults.set(floatingOpacity, forKey: "floatingOpacity")
    }

    private static func normalizedFloatingFontSize(_ size: Double) -> Double {
        guard size.isFinite else { return defaultFloatingFontSize }
        return min(floatingFontSizeRange.upperBound, max(floatingFontSizeRange.lowerBound, size.rounded()))
    }

    func setFloatingFontSize(_ size: Double) {
        let size = Self.normalizedFloatingFontSize(size)
        guard size != floatingFontSize else { return }
        floatingFontSize = size
        defaults.set(size, forKey: "floatingFontSize")
    }

    var alarmMuteDeadline: Date? {
        guard soundEnabled, autoMute, volume > 0, isAlarmPlaying else { return nil }
        return completionStartedAt?.addingTimeInterval(soundDuration)
    }
    var completionProgress: (deadline: Date, duration: Double)? {
        guard phase == .finished, let start = completionStartedAt else { return nil }
        if autoStop { return (start.addingTimeInterval(autoStopDelay), autoStopDelay) }
        if let deadline = alarmMuteDeadline { return (deadline, soundDuration) }
        return nil
    }
    var enabledPresets: [Int] { presets.compactMap { $0 } }
    var time: String { Countdown.formatted(countdown.remaining) }
    var phase: Countdown.Phase { countdown.phase }
    var badgeLabel: String {
        if phase == .idle || phase == .paused, countdown.remaining >= 3600 {
            let minutes = Int(ceil(countdown.remaining / 60))
            return "\(minutes / 60)h \(String(format: "%02d", minutes % 60))m"
        }
        return time
    }

    func select(_ seconds: Double) { countdown.select(seconds); didTransition() }
    func startDuration(_ seconds: Double, at now: Date = Date()) {
        guard let next = Countdown(runningFor: seconds, at: now) else { return }
        if next.duration != recentDuration && !enabledPresets.contains(where: { Double($0 * 60) == next.duration }) {
            recentDuration = next.duration
            defaults.set(next.duration, forKey: "recentDuration")
        }
        startNewCountdown(next)
    }
    func preset(_ minutes: Int?) {
        guard let minutes = Self.normalizedPreset(minutes),
              let next = Countdown(runningFor: Double(minutes) * 60, at: Date()) else { return }
        startNewCountdown(next)
    }
    private func startNewCountdown(_ next: Countdown) {
        stopCompletion()
        countdown = next
        showFloatingIfEnabled()
        didTransition()
    }
    private func showFloatingIfEnabled() {
        if showFloatingOnStart && !floating { floating = true }
    }
    func primary() {
        let previous = phase
        switch phase {
        case .idle:
            countdown.start()
            showFloatingIfEnabled()
        case .paused: countdown.start()
        case .running: countdown.pause()
        case .finished: cancel(); return
        }
        if previous == .running && phase == .finished { beginCompletion() }
        didTransition()
    }
    func adjust(by seconds: Double) {
        if phase == .finished && seconds > 0 { startDuration(seconds); return }
        guard phase == .running || phase == .paused else { return }
        countdown.adjust(by: seconds)
        if phase == .finished { beginCompletion() }
        didTransition()
    }

    func cancel() { stopCompletion(); countdown.cancel(); didTransition() }
    func restart() {
        stopCompletion()
        countdown.restart()
        showFloatingIfEnabled()
        didTransition()
    }

    func tick(at now: Date = Date()) {
        if phase == .finished { updateCompletion(at: now); return }
        guard phase == .running else { return }
        countdown.tick(at: now)
        if phase == .finished {
            beginCompletion()
            didTransition()
        } else {
            scheduleTick()
        }
    }

    func prepareForQuit() {
        if phase == .running { cancel() }
        else { saveSnapshot() }
    }

    private func didTransition() {
        scheduleTick()
        saveSnapshot()
    }

    private func saveSnapshot() {
        snapshots.save(countdown, completionStart: completionStartedAt)
    }

    private func scheduleTick() {
        scheduler?.schedule(deadline: countdown.deadline) { [weak self] in self?.tick() }
    }

    func handleRestoredCompletion() {
        guard phase == .finished else { return }
        beginCompletion(restoring: true)
        if phase == .finished { saveSnapshot() }
    }

    func setLogin(_ enabled: Bool) {
        do {
            if enabled { try SMAppService.mainApp.register() }
            else { try SMAppService.mainApp.unregister() }
            loginEnabled = SMAppService.mainApp.status == .enabled
            loginError = SMAppService.mainApp.status == .requiresApproval
                ? "Allow Pomo in System Settings → General → Login Items." : nil
        } catch {
            loginEnabled = SMAppService.mainApp.status == .enabled
            loginError = "Couldn’t update login items. Run Pomo from Applications and try again."
        }
    }

    private func beginCompletion(restoring: Bool = false) {
        if !restoring || completionStartedAt == nil { completionStartedAt = Date() }
        updateCompletion()
        if phase == .finished { onFinish?() }
    }

    /// Reconcile both deadlines after settings changes, wake, or a delayed callback.
    func updateCompletion(at now: Date = Date()) {
        guard phase == .finished, let start = completionStartedAt else { return }
        completionTimer = nil
        if autoStop, now >= start.addingTimeInterval(autoStopDelay) {
            cancel()
            onAutoStop?()
            return
        }
        let shouldSound = soundEnabled && volume > 0 && (!autoMute || now < start.addingTimeInterval(soundDuration))
        if shouldSound { startSound() } else { stopSound() }
        var deadlines: [Date] = []
        if autoStop { deadlines.append(start.addingTimeInterval(autoStopDelay)) }
        if shouldSound && autoMute { deadlines.append(start.addingTimeInterval(soundDuration)) }
        if let next = deadlines.filter({ $0 > now }).min() {
            completionTimer = MainRunLoopTimer(fire: next) { [weak self] in
                self?.updateCompletion()
            }
        }
    }

    @discardableResult func previewAlarm() -> Bool {
        guard soundEnabled, volume > 0, !isAlarmPlaying else { return false }
        return player.playPreview(alarmSound, volume: volume)
    }

    func stopVolumePreview() { player.stopPreview() }

    private func startSound() {
        guard !isAlarmPlaying, player.prepare(alarmSound, volume: volume) else { return }
        isAlarmPlaying = true
        player.ring()
        alarmTimer = MainRunLoopTimer(fire: Date().addingTimeInterval(2), interval: 2) { [weak self] in
            guard let self else { return }
            self.updateCompletion()
            if self.isAlarmPlaying { self.player.ring() }
        }
    }

    private func stopSound() {
        alarmTimer = nil
        player.stop()
        if isAlarmPlaying { isAlarmPlaying = false }
    }
    private func stopCompletion() {
        completionTimer = nil
        stopSound()
        if completionStartedAt != nil { completionStartedAt = nil }
    }
}
