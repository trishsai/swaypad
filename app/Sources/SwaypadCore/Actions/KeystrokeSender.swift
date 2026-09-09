import AppKit
import Carbon.HIToolbox

@MainActor
public enum KeystrokeSender {
    /// Stamped on every event Swaypad posts, so the capture layer can tell them from the user's typing.
    public nonisolated static let marker: Int64 = 0x53575044 // "SWPD"

    static let needsAccess = "Swaypad needs Accessibility to press keys in other apps. Allow it in System Settings, Privacy & Security, Accessibility."

    /// `KeyStroke.keyCode` is a key position on a US keyboard. When the shortcut is a character,
    /// find the key that types it on the current layout.
    public static func resolve(_ stroke: KeyStroke) -> UInt16 {
        guard let wanted = character(of: stroke),
              let source = TISCopyCurrentKeyboardLayoutInputSource()?.takeRetainedValue(),
              let pointer = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData) else { return stroke.keyCode }
        let data = Unmanaged<CFData>.fromOpaque(pointer).takeUnretainedValue() as Data
        return data.withUnsafeBytes { bytes in
            guard let layout = bytes.bindMemory(to: UCKeyboardLayout.self).baseAddress else { return stroke.keyCode }
            func types(_ code: UInt16) -> Bool {
                var dead: UInt32 = 0, length = 0
                var chars = [UniChar](repeating: 0, count: 4)
                // Some layouts switch to a Latin one while ⌘ is down, so translate the way the shortcut is pressed.
                let modifiers = UInt32((stroke.command ? cmdKey : 0) >> 8)
                let status = UCKeyTranslate(layout, code, UInt16(kUCKeyActionDown), modifiers, UInt32(LMGetKbdType()),
                                            OptionBits(kUCKeyTranslateNoDeadKeysMask), &dead, chars.count, &length, &chars)
                return status == noErr && String(utf16CodeUnits: chars, count: length).lowercased() == wanted
            }
            if types(stroke.keyCode) { return stroke.keyCode }
            return (0..<UInt16(128)).first { !(65...92).contains($0) && types($0) } ?? stroke.keyCode
        }
    }

    /// The single printable character in a label like "⇧⌘T". nil for arrows, Tab, F-keys and names.
    nonisolated static func character(of stroke: KeyStroke) -> String? {
        let rest = stroke.display.drop { "⌘⇧⌥⌃".contains($0) }
        guard rest.count == 1, let c = rest.first, c.isASCII, !c.isWhitespace else { return nil }
        return c.lowercased()
    }

    /// Posts the shortcut, but only if `app` is still in front at the last moment.
    public static func send(_ stroke: KeyStroke, to app: FrontApp) -> ActionResult {
        guard AXIsProcessTrusted(), CGPreflightPostEventAccess() else { return .failed(needsAccess) }
        let code = resolve(stroke)
        // A private source, so the activation key still held down is not mixed into the shortcut.
        let source = CGEventSource(stateID: .privateState)
        guard let down = CGEvent(keyboardEventSource: source, virtualKey: code, keyDown: true),
              let up = CGEvent(keyboardEventSource: source, virtualKey: code, keyDown: false) else {
            return .failed("macOS would not create the key press. Try again.")
        }
        var flags: CGEventFlags = []
        if stroke.command { flags.insert(.maskCommand) }
        if stroke.shift { flags.insert(.maskShift) }
        if stroke.option { flags.insert(.maskAlternate) }
        if stroke.control { flags.insert(.maskControl) }
        for event in [down, up] {
            event.flags = flags
            event.setIntegerValueField(.eventSourceUserData, value: marker)
        }
        guard NSWorkspace.shared.frontmostApplication?.processIdentifier == app.pid else {
            return .failed("\(app.name) is no longer in front, so nothing was pressed.")
        }
        down.post(tap: .cghidEventTap)
        up.post(tap: .cghidEventTap)
        return .ok("Sent \(stroke.display).")
    }
}
