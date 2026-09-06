import AppKit
import Carbon.HIToolbox

/// Carbon hot keys need no permission and report both press and release.
enum HotKeys {
    static let signature: OSType = 0x53575054 // 'SWPT'
    static var handlers: [UInt32: (Bool) -> Void] = [:]
    static var refs: [UInt32: EventHotKeyRef] = [:]
    private static var installed = false

    static let activationID: UInt32 = 1
    static let emergencyID: UInt32 = 2

    private static func install() {
        if installed { return }
        var types = [EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed)),
                     EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyReleased))]
        installed = InstallEventHandler(GetApplicationEventTarget(), { _, event, _ in
            var id = EventHotKeyID()
            let st = GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                                       nil, MemoryLayout<EventHotKeyID>.size, nil, &id)
            guard st == noErr, id.signature == HotKeys.signature else { return OSStatus(eventNotHandledErr) }
            HotKeys.handlers[id.id]?(GetEventKind(event) == UInt32(kEventHotKeyPressed))
            return noErr
        }, 2, &types, nil, nil) == noErr
    }

    static func register(_ id: UInt32, keyCode: Int, modifiers: Int, _ handler: @escaping (Bool) -> Void) -> OSStatus {
        install()
        var ref: EventHotKeyRef?
        let st = RegisterEventHotKey(UInt32(keyCode), UInt32(modifiers), EventHotKeyID(signature: signature, id: id),
                                     GetApplicationEventTarget(), 0, &ref)
        if st == noErr, let ref { refs[id] = ref; handlers[id] = handler }
        return st
    }

    /// An exclusive registration fails when anyone already holds the combination. Call this
    /// before registering our own.
    static func heldElsewhere(keyCode: Int, modifiers: Int) -> Bool {
        var ref: EventHotKeyRef?
        let st = RegisterEventHotKey(UInt32(keyCode), UInt32(modifiers), EventHotKeyID(signature: signature, id: 99),
                                     GetApplicationEventTarget(), OptionBits(kEventHotKeyExclusive), &ref)
        if let ref { UnregisterEventHotKey(ref) }
        return st == OSStatus(eventHotKeyExistsErr)
    }

    static func unregisterAll() {
        refs.values.forEach { UnregisterEventHotKey($0) }
        refs = [:]; handlers = [:]
    }

    /// Test only: builds the Carbon event in-process. It exercises our handler, not the keyboard.
    static func sendSynthetic(_ id: UInt32, pressed: Bool) {
        var event: EventRef?
        CreateEvent(nil, OSType(kEventClassKeyboard), UInt32(pressed ? kEventHotKeyPressed : kEventHotKeyReleased), 0, 0, &event)
        guard let event else { return }
        var hk = EventHotKeyID(signature: signature, id: id)
        SetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                          MemoryLayout<EventHotKeyID>.size, &hk)
        SendEventToEventTarget(event, GetApplicationEventTarget())
        ReleaseEvent(event)
    }
}

enum Activation: String, CaseIterable {
    case hotKey, controlOption, rightOption, globe

    var title: String {
        switch self {
        case .hotKey: return "Control + Option + Space"
        case .controlOption: return "Hold Control + Option"
        case .rightOption: return "Hold Right Option"
        case .globe: return "Hold Globe (fn)"
        }
    }
}

/// What is currently held, seen two ways: events our window received, and polling the system.
struct KeyState {
    var globeWindow = false, globePoll = false
    var controlOptionWindow = false, controlOptionPoll = false
    var rightOptionWindow = false, rightOptionPoll = false
    var hotKey = false

    var globe: Bool { globeWindow || globePoll }
    var controlOption: Bool { controlOptionWindow || controlOptionPoll }
    var rightOption: Bool { rightOptionWindow || rightOptionPoll }

    func held(_ a: Activation) -> Bool {
        switch a {
        case .hotKey: return hotKey
        case .controlOption: return controlOption
        case .rightOption: return rightOption
        case .globe: return globe
        }
    }

    mutating func poll() {
        let f = CGEventSource.flagsState(.combinedSessionState)
        globePoll = f.contains(.maskSecondaryFn)
        controlOptionPoll = f.contains([.maskControl, .maskAlternate]) && !f.contains(.maskCommand)
        rightOptionPoll = f.rawValue & 0x40 != 0 || CGEventSource.keyState(.combinedSessionState, key: 61)
    }

    mutating func flagsChanged(_ e: NSEvent) {
        let f = e.modifierFlags
        if e.keyCode == 63 { globeWindow = f.contains(.function) }
        if e.keyCode == 61 { rightOptionWindow = f.rawValue & 0x40 != 0 }
        if !f.contains(.option) { rightOptionWindow = false }
        if !f.contains(.function) { globeWindow = false }
        controlOptionWindow = f.contains([.control, .option]) && !f.contains(.command)
    }

    static func symbols(_ f: NSEvent.ModifierFlags) -> String {
        var s: [String] = []
        if f.contains(.function) { s.append("fn") }
        if f.contains(.control) { s.append("control") }
        if f.contains(.option) { s.append(f.rawValue & 0x40 != 0 ? "right option" : "option") }
        if f.contains(.shift) { s.append("shift") }
        if f.contains(.command) { s.append("command") }
        return s.isEmpty ? "no modifiers" : s.joined(separator: "+")
    }

    /// Key-downs since login, from the window server. A count, not which keys.
    static func keyDownCount() -> UInt32 { CGEventSource.counterForEventType(.combinedSessionState, eventType: .keyDown) }
}

/// Facts that bear on "why did the hot key not arrive". No permission needed for any of them.
struct Diagnostics {
    var hotKeyStatus: OSStatus = 0
    var heldElsewhere = false
    var inputSourceShortcutOn = false
    var keyTapOwners: [String] = []
    var secureInput = false
    var willowRunning = false

    mutating func refresh() {
        inputSourceShortcutOn = Diagnostics.systemShortcutEnabled(keyCode: kVK_Space, modifiers: controlKey | optionKey)
        keyTapOwners = Diagnostics.activeKeyTapOwners()
        secureInput = IsSecureEventInputEnabled()
        willowRunning = !NSRunningApplication.runningApplications(withBundleIdentifier: "com.seewillow.WillowMac").isEmpty
    }

    var summary: String {
        "status=\(hotKeyStatus) heldByAnotherApp=\(heldElsewhere) inputSourceShortcutOn=\(inputSourceShortcutOn) secureInput=\(secureInput) activeKeyTaps=\(keyTapOwners) willowRunning=\(willowRunning)"
    }

    static func systemShortcutEnabled(keyCode: Int, modifiers: Int) -> Bool {
        var out: Unmanaged<CFArray>?
        guard CopySymbolicHotKeys(&out) == noErr, let list = out?.takeRetainedValue() as? [[String: Any]] else { return false }
        return list.contains {
            ($0[kHISymbolicHotKeyCode as String] as? Int) == keyCode &&
            ($0[kHISymbolicHotKeyModifiers as String] as? Int) == modifiers &&
            ($0[kHISymbolicHotKeyEnabled as String] as? Bool) == true
        }
    }

    /// Apps with an enabled tap that may change or swallow key events (system ones left out).
    static func activeKeyTapOwners() -> [String] {
        var n: UInt32 = 0
        guard CGGetEventTapList(0, nil, &n) == .success, n > 0 else { return [] }
        var taps = [CGEventTapInformation](repeating: CGEventTapInformation(), count: Int(n))
        guard CGGetEventTapList(n, &taps, &n) == .success else { return [] }
        let keyMask: UInt64 = (1 << 10) | (1 << 11) | (1 << 12)
        var names: [String] = []
        for t in taps.prefix(Int(n)) where t.enabled && t.options != .listenOnly && t.eventsOfInterest & keyMask != 0 {
            guard t.tappingProcess != getpid(),
                  let app = NSRunningApplication(processIdentifier: t.tappingProcess),
                  let name = app.localizedName,
                  app.bundleURL?.path.hasPrefix("/System") != true else { continue }
            if !names.contains(name) { names.append(name) }
        }
        return names
    }
}
