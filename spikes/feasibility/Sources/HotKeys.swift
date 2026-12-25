import Carbon.HIToolbox

/// Carbon hot keys need no permission and report both press and release.
enum HotKeys {
    static let signature: OSType = 0x53575044 // 'SWPD'
    static var handlers: [UInt32: (Bool) -> Void] = [:]
    static var refs: [UInt32: EventHotKeyRef] = [:]
    static var installed = false

    static let activationID: UInt32 = 1
    static let emergencyID: UInt32 = 2

    static func install() -> OSStatus {
        if installed { return noErr }
        var types = [EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed)),
                     EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyReleased))]
        let st = InstallEventHandler(GetApplicationEventTarget(), { _, event, _ in
            var id = EventHotKeyID()
            let st = GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                                       nil, MemoryLayout<EventHotKeyID>.size, nil, &id)
            guard st == noErr, id.signature == HotKeys.signature else { return OSStatus(eventNotHandledErr) }
            HotKeys.handlers[id.id]?(GetEventKind(event) == UInt32(kEventHotKeyPressed))
            return noErr
        }, 2, &types, nil, nil)
        installed = st == noErr
        return st
    }

    static func register(_ id: UInt32, keyCode: Int, modifiers: Int, _ handler: @escaping (Bool) -> Void) -> OSStatus {
        _ = install()
        var ref: EventHotKeyRef?
        let st = RegisterEventHotKey(UInt32(keyCode), UInt32(modifiers), EventHotKeyID(signature: signature, id: id),
                                     GetApplicationEventTarget(), 0, &ref)
        if st == noErr, let ref { refs[id] = ref; handlers[id] = handler }
        return st
    }

    static func unregisterAll() {
        refs.values.forEach { UnregisterEventHotKey($0) }
        refs = [:]; handlers = [:]
    }

    /// Test only: builds the Carbon event in-process. It exercises our handler, not the keyboard.
    static func sendSynthetic(_ id: UInt32, pressed: Bool) -> OSStatus {
        var event: EventRef?
        var st = CreateEvent(nil, OSType(kEventClassKeyboard),
                             UInt32(pressed ? kEventHotKeyPressed : kEventHotKeyReleased), 0, 0, &event)
        guard st == noErr, let event else { return st }
        var hk = EventHotKeyID(signature: signature, id: id)
        st = SetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                               MemoryLayout<EventHotKeyID>.size, &hk)
        if st == noErr { st = SendEventToEventTarget(event, GetApplicationEventTarget()) }
        ReleaseEvent(event)
        return st
    }

    /// Is this combination already an enabled macOS system shortcut?
    static func systemShortcutEnabled(keyCode: Int, modifiers: Int) -> Bool? {
        var out: Unmanaged<CFArray>?
        guard CopySymbolicHotKeys(&out) == noErr, let list = out?.takeRetainedValue() as? [[String: Any]] else { return nil }
        return list.contains {
            ($0[kHISymbolicHotKeyCode as String] as? Int) == keyCode &&
            ($0[kHISymbolicHotKeyModifiers as String] as? Int) == modifiers &&
            ($0[kHISymbolicHotKeyEnabled as String] as? Bool) == true
        }
    }
}
