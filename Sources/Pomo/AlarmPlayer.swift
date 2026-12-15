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

/// Stop playback when the player replaces or releases this sound. Keeping
/// cleanup here avoids accessing main-actor state from a nonisolated deinit.
private final class Playback {
    let sound: NSSound

    init(_ sound: NSSound) { self.sound = sound }
    deinit { sound.stop() }
}

/// Owns audio resources. TimerStore decides when the alarm should ring or stop.
@MainActor
final class AlarmPlayer {
    private let enabled: Bool
    private var preview: Playback?
    private var alarm: Playback?

    init(enabled: Bool) { self.enabled = enabled }

    private func load(_ sound: AlarmSound) -> Playback? {
        let audio = sound.load() ?? AlarmSound.classic.load() ?? (NSSound(named: "Glass")?.copy() as? NSSound)
        return audio.map(Playback.init)
    }

    func setVolume(_ volume: Double) {
        preview?.sound.volume = Float(volume)
        alarm?.sound.volume = Float(volume)
        if volume <= 0 { stopPreview() }
    }

    func playPreview(_ sound: AlarmSound, volume: Double) -> Bool {
        guard enabled else { return false }
        stopPreview()
        preview = load(sound)
        setVolume(volume)
        return preview?.sound.play() ?? false
    }

    func stopPreview() { preview = nil }

    func prepare(_ sound: AlarmSound, volume: Double) -> Bool {
        stopPreview()
        // Muted validation runs still exercise alarm state and deadlines.
        guard enabled else { return true }
        alarm = load(sound)
        setVolume(volume)
        return alarm != nil
    }

    func ring() { alarm?.sound.play() }
    func stop() { alarm = nil }
}
