import AppKit

enum AlarmSound: String, CaseIterable {
    case classic = "Classic"
    case bloom = "Bloom"
    case drop = "Drop"
    case wood = "Wood"
    case crystal = "Crystal"
    case zen = "Zen"
    case pulse = "Pulse"
    case ripple = "Ripple"

    var resourceName: String { self == .classic ? "Alarm" : rawValue }

    func load() -> NSSound? {
        guard let url = Bundle.main.url(forResource: resourceName, withExtension: self == .classic ? "wav" : "m4a") else { return nil }
        return NSSound(contentsOf: url, byReference: false)
    }
}

/// Owns audio resources. TimerStore decides when the alarm should ring or stop.
@MainActor
final class AlarmPlayer {
    private let enabled: Bool
    private var preview: NSSound?
    private var alarm: NSSound?

    init(enabled: Bool) { self.enabled = enabled }

    private func load(_ sound: AlarmSound) -> NSSound? {
        sound.load() ?? AlarmSound.classic.load() ?? (NSSound(named: "Glass")?.copy() as? NSSound)
    }

    func setVolume(_ volume: Double) {
        preview?.volume = Float(volume)
        alarm?.volume = Float(volume)
        if volume <= 0 { stopPreview() }
    }

    func playPreview(_ sound: AlarmSound, volume: Double) -> Bool {
        guard enabled else { return false }
        stopPreview()
        preview = load(sound)
        setVolume(volume)
        return preview?.play() ?? false
    }

    func stopPreview() {
        preview?.stop()
        preview = nil
    }

    func prepare(_ sound: AlarmSound, volume: Double) -> Bool {
        stopPreview()
        // Muted validation runs still exercise alarm state and deadlines.
        guard enabled else { return true }
        alarm = load(sound)
        setVolume(volume)
        return alarm != nil
    }

    func ring() { alarm?.play() }

    func stop() {
        alarm?.stop()
        alarm = nil
    }

    deinit {
        preview?.stop()
        alarm?.stop()
    }
}
