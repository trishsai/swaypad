import AppKit
import Carbon.HIToolbox

/// The modes a human drives.
enum Modes {
    static var keep: [Any] = []

    static func run() {
        if has("--ask") {   // only on request: shows the system Accessibility prompt
            _ = AXIsProcessTrustedWithOptions([kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary)
        }
        Log.line(permissionLine())
        if let s = value("--observe").flatMap(Double.init) { observe(s); exit(0) }
        if let s = value("--freeze-test").flatMap(Double.init) { freezeTest(s, die: has("--die")); exit(0) }
        probe()
    }

    static func freezeTest(_ seconds: Double, die: Bool) {
        let s = min(seconds, 10)
        Log.line("freeze test: associate(false)=\(CGAssociateMouseAndMouseCursorPosition(0).rawValue). Move one finger now.")
        var moves = 0
        let m = NSEvent.addGlobalMonitorForEvents(matching: .mouseMoved) { e in
            moves += 1
            if moves % 20 == 1 { Log.line("delta dx=\(e.deltaX) dy=\(e.deltaY) location=\(NSEvent.mouseLocation)") }
        }
        pump(s)
        if let m { NSEvent.removeMonitor(m) }
        Log.line("moves seen=\(moves)")
        if die { Log.line("killing self WITHOUT reconnecting. The pointer should move again at once."); kill(getpid(), SIGKILL) }
        Log.line("associate(true)=\(CGAssociateMouseAndMouseCursorPosition(1).rawValue)")
    }

    /// What can be seen about the keyboard with no permission? Hold Fn, then ⌃⌥Space, while this runs.
    static func observe(_ seconds: Double) {
        _ = HotKeys.register(HotKeys.activationID, keyCode: kVK_Space, modifiers: controlKey | optionKey) { down in
            Log.line("carbon ⌃⌥Space \(down ? "PRESSED" : "RELEASED") keyState(space)=\(CGEventSource.keyState(.combinedSessionState, key: 49))")
        }
        let fnStatus = HotKeys.register(3, keyCode: kVK_Function, modifiers: 0) { down in Log.line("carbon Fn hot key \(down ? "PRESSED" : "RELEASED")") }
        Log.line("RegisterEventHotKey on Fn alone returned \(fnStatus)")
        var flagEvents = 0, keyEvents = 0
        let m = NSEvent.addGlobalMonitorForEvents(matching: [.flagsChanged, .keyDown]) { e in
            if e.type == .flagsChanged { flagEvents += 1; Log.line("global monitor flagsChanged keyCode=\(e.keyCode) function=\(e.modifierFlags.contains(.function))") }
            else { keyEvents += 1 }
        }
        var last = ""
        let end = Date().addingTimeInterval(min(seconds, 120))
        while Date() < end {
            let now = "flagsState.fn=\(CGEventSource.flagsState(.combinedSessionState).contains(.maskSecondaryFn)) hidFlags.fn=\(CGEventSource.flagsState(.hidSystemState).contains(.maskSecondaryFn)) NSEvent.modifierFlags.fn=\(NSEvent.modifierFlags.contains(.function)) keyState(63)=\(CGEventSource.keyState(.combinedSessionState, key: 63)) ctrlOpt=\(CGEventSource.flagsState(.combinedSessionState).contains([.maskControl, .maskAlternate]))"
            if now != last { Log.line(now); last = now }
            pump(0.03)
        }
        if let m { NSEvent.removeMonitor(m) }
        HotKeys.unregisterAll()
        Log.line("observe done: flagsChanged=\(flagEvents) keyDown(count only)=\(keyEvents)")
    }

    static func probe() {
        var o = Controller.Options()
        o.freeze = !has("--no-freeze")
        o.swallowGlobe = has("--swallow-globe")
        o.postKeys = !has("--no-post")
        let c = Controller(o)
        if !has("--force-panel"), AXIsProcessTrusted() {
            c.options.useTap = c.installTap()
        }
        let hk = c.registerHotKeys()
        Log.line("mode=\(c.options.useTap ? "tap: hold Fn/Globe (or ⌃⌥Space)" : "panel: hold ⌃⌥Space") hotkeys activation=\(hk.activation) emergency=\(hk.emergency) (0 is ok)")
        if HotKeys.systemShortcutEnabled(keyCode: kVK_Space, modifiers: controlKey | optionKey) == true {
            Log.line("WARNING: ⌃⌥Space is an enabled system shortcut (input source switching)")
        }
        if hk.emergency != noErr { Log.line("refusing to run without the emergency hot key"); exit(1) }

        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.button?.title = "SP probe"
        let menu = NSMenu()
        final class Target: NSObject {
            var stop: () -> Void = {}
            @objc func emergency() { stop() }
        }
        let target = Target(); target.stop = { c.emergencyDisable() }
        let stop = NSMenuItem(title: "Emergency disable", action: #selector(Target.emergency), keyEquivalent: "")
        stop.target = target
        menu.addItem(stop)
        menu.addItem(NSMenuItem(title: "Quit probe", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
        item.menu = menu

        let nc = NSWorkspace.shared.notificationCenter
        nc.addObserver(forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main) { n in
            let a = n.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            Log.line("front app \(a?.bundleIdentifier ?? "?") profile=\(ProbeProfile.resolve(a?.bundleIdentifier).name)")
        }
        for name in [NSWorkspace.willSleepNotification, NSWorkspace.screensDidSleepNotification, NSWorkspace.sessionDidResignActiveNotification] {
            nc.addObserver(forName: name, object: nil, queue: .main) { _ in c.release(cancel: true, why: "sleep or session switch") }
        }
        var signals: [DispatchSourceSignal] = []
        for sig in [SIGTERM, SIGINT, SIGHUP] {
            signal(sig, SIG_IGN)
            let s = DispatchSource.makeSignalSource(signal: sig, queue: .main)
            s.setEventHandler { c.emergencyDisable(); exit(0) }
            s.resume(); signals.append(s)
        }
        NotificationCenter.default.addObserver(forName: NSApplication.willTerminateNotification, object: nil, queue: .main) { _ in
            c.emergencyDisable()
        }
        let minutes = value("--minutes").flatMap(Double.init) ?? 10
        let quit = Timer(timeInterval: minutes * 60, repeats: false) { _ in Log.line("auto quit"); c.emergencyDisable(); exit(0) }
        RunLoop.main.add(quit, forMode: .common)
        keep = [c, item, target, signals]
        app.run()
    }
}
