import AppKit
import ApplicationServices
import Carbon.HIToolbox

struct Shortcut {
    var label: String
    var char: String        // what the menu shows, e.g. "1" or "["
    var keyCode: CGKeyCode  // ANSI position; layout dependent (see layoutCharacter)
    var flags: CGEventFlags
}

struct ProbeProfile {
    var name: String
    var bundleIDs: [String]
    var left: Shortcut?
    var right: Shortcut?

    static let all = [
        ProbeProfile(name: "Calculator", bundleIDs: ["com.apple.calculator"],
                     left: Shortcut(label: "Basic", char: "1", keyCode: 18, flags: .maskCommand),
                     right: Shortcut(label: "Scientific", char: "2", keyCode: 19, flags: .maskCommand)),
        ProbeProfile(name: "Browser", bundleIDs: ["com.apple.Safari", "com.google.Chrome"],
                     left: Shortcut(label: "Back", char: "[", keyCode: 33, flags: .maskCommand),
                     right: Shortcut(label: "Forward", char: "]", keyCode: 30, flags: .maskCommand)),
        ProbeProfile(name: "Editor", bundleIDs: ["com.apple.TextEdit", "com.apple.dt.Xcode"]),
    ]
    static let fallback = ProbeProfile(name: "System", bundleIDs: [])
    static func resolve(_ bundleID: String?) -> ProbeProfile {
        all.first { bundleID != nil && $0.bundleIDs.contains(bundleID!) } ?? fallback
    }
}

enum MenuCheck {
    enum Result: String { case enabled, disabled, missing, unavailable }

    /// AXMenuItemCmdModifiers: 1 shift, 2 option, 4 control, 8 means "no command".
    static func flags(fromAX m: Int) -> CGEventFlags {
        var f: CGEventFlags = []
        if m & 8 == 0 { f.insert(.maskCommand) }
        if m & 1 != 0 { f.insert(.maskShift) }
        if m & 2 != 0 { f.insert(.maskAlternate) }
        if m & 4 != 0 { f.insert(.maskControl) }
        return f
    }

    static func matches(cmdChar: String?, virtualKey: Int?, modifiers: Int, _ s: Shortcut) -> Bool {
        let sameKey: Bool
        if let c = cmdChar, !c.isEmpty { sameKey = c.uppercased() == s.char.uppercased() }
        else if let v = virtualKey { sameKey = v == Int(s.keyCode) }   // arrows, Tab and similar have no char
        else { sameKey = false }
        return sameKey && flags(fromAX: modifiers) == s.flags
    }

    private static func attr(_ e: AXUIElement, _ name: String) -> Any? {
        var v: CFTypeRef?
        return AXUIElementCopyAttributeValue(e, name as CFString, &v) == .success ? v : nil
    }

    /// Needs Accessibility. Not called otherwise.
    static func check(pid: pid_t, _ s: Shortcut) -> Result {
        guard AXIsProcessTrusted() else { return .unavailable }
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 0.25)
        guard let bar = attr(app, kAXMenuBarAttribute) else { return .unavailable }
        func search(_ e: AXUIElement, _ depth: Int) -> Result? {
            if matches(cmdChar: attr(e, kAXMenuItemCmdCharAttribute) as? String,
                       virtualKey: attr(e, kAXMenuItemCmdVirtualKeyAttribute) as? Int,
                       modifiers: attr(e, kAXMenuItemCmdModifiersAttribute) as? Int ?? 0, s),
               attr(e, kAXRoleAttribute) as? String == kAXMenuItemRole {
                return (attr(e, kAXEnabledAttribute) as? Bool) == true ? .enabled : .disabled
            }
            guard depth < 6, let kids = attr(e, kAXChildrenAttribute) as? [AXUIElement] else { return nil }
            for k in kids { if let r = search(k, depth + 1) { return r } }
            return nil
        }
        return search(bar as! AXUIElement, 0) ?? .missing
    }
}

enum Keys {
    static func events(_ s: Shortcut) -> [CGEvent] {
        let src = CGEventSource(stateID: .hidSystemState)
        return [true, false].compactMap { down in
            let e = CGEvent(keyboardEventSource: src, virtualKey: s.keyCode, keyDown: down)
            e?.flags = s.flags
            return e
        }
    }

    /// Needs post-event access. Callers check first.
    static func post(_ s: Shortcut) { events(s).forEach { $0.post(tap: .cghidEventTap) } }

    /// Media and brightness keys (NX_KEYTYPE_*). Built here, never posted by the self test.
    static func auxKey(_ type: Int, down: Bool) -> NSEvent? {
        NSEvent.otherEvent(with: .systemDefined, location: .zero,
                           modifierFlags: NSEvent.ModifierFlags(rawValue: down ? 0xA00 : 0xB00),
                           timestamp: 0, windowNumber: 0, context: nil, subtype: 8,
                           data1: (type << 16) | ((down ? 0xA : 0xB) << 8), data2: -1)
    }

    /// What the current keyboard layout produces for a virtual key code.
    static func layoutCharacter(_ code: CGKeyCode) -> String? {
        guard let src = TISCopyCurrentASCIICapableKeyboardLayoutInputSource()?.takeRetainedValue(),
              let ptr = TISGetInputSourceProperty(src, kTISPropertyUnicodeKeyLayoutData) else { return nil }
        let data = Unmanaged<CFData>.fromOpaque(ptr).takeUnretainedValue() as Data
        var dead: UInt32 = 0, length = 0
        var chars = [UniChar](repeating: 0, count: 4)
        let st = data.withUnsafeBytes { raw -> OSStatus in
            UCKeyTranslate(raw.bindMemory(to: UCKeyboardLayout.self).baseAddress!, code, UInt16(kUCKeyActionDisplay), 0,
                           UInt32(LMGetKbdType()), OptionBits(kUCKeyTranslateNoDeadKeysMask), &dead, 4, &length, &chars)
        }
        return st == noErr ? String(utf16CodeUnits: chars, count: length) : nil
    }
}
