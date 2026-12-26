import Carbon.HIToolbox
import Foundation

/// An enabled macOS shortcut, with Carbon modifier bits.
public struct SystemShortcut: Equatable, Sendable {
    public var keyCode: Int
    public var modifiers: Int
    public init(keyCode: Int, modifiers: Int) { self.keyCode = keyCode; self.modifiers = modifiers }
}

/// The settings and running apps that can fight with a gesture. Read only; Swaypad never changes them.
public struct SystemSnapshot: Equatable, Sendable {
    /// AppleFnUsageType: 0 does nothing, 1 input source, 2 emoji, 3 dictation. nil when never set.
    public var globeAction: Int?
    public var shortcuts: [SystemShortcut] = []
    public var rightEdgeSwipe = false
    public var threeFingerDrag = false
    public var controlScrollZoom = false
    public var hasAccessibility = false
    public var runningBundleIDs: Set<String> = []
    public init() {}

    public static func read(hasAccessibility: Bool, running: Set<String>) -> SystemSnapshot {
        var s = SystemSnapshot()
        s.hasAccessibility = hasAccessibility
        s.runningBundleIDs = running
        func value(_ key: String, _ domain: String) -> Any? {
            CFPreferencesAppSynchronize(domain as CFString) // another app changes these
            return CFPreferencesCopyAppValue(key as CFString, domain as CFString)
        }
        s.globeAction = value("AppleFnUsageType", "com.apple.HIToolbox") as? Int
        let pads = ["com.apple.AppleMultitouchTrackpad", "com.apple.driver.AppleBluetoothMultitouch.trackpad"]
        // Absent means the default, which is on.
        s.rightEdgeSwipe = pads.contains { (value("TrackpadTwoFingerFromRightEdgeSwipeGesture", $0) as? Int ?? 3) != 0 }
        s.threeFingerDrag = pads.contains { value("TrackpadThreeFingerDrag", $0) as? Bool == true }
        s.controlScrollZoom = value("closeViewScrollWheelToggle", "com.apple.universalaccess") as? Bool == true
            && (value("HIDScrollZoomModifierMask", "com.apple.universalaccess") as? Int ?? Int(CGEventFlags.maskControl.rawValue)) == Int(CGEventFlags.maskControl.rawValue)
        var list: Unmanaged<CFArray>?
        if CopySymbolicHotKeys(&list) == noErr, let entries = list?.takeRetainedValue() as? [[String: Any]] {
            s.shortcuts = entries.compactMap { e in
                guard e[kHISymbolicHotKeyEnabled as String] as? Bool == true,
                      let code = e[kHISymbolicHotKeyCode as String] as? Int,
                      let modifiers = e[kHISymbolicHotKeyModifiers as String] as? Int else { return nil }
                return SystemShortcut(keyCode: code, modifiers: modifiers)
            }
        }
        return s
    }
}

public enum ConflictDetector {
    private static let keyboard = URL(string: "x-apple.systempreferences:com.apple.Keyboard-Settings.extension")
    private static let trackpad = URL(string: "x-apple.systempreferences:com.apple.Trackpad-Settings.extension")
    private static let accessibility = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")
    private static let accessibilitySettings = URL(string: "x-apple.systempreferences:com.apple.Accessibility-Settings.extension")

    /// Apps that commonly use the Fn key or trackpad gestures.
    static let neighbours = [("com.hegenberg.BetterTouchTool", "BetterTouchTool"), ("com.seewillow.WillowMac", "Willow Voice"),
                             ("com.electron.wispr-flow", "Wispr Flow"), ("co.highlyopinionated.swish", "Swish"),
                             ("com.brassmonkery.Multitouch", "Multitouch"), ("org.pqrs.Karabiner-Menu", "Karabiner-Elements")]

    public static func system(_ s: SystemSnapshot, key: ActivationKey) -> [Conflict] {
        var found = [Conflict]()
        if key == .globe && s.globeAction != 0 {
            let does = switch s.globeAction { case 1: "also changes the input source"; case 2: "also opens the emoji picker"; case 3: "also starts dictation"; default: "may also run a macOS action" }
            found.append(Conflict(id: "globe", severity: .warning, title: "The Globe key \(does)",
                                  detail: "In Keyboard settings, set “Press 🌐︎ key to” to Do Nothing, or choose another activation key.", settingsURL: keyboard))
        }
        if key == .hotKey && s.shortcuts.contains(SystemShortcut(keyCode: kVK_Space, modifiers: controlKey | optionKey)) {
            found.append(Conflict(id: "hotkey", severity: .blocking, title: "⌃⌥Space is already a macOS shortcut",
                                  detail: "Turn off “Select next source in Input menu” under Keyboard Shortcuts, Input Sources, or choose another activation key.", settingsURL: keyboard))
        }
        if s.shortcuts.contains(SystemShortcut(keyCode: kVK_Escape, modifiers: controlKey | optionKey | cmdKey)) {
            found.append(Conflict(id: "emergency", severity: .warning, title: "⌃⌥⌘Esc is already a macOS shortcut",
                                  detail: "Swaypad uses it to stop at once. Change the other shortcut in Keyboard settings.", settingsURL: keyboard))
        }
        if s.rightEdgeSwipe {
            found.append(Conflict(id: "edge-swipe", severity: .info, title: "A two finger swipe from the right edge opens Notification Center",
                                  detail: "If it opens while you use the right edge, turn off Notification Center under Trackpad, More Gestures.", settingsURL: trackpad))
        }
        if s.threeFingerDrag {
            found.append(Conflict(id: "three-finger", severity: .info, title: "Three finger drag is on",
                                  detail: "Use one or two fingers while holding the key. Three fingers will drag instead.", settingsURL: accessibilitySettings))
        }
        if s.controlScrollZoom && key == .controlOption {
            found.append(Conflict(id: "zoom", severity: .warning, title: "Holding Control and scrolling zooms the screen",
                                  detail: "That clashes with Control and Option. Choose another activation key, or change the modifier under Accessibility, Zoom.", settingsURL: accessibilitySettings))
        }
        for (id, name) in neighbours where s.runningBundleIDs.contains(id) {
            found.append(Conflict(id: "app.\(id)", severity: .info, title: "\(name) is running",
                                  detail: "It can use the same key or trackpad gestures. If something odd happens, check its settings."))
        }
        return found
    }

    public static func profile(_ p: Profile, among all: [Profile], _ s: SystemSnapshot) -> [Conflict] {
        var found = [Conflict]()
        let controls = p.controls
        let needsAccess = controls.contains { $0.control.action.needsAccessibility } || p.axes.contains { $0 == .continuous(.brightness) }
        if needsAccess && !s.hasAccessibility {
            found.append(Conflict(id: "access", severity: .blocking, title: "Some controls here need Accessibility",
                                  detail: "Shortcuts, media and brightness keys and window moves do nothing until you allow it.", settingsURL: accessibility))
        }
        // A terminal and its Claude Code layout share an app because the user chose between them.
        let choice = BuiltInProfiles.terminalChoice(for: p.id)
        for other in all where other.id != p.id && choice?.covers(other.id) != true {
            let shared = Set(p.bundleIDs).intersection(other.bundleIDs)
            if !shared.isEmpty {
                found.append(Conflict(id: "claim.\(other.id)", severity: .warning, title: "“\(other.name)” is for the same app",
                                      detail: "Only one is used. Your own profile wins over a built-in, and the newest of yours wins."))
            }
        }
        if p.axes.isEmpty && p.click == nil {
            found.append(Conflict(id: "empty", severity: .warning, title: "This profile does nothing yet", detail: "Give a direction or an edge something to do."))
        }
        for (slot, control) in controls {
            if let problem = control.action.incomplete {
                found.append(Conflict(id: "incomplete.\(slot)", severity: .warning, title: "“\(control.label)” isn’t finished", detail: problem))
            }
            if case .keystroke(let k) = control.action, !k.display.isEmpty {
                let modifiers = (k.command ? cmdKey : 0) | (k.shift ? shiftKey : 0) | (k.option ? optionKey : 0) | (k.control ? controlKey : 0)
                if s.shortcuts.contains(SystemShortcut(keyCode: Int(k.keyCode), modifiers: modifiers)) {
                    found.append(Conflict(id: "system.\(slot)", severity: .warning, title: "\(k.display) is a macOS shortcut",
                                          detail: "macOS will take “\(control.label)” before the app sees it. Change one of the two in Keyboard settings.", settingsURL: keyboard))
                }
            }
        }
        return found
    }
}

extension Profile {
    var axes: [FieldAxis] { [centre.vertical, centre.horizontal, edges.left, edges.right, edges.top, edges.bottom].compactMap { $0 } }

    /// Every bound control, with a stable name for where it sits.
    var controls: [(slot: String, control: Control)] {
        let named: [(String, FieldAxis?)] = [("v", centre.vertical), ("h", centre.horizontal), ("left", edges.left), ("right", edges.right), ("top", edges.top), ("bottom", edges.bottom)]
        var found: [(String, Control)] = named.flatMap { name, axis -> [(String, Control)] in
            guard case .pair(let n, let p)? = axis else { return [] }
            return [("\(name)-", n), ("\(name)+", p)].compactMap { slot, c in c.map { (slot, $0) } }
        }
        if let click { found.append(("click", click)) }
        return found
    }
}

extension Action {
    var needsAccessibility: Bool {
        switch self {
        case .keystroke, .text, .menu, .media, .window, .sendSelection: true
        case .sequence(let steps): steps.contains { $0.needsAccessibility }
        case .screenshot, .microphone, .shortcut, .shell, .openURL, .openApp, .agent: false
        }
    }

    var incomplete: String? {
        func blank(_ s: String) -> Bool { s.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        switch self {
        case .keystroke(let k): return k.display.isEmpty ? "Record the shortcut." : nil
        case .menu(let path): return path.count < 2 || path.contains(where: blank) ? "Choose a menu command." : nil
        case .shortcut(let n), .sendSelection(let n): return blank(n) ? "Enter the shortcut’s name from the Shortcuts app." : nil
        case .shell(_, let c, _): return blank(c) ? "Enter the command." : nil
        case .openURL(let u):
            if case .failure(let refusal) = LinkPolicy.url(u) { return refusal.message }
            return nil
        case .openApp(let bundleID, _): return blank(bundleID) ? "Choose an app." : nil
        case .text(let snippet): return snippet.isEmpty ? "Type the snippet." : Snippet.problem(snippet)
        case .sequence(let steps): return steps.isEmpty ? "Add at least one step." : steps.lazy.compactMap(\.incomplete).first
        case .media, .window, .screenshot, .microphone, .agent: return nil
        }
    }
}
