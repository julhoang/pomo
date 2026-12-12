import AppKit
import Carbon.HIToolbox

/// Register just the chosen combination, without monitoring other apps' keystrokes.
final class GlobalShortcut: ObservableObject {
    struct Binding: Codable, Equatable {
        let code: UInt32
        let modifiers: UInt32
        let label: String

        static let standard = Binding(code: UInt32(kVK_ANSI_T), modifiers: UInt32(controlKey | optionKey), label: "⌃⌥T")

        init(code: UInt32, modifiers: UInt32, label: String) {
            self.code = code
            self.modifiers = modifiers
            self.label = label
        }

        init?(event: NSEvent) {
            let flags = event.modifierFlags
            guard flags.contains(.control) || flags.contains(.option),
                  let key = event.charactersIgnoringModifiers, key.count == 1,
                  key.first?.isLetter == true || key.first?.isNumber == true else { return nil }
            var mask = 0
            var title = ""
            for (flag, bit, symbol) in [(NSEvent.ModifierFlags.control, controlKey, "⌃"),
                                        (.option, optionKey, "⌥"), (.shift, shiftKey, "⇧"), (.command, cmdKey, "⌘")] {
                if flags.contains(flag) { mask |= bit; title += symbol }
            }
            self.init(code: UInt32(event.keyCode), modifiers: UInt32(mask), label: title + key.uppercased())
        }
    }

    @Published private(set) var binding: Binding?
    @Published var recording = false
    @Published private(set) var error: String?
    private var hotKey: EventHotKeyRef?
    private var handler: EventHandlerRef?
    private var action: (() -> Void)?
    private let defaults: UserDefaults
    private let preference = "openTimerShortcut"
    private static let signature: OSType = 0x506F6D6F // Pomo

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        if let data = defaults.data(forKey: preference) {
            binding = try? JSONDecoder().decode(Binding.self, from: data)
        } else {
            binding = .standard
        }
    }

    func enable(_ action: @escaping () -> Void) {
        self.action = action
        var type = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let status = InstallEventHandler(GetApplicationEventTarget(), { _, event, context in
            guard let event, let context else { return OSStatus(eventNotHandledErr) }
            var id = EventHotKeyID()
            guard GetEventParameter(event, EventParamName(kEventParamDirectObject),
                                    EventParamType(typeEventHotKeyID), nil, MemoryLayout<EventHotKeyID>.size,
                                    nil, &id) == noErr, id.signature == GlobalShortcut.signature else {
                return OSStatus(eventNotHandledErr)
            }
            let shortcut = Unmanaged<GlobalShortcut>.fromOpaque(context).takeUnretainedValue()
            if !shortcut.recording { shortcut.action?() }
            return noErr
        }, 1, &type, Unmanaged.passUnretained(self).toOpaque(), &handler)
        guard status == noErr else { error = "Couldn’t enable global shortcuts."; return }
        if let saved = binding { set(saved) }
    }

    func set(_ next: Binding?) {
        recording = false
        error = nil
        if next == binding && hotKey != nil { return }
        var replacement: EventHotKeyRef?
        if let next {
            let id = EventHotKeyID(signature: Self.signature, id: 1)
            guard handler != nil, RegisterEventHotKey(next.code, next.modifiers, id,
                    GetApplicationEventTarget(), UInt32(kEventHotKeyExclusive), &replacement) == noErr else {
                error = "Shortcut unavailable. Try another combination."
                if hotKey == nil { binding = nil }
                return
            }
        }
        if let hotKey { UnregisterEventHotKey(hotKey) }
        hotKey = replacement
        binding = next
        defaults.set(try? JSONEncoder().encode(next), forKey: preference)
    }

    func record(_ event: NSEvent) {
        if event.keyCode == kVK_Escape { recording = false; error = nil; return }
        guard let next = Binding(event: event) else {
            error = "Use Control or Option with a letter or number."
            return
        }
        set(next)
    }

    deinit {
        if let hotKey { UnregisterEventHotKey(hotKey) }
        if let handler { RemoveEventHandler(handler) }
    }
}
