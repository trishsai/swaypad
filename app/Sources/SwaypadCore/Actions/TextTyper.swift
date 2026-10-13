import AppKit
import Carbon.HIToolbox

/// Types a saved snippet as Unicode key events. The clipboard is not touched, no Return key is
/// pressed, and nothing about the text is logged or reported beyond how long it was.
@MainActor
final class TextTyper {
    /// What the Mac is asked, so the rules can be tested without typing anything.
    struct Host {
        var isTrusted: () -> Bool = { AXIsProcessTrusted() && CGPreflightPostEventAccess() }
        /// On while a password field, or anything else asking for privacy, has the keyboard.
        var isSecure: () -> Bool = { IsSecureEventInputEnabled() }
        var frontPID: () -> pid_t? = { NSWorkspace.shared.frontmostApplication?.processIdentifier }
        var post: (CGEvent) -> Void = { $0.post(tap: .cghidEventTap) }
        /// A little room between pieces, so an app keeps up.
        var pause: () async -> Void = { try? await Task.sleep(for: .milliseconds(8)) }
    }

    /// What one keyboard event carries reliably.
    static let chunkUnits = 20
    static let secureInput = "Secure input is on, usually because a password field has the keyboard, so nothing was typed."

    private let host: Host
    private var stops = 0

    init(host: Host = Host()) { self.host = host }

    /// Ends whatever is being typed before its next piece.
    func stop() { stops += 1 }

    func problem() -> String? {
        if !host.isTrusted() { return KeystrokeSender.needsAccess }
        return host.isSecure() ? Self.secureInput : nil
    }

    func type(_ text: String, to app: FrontApp) async -> ActionResult {
        if let problem = Snippet.problem(text) { return .failed("\(problem) Change it in Controls.") }
        guard host.isTrusted() else { return .failed(KeystrokeSender.needsAccess) }
        let run = stops, total = text.count
        var typed = 0
        for chunk in Self.chunks(text) {
            var reason: String?
            if stops != run { reason = "Swaypad was stopped" }
            else if host.isSecure() { reason = "secure input came on, usually for a password field" }
            else if host.frontPID() != app.pid { reason = "\(app.name) is no longer in front" }
            if let reason {
                if typed == 0 { return .failed(host.isSecure() ? Self.secureInput : "Nothing was typed because \(reason).") }
                return .failed("Typed \(typed) of \(total) characters, then stopped because \(reason).")
            }
            guard let events = Self.events(chunk.units) else { return .failed("macOS would not create the key press. Try again.") }
            events.forEach(host.post)
            typed += chunk.characters
            if typed < total { await host.pause() }
        }
        return .ok("Typed \(total) character\(total == 1 ? "" : "s").")
    }

    /// Pieces of at most `chunkUnits` code units that never split a character, unless one character
    /// is longer than a whole piece.
    static func chunks(_ text: String) -> [(units: [UniChar], characters: Int)] {
        var found: [(units: [UniChar], characters: Int)] = []
        var units: [UniChar] = [], characters = 0
        func flush() {
            if !units.isEmpty { found.append((units, characters)) }
            units = []; characters = 0
        }
        for character in text {
            let next = Array(String(character).utf16)
            if units.count + next.count > chunkUnits { flush() }
            if next.count <= chunkUnits { units += next; characters += 1; continue }
            // Split between scalars, so no half of a surrogate pair is ever sent.
            for scalar in character.unicodeScalars {
                let part = Array(String(scalar).utf16)
                if units.count + part.count > chunkUnits { flush() }
                units += part
            }
            characters = 1
            flush()
        }
        flush()
        return found
    }

    /// Key down and up carrying the text itself. No modifiers, so a held activation key is not mixed in.
    static func events(_ units: [UniChar]) -> [CGEvent]? {
        let source = CGEventSource(stateID: .privateState)
        let events = [true, false].compactMap { CGEvent(keyboardEventSource: source, virtualKey: 0, keyDown: $0) }
        guard events.count == 2 else { return nil }
        for event in events {
            event.flags = []
            event.keyboardSetUnicodeString(stringLength: units.count, unicodeString: units)
            event.setIntegerValueField(.eventSourceUserData, value: KeystrokeSender.marker)
        }
        return events
    }
}
