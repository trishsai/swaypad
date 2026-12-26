import AppKit
import Carbon.HIToolbox
import CoreAudio

/// Ties activation, capture, volume, profiles and the emergency stop together.
final class Controller {
    struct Options {
        var freeze = true            // CGAssociateMouseAndMouseCursorPosition(0) while held
        var useTap = false           // only ever true when the process is trusted
        var swallowGlobe = false     // experiment: drop the key code 179 events
        var postKeys = true
    }
    var options: Options
    let panels = CapturePanels()
    let watchdog = Watchdog()

    private(set) var capturing = false
    private(set) var disabled = false
    private(set) var motion = Motion()
    private(set) var profile = ProbeProfile.fallback
    private(set) var tap: CFMachPort?
    private var tapSource: CFRunLoopSource?
    private var startVolume: Float?
    private var device: AudioDeviceID?
    private var front: NSRunningApplication?
    private var holdTimer: Timer?
    private var drainTimer: Timer?
    private var pollCanSeeModifiers = false
    private var missingTicks = 0
    private var pressedAt = Date()
    private var lastScroll = Date.distantPast
    private var swallowMomentum = false
    private var source = ""

    init(_ options: Options = Options()) { self.options = options }

    // MARK: press and release

    func press(_ source: String) {
        guard !disabled, !capturing else { return }
        finishDrain()
        capturing = true; self.source = source; motion = Motion(); pressedAt = Date()
        front = NSWorkspace.shared.frontmostApplication
        profile = ProbeProfile.resolve(front?.bundleIdentifier)
        device = Volume.defaultDevice()
        startVolume = device.flatMap(Volume.get)
        let flags = CGEventSource.flagsState(.combinedSessionState)
        pollCanSeeModifiers = holdFlags.map { flags.contains($0) } ?? false
        missingTicks = 0
        if !options.useTap {
            panels.show(onScroll: { [weak self] in self?.scroll($0) },
                        onMove: { [weak self] in self?.move($0) },
                        onClick: { Log.line("click while held (swallowed)") })
        }
        var freeze = ""
        if options.freeze { freeze = " associate(false)=\(CGAssociateMouseAndMouseCursorPosition(0).rawValue)" }
        watchdog.arm()
        let t = Timer(timeInterval: 1.0 / 30, repeats: true) { [weak self] _ in self?.tick() }
        RunLoop.main.add(t, forMode: .common); holdTimer = t
        Log.line("press via \(source): capture=\(options.useTap ? "tap" : "panel") front=\(front?.bundleIdentifier ?? "none") profile=\(profile.name) volume=\(startVolume.map { String($0) } ?? "no software volume") flagsStateSeesModifiers=\(pollCanSeeModifiers)\(freeze)")
    }

    private var holdFlags: CGEventFlags? {
        switch source {
        case "hotkey": return [.maskControl, .maskAlternate]
        case "fn": return .maskSecondaryFn
        default: return nil
        }
    }

    /// Safety net for a lost release event, and a hard limit on any single hold.
    private func tick() {
        if Date().timeIntervalSince(pressedAt) > 20 { release(cancel: true, why: "held longer than 20 s"); return }
        guard pollCanSeeModifiers, let want = holdFlags else { return }
        missingTicks = CGEventSource.flagsState(.combinedSessionState).contains(want) ? 0 : missingTicks + 1
        if missingTicks >= 4 { release(cancel: false, why: "poll: modifiers are up") }
    }

    func release(cancel: Bool, why: String = "key up") {
        guard capturing else { return }
        capturing = false
        holdTimer?.invalidate(); holdTimer = nil
        watchdog.disarm()
        let reconnect = CGAssociateMouseAndMouseCursorPosition(1).rawValue
        Log.line("release (\(why)) cancel=\(cancel) travel x=\(Int(motion.x)) y=\(Int(motion.y)) fingers=\(motion.source?.rawValue ?? "none") associate(true)=\(reconnect)")
        if !cancel, motion.lockedVertical == false, abs(motion.x) > 60 {
            fire(motion.x > 0 ? profile.right : profile.left)
        }
        // Fingers may still be flicking: keep swallowing until momentum is over so the app below gets none.
        if Date().timeIntervalSince(lastScroll) < 0.15, !disabled {
            swallowMomentum = true
            restartDrain()
        } else {
            finishDrain()
        }
    }

    private func restartDrain() {
        drainTimer?.invalidate()
        let t = Timer(timeInterval: 0.3, repeats: false) { [weak self] _ in self?.finishDrain() }
        RunLoop.main.add(t, forMode: .common); drainTimer = t
    }

    func finishDrain() {
        drainTimer?.invalidate(); drainTimer = nil
        swallowMomentum = false
        if !capturing { panels.hide() }
    }

    // MARK: motion

    func scroll(_ e: NSEvent) {
        lastScroll = Date()
        if !capturing {
            guard swallowMomentum else { return }
            if e.phase.contains(.began) || e.momentumPhase.contains(.ended) { finishDrain() } else { restartDrain() }
            return
        }
        if !e.momentumPhase.isEmpty { return }
        if motion.scroll(e) { apply() }
    }

    func move(_ e: NSEvent) {
        guard capturing else { return }
        if motion.move(dx: e.deltaX, dy: e.deltaY) { apply() }
    }

    private func apply() {
        guard motion.lockedVertical == true, let d = device, let v0 = startVolume, Volume.canSetVolume(d) else { return }
        let target = min(1, max(0, v0 + Float(motion.y / 400)))
        let st = Volume.set(d, target)
        let read = Volume.get(d) ?? -1
        Log.line("volume wrote=\(target) read=\(read) status=\(st) muted=\(Volume.muted(d).map(String.init) ?? "n/a")")
        panels.status("Volume \(Int((read * 100).rounded()))%")
    }

    private func fire(_ s: Shortcut?) {
        guard let s, let app = front else { Log.line("no action for this direction in profile \(profile.name)"); return }
        guard options.postKeys else { Log.line("action \(s.label): posting switched off"); return }
        guard AXIsProcessTrusted(), CGPreflightPostEventAccess() else {
            Log.line("BLOCKED \(s.label): posting keystrokes needs Accessibility"); return
        }
        let check = MenuCheck.check(pid: app.processIdentifier, s)
        guard check == .enabled else { Log.line("BLOCKED \(s.label): menu check says \(check.rawValue)"); return }
        guard NSWorkspace.shared.frontmostApplication?.processIdentifier == app.processIdentifier else {
            Log.line("BLOCKED \(s.label): front app changed during the hold"); return
        }
        Keys.post(s)
        Log.line("posted \(s.label) to \(app.bundleIdentifier ?? "?")")
    }

    // MARK: event tap (needs Accessibility)

    static func fnTransition(type: CGEventType, keyCode: Int64, flags: CGEventFlags) -> Bool? {
        // Arrow and F keys also carry maskSecondaryFn, so only flagsChanged from key code 63 counts.
        guard type == .flagsChanged, keyCode == 63 else { return nil }
        return flags.contains(.maskSecondaryFn)
    }

    func installTap() -> Bool {
        guard AXIsProcessTrusted() else { return false }   // do not even try when untrusted
        let types: [CGEventType] = [.flagsChanged, .keyDown, .keyUp, .mouseMoved, .leftMouseDragged, .scrollWheel, .leftMouseDown, .leftMouseUp]
        let mask = types.reduce(CGEventMask(0)) { $0 | (1 << $1.rawValue) }
        let callback: CGEventTapCallBack = { _, type, event, info in
            let me = Unmanaged<Controller>.fromOpaque(info!).takeUnretainedValue()
            return me.handle(type, event) ? Unmanaged.passUnretained(event) : nil
        }
        guard let port = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap,
                                           eventsOfInterest: mask, callback: callback,
                                           userInfo: Unmanaged.passUnretained(self).toOpaque()) else { return false }
        tap = port
        tapSource = CFMachPortCreateRunLoopSource(nil, port, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), tapSource, .commonModes)
        CGEvent.tapEnable(tap: port, enable: true)
        return true
    }

    /// Returns true to pass the event on.
    func handle(_ type: CGEventType, _ event: CGEvent) -> Bool {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            Log.line("tap disabled by the system (\(type == .tapDisabledByTimeout ? "timeout" : "user input"))")
            release(cancel: true, why: "tap disabled")
            if let tap, !disabled { CGEvent.tapEnable(tap: tap, enable: true) }
            return true
        }
        let code = event.getIntegerValueField(.keyboardEventKeycode)
        if let down = Controller.fnTransition(type: type, keyCode: code, flags: event.flags) {
            Log.line("tap: Fn/Globe \(down ? "down" : "up")")
            if down { press("fn") } else { release(cancel: false) }
            return true   // flags are passed on; swallowing them is not what stops the Globe action
        }
        if (type == .keyDown || type == .keyUp) {
            if code == 179 {
                Log.line("tap: Globe action key code 179 \(type == .keyDown ? "down" : "up")\(options.swallowGlobe ? " (swallowed)" : "")")
                return !options.swallowGlobe
            }
            if type == .keyDown, capturing, source == "fn" { release(cancel: true, why: "another key pressed: Fn is being used as a modifier") }
            return true
        }
        if type == .scrollWheel {
            let momentum = event.getIntegerValueField(.scrollWheelEventMomentumPhase) != 0
            if let e = NSEvent(cgEvent: event), capturing || (swallowMomentum && momentum) { scroll(e); return false }
            swallowMomentum = false
            return true
        }
        guard capturing else { return true }
        if type == .mouseMoved || type == .leftMouseDragged {
            if motion.move(dx: event.getDoubleValueField(.mouseEventDeltaX), dy: event.getDoubleValueField(.mouseEventDeltaY)) { apply() }
            return false
        }
        if type == .leftMouseDown { Log.line("click while held (swallowed)") }
        return false
    }

    // MARK: emergency stop

    func emergencyDisable() {
        disabled = true
        release(cancel: true, why: "EMERGENCY DISABLE")
        finishDrain()
        if let tap { CGEvent.tapEnable(tap: tap, enable: false); CFMachPortInvalidate(tap); self.tap = nil }
        CGAssociateMouseAndMouseCursorPosition(1)
        Log.line("emergency: disabled until relaunch")
    }

    func registerHotKeys() -> (activation: OSStatus, emergency: OSStatus) {
        let a = HotKeys.register(HotKeys.activationID, keyCode: kVK_Space, modifiers: controlKey | optionKey) { [weak self] down in
            if down { self?.press("hotkey") } else { self?.release(cancel: false) }
        }
        let e = HotKeys.register(HotKeys.emergencyID, keyCode: kVK_Escape, modifiers: controlKey | optionKey | cmdKey) { [weak self] down in
            if down { self?.emergencyDisable() }
        }
        return (a, e)
    }
}
