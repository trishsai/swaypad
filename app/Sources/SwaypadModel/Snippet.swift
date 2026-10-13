import Foundation

/// What a saved snippet may contain. It is typed into whatever has the keyboard, so anything that
/// could act as a key press or hide what it says is refused rather than cleaned up.
public enum Snippet {
    public static let limit = 2000
    /// Characters can be many code units each, so the length on the wire is capped too.
    public static let unitLimit = 8000

    /// Why `text` cannot be saved, or nil when it can.
    public static func problem(_ text: String) -> String? {
        if text.isEmpty { return "The snippet is empty." }
        if text.count > limit || text.utf16.count > unitLimit { return "A snippet can be at most 2,000 characters." }
        if text.unicodeScalars.contains(where: { !allowed($0) }) {
            return "A snippet can hold ordinary text, line breaks and tabs. It has a control or invisible character."
        }
        return nil
    }

    /// Line endings as a text field or another system might write them.
    public static func normalized(_ text: String) -> String {
        text.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
    }

    /// What the editor keeps of what was typed or pasted into it, so nothing that can't be saved is.
    public static func cleaned(_ text: String) -> String {
        var kept = String(String(String.UnicodeScalarView(normalized(text).unicodeScalars.filter(allowed))).prefix(limit))
        while kept.utf16.count > unitLimit { kept.removeLast() }
        return kept
    }

    /// A line break sends the message in many apps, so someone else's snippet with one needs a click.
    public static func hasLineBreak(_ text: String) -> Bool {
        text.unicodeScalars.contains { CharacterSet.newlines.contains($0) }
    }

    static func allowed(_ scalar: Unicode.Scalar) -> Bool {
        if scalar == "\n" || scalar == "\t" || scalar.value == 0x200C || scalar.value == 0x200D { return true }
        // The range macOS uses for arrows and function keys.
        if (0xF700...0xF8FF).contains(scalar.value) { return false }
        // Tag characters are part of some flag emoji.
        if (0xE0020...0xE007F).contains(scalar.value) { return true }
        switch scalar.properties.generalCategory {
        case .control, .format, .surrogate, .lineSeparator, .paragraphSeparator: return false
        default: return true
        }
    }
}
