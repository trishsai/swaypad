import AppKit

/// The media and brightness keys at the top of a Mac keyboard.
@MainActor
enum HardwareKeys {
    enum Key: Int { case brightnessUp = 2, brightnessDown = 3, playPause = 16, next = 17, previous = 18 }

    static func press(_ key: Key) -> ActionResult {
        guard AXIsProcessTrusted(), CGPreflightPostEventAccess() else { return .failed(KeystrokeSender.needsAccess) }
        for down in [true, false] {
            let state = down ? 0xA : 0xB
            guard let event = NSEvent.otherEvent(with: .systemDefined, location: .zero, modifierFlags: .init(rawValue: UInt(state << 8)),
                                                 timestamp: 0, windowNumber: 0, context: nil, subtype: 8,
                                                 data1: (key.rawValue << 16) | (state << 8), data2: -1)?.cgEvent else {
                return .failed("macOS would not create the key press. Try again.")
            }
            event.setIntegerValueField(.eventSourceUserData, value: KeystrokeSender.marker)
            event.post(tap: .cghidEventTap)
        }
        return .ok("Pressed the \(name(key)) key.")
    }

    private static func name(_ k: Key) -> String {
        switch k {
        case .brightnessUp: "brightness up"; case .brightnessDown: "brightness down"
        case .playPause: "play or pause"; case .next: "next track"; case .previous: "previous track"
        }
    }
}
