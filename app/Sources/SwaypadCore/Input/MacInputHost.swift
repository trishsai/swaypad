import AppKit
import Carbon.HIToolbox

/// The real Mac behind `TrackpadInput`. Documented API only.
///
/// The focus path is the one proven with a real finger: Swaypad activates, a key panel with a
/// view accepting indirect touches covers the pointer's screen, and focus is handed back after.
@MainActor
final class MacInputHost: InputHost {
    var signal: ((HostSignal) -> Void)?
    private(set) var lastOtherApp: FrontApp?

    private var panel: CapturePanel?
    /// True from taking focus until it is handed back.
    private var isCapturing = false
    private var raiser: NSObjectProtocol?
    private var previousKey: NSWindow?
    private var hotKeys: [EventHotKeyRef] = []
    private var handler: EventHandlerRef?
    private var monitors: [Any] = []
    private var observers: [NSObjectProtocol] = []
    private var ticker: Timer?
    private var activity: NSObjectProtocol?
    private let watchdog = Watchdog()
    private var tap: CFMachPort?
    private var tapWanted = false
    private var swallowedDown = false
    private var anchor: CGPoint?
    private var frozenAt: TimeInterval = 0
    private var warping = false

    private nonisolated static let signature: OSType = 0x5357504B // 'SWPK'
    static let behind = NSWindow.Level(rawValue: NSWindow.Level.normal.rawValue - 1)

    var now: TimeInterval { ProcessInfo.processInfo.systemUptime }
    var isTrusted: Bool { AXIsProcessTrusted() }
    var selfPID: pid_t { ProcessInfo.processInfo.processIdentifier }
    var frontApp: FrontApp? { NSWorkspace.shared.frontmostApplication.map(Self.describe) }
    var isActive: Bool { NSApp.isActive }
    var hasFocus: Bool { NSApp.isActive && panel?.isKeyWindow == true }
    var hasVisibleWindow: Bool { NSApp.windows.contains { isOrdinary($0) && $0.canBecomeMain } }

    private static func describe(_ app: NSRunningApplication) -> FrontApp {
        FrontApp(name: app.localizedName ?? "the front app", bundleID: app.bundleIdentifier, pid: app.processIdentifier)
    }

    private func isOrdinary(_ w: NSWindow) -> Bool { w.level == .normal && w.isVisible && !w.isMiniaturized }

    // MARK: Keys

    static func parts(_ flags: CGEventFlags) -> Set<KeyPart> {
        var parts = Set<KeyPart>()
        if flags.contains(.maskControl) { parts.insert(.control) }
        if flags.contains(.maskAlternate) { parts.insert(.option) }
        if flags.rawValue & 0x40 != 0 { parts.insert(.rightOption) }   // NX_DEVICERALTKEYMASK
        if flags.contains(.maskShift) { parts.insert(.shift) }
        if flags.contains(.maskCommand) { parts.insert(.command) }
        if flags.rawValue & 0x10 != 0 { parts.insert(.rightCommand) }  // NX_DEVICERCMDKEYMASK
        if flags.contains(.maskSecondaryFn) { parts.insert(.function) }
        return parts
    }

    func polledKeys() -> Set<KeyPart> {
        var parts = Self.parts(CGEventSource.flagsState(.combinedSessionState))
        if CGEventSource.keyState(.combinedSessionState, key: CGKeyCode(kVK_Space)) { parts.insert(.space) }
        return parts
    }

    func keyPressCount() -> UInt32 { CGEventSource.counterForEventType(.combinedSessionState, eventType: .keyDown) }

    func listen(_ key: ActivationKey) throws {
        unlisten()
        raiseLoweredWindowsOnUse()
        lastOtherApp = frontApp.flatMap { $0.pid == selfPID ? lastOtherApp : $0 }
        observe(NSWorkspace.shared.notificationCenter, NSWorkspace.didActivateApplicationNotification) { host in
            if let app = host.frontApp, app.pid != host.selfPID { host.lastOtherApp = app }
        }
        observe(NSWorkspace.shared.notificationCenter, NSWorkspace.activeSpaceDidChangeNotification) { $0.signal?(.interrupted) }
        observe(.default, NSApplication.didChangeScreenParametersNotification) { $0.signal?(.interrupted) }
        if key == .hotKey { try registerHotKeys() }
        do { // for the hot key too: ⌃⌥ going down is the moment to get the guide ready
            let changed: (NSEvent) -> Void = { [weak self] in self?.flagsChanged($0) }
            if let global = NSEvent.addGlobalMonitorForEvents(matching: .flagsChanged, handler: changed) { monitors.append(global) }
            if let local = NSEvent.addLocalMonitorForEvents(matching: .flagsChanged, handler: { changed($0); return $0 }) { monitors.append(local) }
        }
    }

    /// Kept for the life of the app, so a lowered window comes back even while paused. Only a host
    /// that listens does this: another one would not know a capture was under way.
    private func raiseLoweredWindowsOnUse() {
        guard raiser == nil else { return }
        raiser = NotificationCenter.default.addObserver(forName: NSWindow.didBecomeKeyNotification, object: nil, queue: .main) { [weak self] note in
            let window = note.object as? NSWindow
            MainActor.assumeIsolated {
                if let self, !self.isCapturing, let window, window.level == Self.behind { window.level = .normal }
            }
        }
    }

    private func flagsChanged(_ event: NSEvent) {
        signal?(.modifiers(Self.parts(CGEventFlags(rawValue: UInt64(event.modifierFlags.rawValue)))))
    }

    private func observe(_ center: NotificationCenter, _ name: Notification.Name, _ run: @escaping @MainActor (MacInputHost) -> Void) {
        observers.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { if let self { run(self) } }
        })
    }

    private func registerHotKeys() throws {
        var types = [EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed)),
                     EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyReleased))]
        InstallEventHandler(GetApplicationEventTarget(), { _, event, context in
            var id = EventHotKeyID()
            guard let context, GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                                                 nil, MemoryLayout<EventHotKeyID>.size, nil, &id) == noErr,
                  id.signature == MacInputHost.signature else { return OSStatus(eventNotHandledErr) }
            let down = GetEventKind(event) == UInt32(kEventHotKeyPressed)
            MainActor.assumeIsolated {
                Unmanaged<MacInputHost>.fromOpaque(context).takeUnretainedValue().signal?(.hotKey(down: down, shift: id.id == 2))
            }
            return noErr
        }, 2, &types, Unmanaged.passUnretained(self).toOpaque(), &handler)
        // ⌃⌥⇧Space too, so Shift can be down first for the coding-agent layer.
        for (id, modifiers) in [(UInt32(1), controlKey | optionKey), (2, controlKey | optionKey | shiftKey)] {
            var ref: EventHotKeyRef?
            let status = RegisterEventHotKey(UInt32(kVK_Space), UInt32(modifiers), EventHotKeyID(signature: Self.signature, id: id),
                                             GetApplicationEventTarget(), 0, &ref)
            if status == noErr, let ref { hotKeys.append(ref) }
            else if id == 1 {
                unlisten()
                throw ProfileError("macOS would not give Swaypad ⌃⌥Space (error \(status)). Another app may own it. Quit that app, or choose another activation key.")
            }
        }
    }

    /// Self check only: builds the Carbon event in this process. It tests the handler, not the keyboard.
    static func sendSyntheticHotKey(down: Bool) {
        var event: EventRef?
        CreateEvent(nil, OSType(kEventClassKeyboard), UInt32(down ? kEventHotKeyPressed : kEventHotKeyReleased), 0, 0, &event)
        guard let event else { return }
        var id = EventHotKeyID(signature: signature, id: 1)
        SetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), MemoryLayout<EventHotKeyID>.size, &id)
        SendEventToEventTarget(event, GetApplicationEventTarget())
        ReleaseEvent(event)
    }

    func unlisten() {
        hotKeys.forEach { UnregisterEventHotKey($0) }
        hotKeys = []
        if let handler { RemoveEventHandler(handler) }
        handler = nil
        monitors.forEach { NSEvent.removeMonitor($0) }
        monitors = []
        observers.forEach { NSWorkspace.shared.notificationCenter.removeObserver($0); NotificationCenter.default.removeObserver($0) }
        observers = []
    }

    // MARK: Timer

    func setTicking(_ on: Bool) {
        if on, ticker == nil {
            // App Nap would slow the release and focus checks of a background app.
            activity = ProcessInfo.processInfo.beginActivity(options: .userInitiatedAllowingIdleSystemSleep, reason: "reading a trackpad gesture")
            let timer = Timer(timeInterval: 1.0 / 60, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated { self?.signal?(.tick) }
            }
            RunLoop.main.add(timer, forMode: .common)
            ticker = timer
        } else if !on {
            ticker?.invalidate()
            ticker = nil
            if let activity { ProcessInfo.processInfo.endActivity(activity) }
            activity = nil
        }
    }

    // MARK: Panel and focus

    func showPanel() {
        hidePanel()
        let mouse = NSEvent.mouseLocation
        guard let screen = NSScreen.screens.first(where: { $0.frame.contains(mouse) }) ?? NSScreen.main else { return }
        let panel = CapturePanel(screen.frame)
        let view = CaptureView(frame: NSRect(origin: .zero, size: screen.frame.size))
        view.signal = { [weak self] in self?.signal?($0) }
        panel.contentView = view
        panel.orderFrontRegardless()
        self.panel = panel
        watchdog.arm()
    }

    func takeFocus() {
        guard let panel else { return }
        isCapturing = true
        if NSApp.isActive { previousKey = previousKey ?? (NSApp.keyWindow === panel ? nil : NSApp.keyWindow) }
        else { holdWindowsBack() }
        // The deprecated call is deliberate: it is what delivered real touches. The plain `activate()`
        // is only a request, which macOS may refuse for an app the user has not clicked.
        NSApp.activate(ignoringOtherApps: true)
        panel.makeKeyAndOrderFront(nil)
        panel.makeFirstResponder(panel.contentView)
    }

    /// Activating would raise Swaypad's own window over the user's work, and no ordering call can
    /// put it back below another app's window. A level under normal can: it stays behind until the
    /// user clicks or opens it, which sets it back.
    private func holdWindowsBack() {
        // Activating also unhides a hidden app, so then every window it could bring back is lowered.
        for w in NSApp.windows where w.level == .normal && !w.isMiniaturized && (NSApp.isHidden || (w.isVisible && w.isOnActiveSpace)) {
            w.level = Self.behind
        }
    }

    func hidePanel() {
        watchdog.disarm()
        guard let panel else { return }
        self.panel = nil
        panel.orderOut(nil)
        panel.contentView = nil
        if let previousKey, previousKey.isVisible { previousKey.makeKey() }
        previousKey = nil
    }

    func giveFocus(to app: FrontApp, retry: Bool) {
        guard let running = NSRunningApplication(processIdentifier: app.pid) else { return }
        if retry { NSApp.deactivate() }
        NSApp.yieldActivation(to: running)
        running.activate()
    }

    func captureEnded() { isCapturing = false }

    // MARK: Pointer

    func freezePointer() {
        guard anchor == nil, let location = CGEvent(source: nil)?.location else { return }
        anchor = location
        frozenAt = now
        warping = false
        CGAssociateMouseAndMouseCursorPosition(0)
    }

    /// Disassociating does not always hold for this app, so warp back if the pointer still moves.
    func holdPointer() {
        guard let anchor, let location = CGEvent(source: nil)?.location else { return }
        if now - frozenAt < 0.15 { self.anchor = location; return }
        if !warping && hypot(location.x - anchor.x, location.y - anchor.y) > 4 { warping = true }
        if warping {
            CGWarpMouseCursorPosition(anchor)
            CGAssociateMouseAndMouseCursorPosition(1)     // also ends the pause a warp causes
        }
    }

    func releasePointer() {
        anchor = nil
        CGAssociateMouseAndMouseCursorPosition(1)
    }

    // MARK: Event tap

    /// Reads gesture events the way ris58h/Touch-Tab does and swallows the pointer meanwhile.
    /// Only tried with Accessibility, so it never raises a permission prompt.
    func startTap() -> Bool {
        guard isTrusted else { return false }
        if tap == nil {
            let types: [NSEvent.EventType] = [.gesture, .mouseMoved, .scrollWheel, .leftMouseDragged, .rightMouseDragged,
                                              .leftMouseDown, .leftMouseUp, .rightMouseDown, .rightMouseUp, .keyDown]
            let mask = types.reduce(CGEventMask(0)) { $0 | (1 << $1.rawValue) }
            let callback: CGEventTapCallBack = { _, type, event, info in
                let pass = Unmanaged.passUnretained(event)
                guard let info else { return pass }
                return MainActor.assumeIsolated {
                    Unmanaged<MacInputHost>.fromOpaque(info).takeUnretainedValue().tapped(type, event) ? nil : pass
                }
            }
            guard let port = CGEvent.tapCreate(tap: .cghidEventTap, place: .headInsertEventTap, options: .defaultTap, eventsOfInterest: mask,
                                               callback: callback, userInfo: Unmanaged.passUnretained(self).toOpaque()) else { return false }
            CFRunLoopAddSource(CFRunLoopGetMain(), CFMachPortCreateRunLoopSource(nil, port, 0), .commonModes)
            tap = port
        }
        tapWanted = true
        CGEvent.tapEnable(tap: tap!, enable: true)
        watchdog.arm()
        return true
    }

    /// true swallows the event.
    private func tapped(_ type: CGEventType, _ event: CGEvent) -> Bool {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if tapWanted { signal?(.interrupted) }
            return false
        }
        guard tapWanted, event.getIntegerValueField(.eventSourceUserData) != KeystrokeSender.marker else { return false }
        switch NSEvent.EventType(rawValue: UInt(type.rawValue)) {
        case .gesture:
            if let e = NSEvent(cgEvent: event) { signal?(.touches(TouchSample.from(e.allTouches()))) }
            return true
        case .mouseMoved, .scrollWheel, .leftMouseDragged, .rightMouseDragged:
            signal?(.motion)
            return true
        case .leftMouseDown, .rightMouseDown:
            swallowedDown = true
            signal?(.click)
            return true
        case .leftMouseUp, .rightMouseUp:
            defer { swallowedDown = false }
            return swallowedDown
        case .keyDown:
            // The key itself goes on to the app. Space repeating is the activation key held down.
            if event.getIntegerValueField(.keyboardEventAutorepeat) == 0,
               event.getIntegerValueField(.keyboardEventKeycode) != Int64(kVK_Space) { signal?(.key) }
            return false
        default:
            return false
        }
    }

    func stopTap() {
        watchdog.disarm()
        tapWanted = false
        swallowedDown = false
        if let tap { CGEvent.tapEnable(tap: tap, enable: false) }
    }
}

extension TouchSample {
    static func from(_ touches: Set<NSTouch>) -> [TouchSample] {
        touches.filter { !$0.isResting }.map {
            TouchSample(id: $0.identity.hash, position: $0.normalizedPosition, isDown: $0.phase.isDisjoint(with: [.ended, .cancelled]))
        }
    }
}

/// Over the whole screen while a finger is read, just under the guide.
private final class CapturePanel: NSPanel {
    override var canBecomeKey: Bool { true }

    init(_ frame: NSRect) {
        super.init(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        level = NSWindow.Level(rawValue: NSWindow.Level.screenSaver.rawValue - 1)
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        hidesOnDeactivate = false
        canHide = false
        isReleasedWhenClosed = false
        animationBehavior = .none
        acceptsMouseMovedEvents = true
        ignoresMouseEvents = false      // a clear window lets everything through unless this is set
        setFrame(frame, display: false)
    }
}

private final class CaptureView: NSView {
    var signal: ((HostSignal) -> Void)?

    override init(frame: NSRect) {
        super.init(frame: frame)
        allowedTouchTypes = [.indirect]
        wantsRestingTouches = false
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseMoved, .activeAlways, .inVisibleRect], owner: self))
    }
    required init?(coder: NSCoder) { fatalError("not used") }

    override var acceptsFirstResponder: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    private func forward(_ event: NSEvent) { signal?(.touches(TouchSample.from(event.touches(matching: .any, in: nil)))) }
    override func touchesBegan(with event: NSEvent) { forward(event) }
    override func touchesMoved(with event: NSEvent) { forward(event) }
    override func touchesEnded(with event: NSEvent) { forward(event) }
    override func touchesCancelled(with event: NSEvent) { forward(event) }

    override func mouseMoved(with event: NSEvent) { signal?(.motion) }
    override func mouseDragged(with event: NSEvent) { signal?(.motion) }
    override func rightMouseDragged(with event: NSEvent) { signal?(.motion) }
    override func scrollWheel(with event: NSEvent) { signal?(.motion) }
    override func mouseDown(with event: NSEvent) { signal?(.click) }
    override func rightMouseDown(with event: NSEvent) { signal?(.click) }

    private func typed(_ event: NSEvent) {
        // Space repeating is the activation key held down.
        if !event.isARepeat && event.keyCode != UInt16(kVK_Space) { signal?(.key) }
    }
    override func keyDown(with event: NSEvent) { typed(event) }
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        guard event.type == .keyDown else { return false }
        typed(event)
        return true
    }
    override func flagsChanged(with event: NSEvent) {
        signal?(.modifiers(MacInputHost.parts(CGEventFlags(rawValue: UInt64(event.modifierFlags.rawValue)))))
    }

    override func draw(_ dirtyRect: NSRect) {
        // Invisible in practice, but not fully clear: the proven test panel was drawn too.
        NSColor.black.withAlphaComponent(0.01).setFill()
        dirtyRect.fill()
    }
}

/// Armed only while the trackpad is captured. If the main thread stops, a screen wide panel or a
/// swallowing tap would lock the Mac up, so reconnect the pointer and quit: that removes both.
private final class Watchdog: @unchecked Sendable {
    private let queue = DispatchQueue(label: "app.swaypad.watchdog", qos: .userInteractive)
    private let lock = NSLock()
    private var last = DispatchTime.now()
    private var check: DispatchSourceTimer?
    private var beat: Timer?

    func arm(limit: Double = 3) {
        disarm()
        touch()
        let beat = Timer(timeInterval: 0.25, repeats: true) { [weak self] _ in self?.touch() }
        RunLoop.main.add(beat, forMode: .common)
        self.beat = beat
        let check = DispatchSource.makeTimerSource(queue: queue)
        check.schedule(deadline: .now() + 0.25, repeating: 0.25)
        check.setEventHandler { [weak self] in
            guard let self else { return }
            self.lock.lock()
            let silent = Double(DispatchTime.now().uptimeNanoseconds - self.last.uptimeNanoseconds) / 1e9
            self.lock.unlock()
            if silent > limit {
                CGAssociateMouseAndMouseCursorPosition(1)
                _exit(70)
            }
        }
        check.resume()
        self.check = check
    }

    private func touch() { lock.lock(); last = .now(); lock.unlock() }

    func disarm() {
        check?.cancel(); check = nil
        beat?.invalidate(); beat = nil
    }
}
