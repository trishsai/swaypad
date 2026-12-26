import AppKit
import Carbon.HIToolbox
import CoreAudio

/// Everything that needs no permission and no human. Exit code 1 on any FAIL.
final class SelfTest {
    var failures = 0, passes = 0
    let switchApps: Bool
    init(switchApps: Bool) { self.switchApps = switchApps }

    func check(_ ok: Bool, _ what: String) {
        if ok { passes += 1 } else { failures += 1 }
        Log.line("\(ok ? "PASS" : "FAIL") \(what)")
    }
    func info(_ s: String) { Log.line("INFO \(s)") }
    func section(_ s: String) { Log.line("---- \(s)") }

    func run() -> Int32 {
        Log.line("Swaypad probe self test, macOS \(ProcessInfo.processInfo.operatingSystemVersionString)")
        Log.line(permissionLine())
        // Whatever happens, leave the sound as it was.
        let dev = Volume.defaultDevice()
        let original = (volume: dev.flatMap(Volume.get), muted: dev.flatMap(Volume.muted))
        func restoreSound() {
            guard let d = dev else { return }
            if let v = original.volume { Volume.set(d, v) }
            if let m = original.muted { Volume.setMuted(d, m) }
        }
        var signals: [DispatchSourceSignal] = []
        for sig in [SIGTERM, SIGINT, SIGHUP] {
            signal(sig, SIG_IGN)
            let s = DispatchSource.makeSignalSource(signal: sig, queue: .global())
            s.setEventHandler { restoreSound(); CGAssociateMouseAndMouseCursorPosition(1); _exit(130) }
            s.resume(); signals.append(s)
        }
        defer { restoreSound() }

        pureLogic()
        syntheticEvents()
        keyboardState()
        hotKeys()
        panel()
        volume(dev)
        endToEnd(dev)
        processSafety()
        if switchApps { frontApp() } else { info("front app switching skipped (--no-switch)") }

        restoreSound()
        if let d = dev {
            check(Volume.get(d) == original.volume && Volume.muted(d) == original.muted,
                  "sound restored: volume=\(Volume.get(d).map { String($0) } ?? "n/a") muted=\(Volume.muted(d).map(String.init) ?? "n/a")")
        }
        CGAssociateMouseAndMouseCursorPosition(1)
        notVerified()
        Log.line("RESULT \(passes) passed, \(failures) failed")
        return failures == 0 ? 0 : 1
    }

    func pureLogic() {
        section("pure logic")
        check(Controller.fnTransition(type: .flagsChanged, keyCode: 63, flags: .maskSecondaryFn) == true, "Fn down: flagsChanged, key 63, flag set")
        check(Controller.fnTransition(type: .flagsChanged, keyCode: 63, flags: []) == false, "Fn up: flagsChanged, key 63, flag clear")
        check(Controller.fnTransition(type: .keyDown, keyCode: 123, flags: .maskSecondaryFn) == nil, "left arrow carrying the fn flag is ignored")
        check(Controller.fnTransition(type: .flagsChanged, keyCode: 56, flags: .maskSecondaryFn) == nil, "Shift change while fn flag is set is ignored")
        for (inv, sy, label) in [(true, -10.0, "natural"), (false, 10.0, "traditional")] {
            check(Motion.fingerDelta(scrollX: 0, scrollY: sy, inverted: inv).y == 10, "\(label) scrolling: finger up is positive")
        }
        check(Motion.fingerDelta(scrollX: 10, scrollY: 0, inverted: true).x == 10 &&
              Motion.fingerDelta(scrollX: -10, scrollY: 0, inverted: false).x == 10, "finger right is positive in both settings")
        var m = Motion()
        _ = m.move(dx: 1, dy: -20)
        check(m.lockedVertical == true && m.y == 20 && m.source == .oneFinger, "mouse dy<0 is finger up; axis locks vertical")
        check(ProbeProfile.resolve("com.apple.calculator").name == "Calculator" && ProbeProfile.resolve("x.y").name == "System", "profile lookup by bundle id")
        let s = Shortcut(label: "t", char: "t", keyCode: 17, flags: [.maskCommand, .maskShift])
        check(MenuCheck.matches(cmdChar: "T", virtualKey: nil, modifiers: 1, s), "AX modifiers 1 = shift+command")
        check(!MenuCheck.matches(cmdChar: "T", virtualKey: nil, modifiers: 0, s), "AX modifiers 0 = command only")
        check(MenuCheck.flags(fromAX: 8 | 4) == .maskControl, "AX modifiers 8|4 = control without command")
    }

    func syntheticEvents() {
        section("synthetic in-process events (tests our handlers, NOT the window server or a finger)")
        let view = CaptureView(frame: NSRect(x: 0, y: 0, width: 10, height: 10))
        var motion = Motion()
        var got: NSEvent?
        view.onScroll = { got = $0; _ = motion.scroll($0) }
        func scroll(_ dy: Int32, phase: Int64, momentum: Int64) -> NSEvent? {
            guard let c = CGEvent(scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 2, wheel1: dy, wheel2: 0, wheel3: 0) else { return nil }
            c.setIntegerValueField(.scrollWheelEventIsContinuous, value: 1)
            c.setIntegerValueField(.scrollWheelEventScrollPhase, value: phase)
            c.setIntegerValueField(.scrollWheelEventMomentumPhase, value: momentum)
            return NSEvent(cgEvent: c)
        }
        if let began = scroll(20, phase: 1, momentum: 0), let ended = scroll(0, phase: 4, momentum: 0),
           let mom = scroll(30, phase: 0, momentum: 2), let momEnd = scroll(0, phase: 0, momentum: 3) {
            view.scrollWheel(with: began)
            info("synthetic scroll: precise=\(got!.hasPreciseScrollingDeltas) scrollingDeltaY=\(got!.scrollingDeltaY) inverted=\(got!.isDirectionInvertedFromDevice)")
            check(began.phase == .began && ended.phase == .ended, "scroll phase survives CGEvent to NSEvent (began, ended)")
            check(mom.momentumPhase == .changed && momEnd.momentumPhase == .ended, "momentum phase maps to changed and ended")
            let before = motion.y
            view.scrollWheel(with: mom)
            check(before != 0 && motion.y == before, "momentum events move nothing")
        } else { check(false, "could not build synthetic scroll events") }
        if let c = CGEvent(mouseEventSource: nil, mouseType: .mouseMoved, mouseCursorPosition: .zero, mouseButton: .left) {
            c.setIntegerValueField(.mouseEventDeltaX, value: 3); c.setIntegerValueField(.mouseEventDeltaY, value: -7)
            let e = NSEvent(cgEvent: c)
            check(e?.deltaX == 3 && e?.deltaY == -7, "mouse deltas survive CGEvent to NSEvent")
        }
        let keys = Keys.events(Shortcut(label: "x", char: "1", keyCode: 18, flags: .maskCommand))
        check(keys.count == 2 && keys[0].flags.contains(.maskCommand), "keystroke events can be built (not posted)")
        check(Keys.auxKey(2, down: true)?.cgEvent != nil && Keys.auxKey(16, down: true)?.data1 == (16 << 16) | (0xA << 8),
              "brightness and play/pause aux key events can be built (not posted)")
        for (code, want) in [(CGKeyCode(18), "1"), (19, "2"), (33, "["), (30, "]")] {
            let c = Keys.layoutCharacter(code)
            info("current layout: key code \(code) types \(c ?? "nil"), ANSI expects \(want)")
        }
    }

    func keyboardState() {
        section("keyboard and pointer state without permission")
        info("flagsState raw=\(CGEventSource.flagsState(.combinedSessionState).rawValue) NSEvent.modifierFlags raw=\(NSEvent.modifierFlags.rawValue) keyState(63)=\(CGEventSource.keyState(.combinedSessionState, key: 63))")
        let kinds: [(String, NSEvent.EventTypeMask, CGEventType)] = [("mouseMoved", .mouseMoved, .mouseMoved), ("scrollWheel", .scrollWheel, .scrollWheel),
                                                                      ("flagsChanged", .flagsChanged, .flagsChanged), ("keyDown", .keyDown, .keyDown)]
        var seen = [Int](repeating: 0, count: kinds.count)
        let monitors = kinds.enumerated().map { i, k in NSEvent.addGlobalMonitorForEvents(matching: k.1) { _ in seen[i] += 1 } }
        check(monitors.allSatisfy { $0 != nil }, "global monitors install without permission (installing proves nothing about delivery)")
        let before = kinds.map { CGEventSource.counterForEventType(.combinedSessionState, eventType: $0.2) }
        pump(5)
        for (i, k) in kinds.enumerated() {
            let happened = CGEventSource.counterForEventType(.combinedSessionState, eventType: k.2) &- before[i]
            info("opportunistic 5 s window, \(k.0): system counted \(happened), our global monitor received \(seen[i]) (counts only)")
        }
        monitors.forEach { if let m = $0 { NSEvent.removeMonitor(m) } }
    }

    func hotKeys() {
        section("Carbon hot keys (no permission)")
        let c = Controller(Controller.Options(freeze: false))
        let r = c.registerHotKeys()
        check(r.activation == noErr, "RegisterEventHotKey ⌃⌥Space status \(r.activation)")
        check(r.emergency == noErr, "RegisterEventHotKey ⌃⌥⌘Esc status \(r.emergency)")
        for (name, code, mods) in [("⌃⌥Space", kVK_Space, controlKey | optionKey), ("⌃⌥⌘Esc", kVK_Escape, controlKey | optionKey | cmdKey)] {
            info("\(name) is an enabled macOS system shortcut: \(HotKeys.systemShortcutEnabled(keyCode: code, modifiers: mods).map(String.init) ?? "unknown")")
        }
        HotKeys.unregisterAll()
        var events: [Bool] = []
        _ = HotKeys.register(9, keyCode: kVK_F19, modifiers: controlKey | optionKey) { events.append($0) }
        let a = HotKeys.sendSynthetic(9, pressed: true), b = HotKeys.sendSynthetic(9, pressed: false)
        check(a == noErr && b == noErr && events == [true, false], "synthetic Carbon press and release reach our handler")
        HotKeys.unregisterAll()
    }

    private func points(_ s: NSScreen) -> [NSPoint] {
        let f = s.frame.insetBy(dx: 3, dy: 3)
        return [NSPoint(x: f.midX, y: f.midY), NSPoint(x: f.midX, y: f.maxY), NSPoint(x: f.midX, y: f.minY),
                NSPoint(x: f.minX, y: f.minY), NSPoint(x: f.maxX, y: f.minY), NSPoint(x: f.minX, y: f.maxY), NSPoint(x: f.maxX, y: f.maxY)]
    }
    private func hits(_ ours: Set<Int>) -> (Int, Int) {
        let pts = NSScreen.screens.flatMap(points)
        return (pts.filter { ours.contains(NSWindow.windowNumber(at: $0, belowWindowWithWindowNumber: 0)) }.count, pts.count)
    }

    func panel() {
        section("non-activating panel (window server hit testing, real windows)")
        let frontBefore = NSWorkspace.shared.frontmostApplication?.processIdentifier
        let panels = CapturePanels()
        info("screens: \(NSScreen.screens.count)")
        for (label, flag) in [("ignoresMouseEvents never set", Bool?.none), ("ignoresMouseEvents = false", true), ("ignoresMouseEvents = true", false)] {
            panels.show(explicitlyHitTestable: flag, onScroll: { _ in }, onMove: { _ in }, onClick: {})
            pump(0.25)
            let h = hits(Set(panels.panels.map(\.windowNumber)))
            let text = "clear panel, \(label): hit at \(h.0)/\(h.1) sample points"
            if flag == true { check(h.0 == h.1, text) } else if flag == false { check(h.0 == 0, text) } else { info(text) }
            if flag == true {
                check(NSWorkspace.shared.frontmostApplication?.processIdentifier == frontBefore && !app.isActive && !panels.panels.contains { $0.isKeyWindow },
                      "front app keeps focus while the panel is up (our app not active, panel not key)")
            }
            panels.hide()
        }
        pump(0.1)
    }

    func volume(_ dev: AudioDeviceID?) {
        section("CoreAudio volume")
        for d in Volume.allDevices() where Volume.hasOutput(d) {
            let ch = (1...2).map { Volume.settable(d, Volume.address(kAudioDevicePropertyVolumeScalar, kAudioDevicePropertyScopeOutput, UInt32($0))) }
            info("output device transport=\(Volume.transport(d)) default=\(d == dev) virtualMainSettable=\(Volume.canSetVolume(d)) channelSettable=\(ch) hasMute=\(Volume.muted(d) != nil)")
        }
        guard let d = dev, let v0 = Volume.get(d), Volume.canSetVolume(d) else {
            info("default device has no software volume: sweep NOT VERIFIED on this run"); return
        }
        let m0 = Volume.muted(d)
        if let was = m0 {   // toggle mute for real, at volume 0 so that unmuting stays silent
            Volume.set(d, 0)
            let flipped = Volume.setMuted(d, !was) && Volume.muted(d) == !was
            let back = Volume.setMuted(d, was) && Volume.muted(d) == was
            Volume.set(d, v0)
            check(flipped && back, "mute toggles \(was) -> \(!was) -> \(was) and reads back (volume held at 0 meanwhile)")
        }
        // Sweep the whole range while muted so nothing gets loud. Without mute, only go down.
        let canMute = m0 != nil && Volume.setMuted(d, true)
        let top: Float = canMute ? 1 : v0
        info("original volume=\(v0) muted=\(m0.map(String.init) ?? "n/a"); sweeping 0...\(top) \(canMute ? "while muted" : "downwards only")")
        var rows = ["written,read,write_us,read_us"], writeUs: [Double] = [], errors: [Float] = [], reads = Set<Float>()
        var statusBad = 0, unmuted = 0
        let up = (0...100).map { Float($0) / 100 * top }
        for v in up + up.reversed() {
            let t0 = DispatchTime.now().uptimeNanoseconds
            let st = Volume.set(d, v)
            let t1 = DispatchTime.now().uptimeNanoseconds
            let r = Volume.get(d) ?? -1
            let t2 = DispatchTime.now().uptimeNanoseconds
            if st != noErr { statusBad += 1 }
            if canMute && Volume.muted(d) != true { unmuted += 1; Volume.setMuted(d, true) }
            writeUs.append(Double(t1 - t0) / 1000); errors.append(abs(v - r)); reads.insert(r)
            rows.append("\(v),\(r),\(Double(t1 - t0) / 1000),\(Double(t2 - t1) / 1000)")
            usleep(8000)
        }
        Volume.set(d, v0)
        if let m0 { Volume.setMuted(d, m0) }
        let csv = buildDir + "/volume-sweep.csv"
        try? rows.joined(separator: "\n").write(toFile: csv, atomically: true, encoding: .utf8)
        writeUs.sort()
        let n = writeUs.count
        info(String(format: "writes=%d write latency us: median %.0f p95 %.0f max %.0f; distinct read values %d; max |written-read| %.4f; unmuted-by-write %d",
                    n, writeUs[n / 2], writeUs[n * 95 / 100], writeUs[n - 1], reads.count, errors.max() ?? 0, unmuted))
        info("per-write log: \(csv)")
        check(statusBad == 0, "every write returned noErr")
        check((errors.max() ?? 1) <= 0.02, "read back within 0.02 of what was written")
        check(Volume.get(d) == v0 && Volume.muted(d) == m0, "volume and mute restored after sweep")
    }

    func endToEnd(_ dev: AudioDeviceID?) {
        section("end to end with synthetic hot key and synthetic scroll (no finger involved)")
        guard let d = dev, let v0 = Volume.get(d), Volume.canSetVolume(d), let m0 = Volume.muted(d), Volume.setMuted(d, true) else {
            info("skipped: default device lacks software volume or mute"); return
        }
        defer { Volume.set(d, v0); Volume.setMuted(d, m0) }
        let c = Controller(Controller.Options(freeze: true, postKeys: false))
        _ = c.registerHotKeys()
        _ = HotKeys.sendSynthetic(HotKeys.activationID, pressed: true)
        check(c.capturing && !c.panels.panels.isEmpty, "synthetic hot key press starts capture and shows the panel")
        let dir: Int32 = v0 > 0.5 ? -1 : 1
        for _ in 0..<6 {
            // Synthetic events report no inversion, so positive wheel1 means finger up.
            if let e = CGEvent(scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 2, wheel1: 10 * dir, wheel2: 0, wheel3: 0) {
                e.setIntegerValueField(.scrollWheelEventIsContinuous, value: 1)
                e.setIntegerValueField(.scrollWheelEventScrollPhase, value: 2)
                if let n = NSEvent(cgEvent: e) { c.panels.views.first?.scrollWheel(with: n) }
            }
        }
        let v1 = Volume.get(d) ?? v0
        check(dir > 0 ? v1 > v0 : v1 < v0, "captured vertical travel changed volume \(v0) to \(v1)")
        _ = HotKeys.sendSynthetic(HotKeys.activationID, pressed: false)
        pump(0.6)
        check(!c.capturing && c.panels.panels.isEmpty, "release ends capture and removes the panel")
        _ = HotKeys.sendSynthetic(HotKeys.activationID, pressed: true)
        _ = HotKeys.sendSynthetic(HotKeys.emergencyID, pressed: true)
        check(c.disabled && !c.capturing && c.panels.panels.isEmpty, "emergency hot key mid-hold stops capture and removes the panel")
        _ = HotKeys.sendSynthetic(HotKeys.activationID, pressed: true)
        check(!c.capturing, "activation is ignored after emergency disable")
        HotKeys.unregisterAll()
    }

    func processSafety() {
        section("watchdog and process death (child processes)")
        let exe = Bundle.main.executableURL!
        let w = Process(); w.executableURL = exe; w.arguments = ["--watchdog-child"]
        w.standardOutput = FileHandle.nullDevice
        let start = Date()
        try? w.run(); w.waitUntilExit()
        check(w.terminationStatus == 70, String(format: "watchdog ended a child with a hung main thread: status %d after %.2f s", w.terminationStatus, Date().timeIntervalSince(start)))

        let p = Process(); p.executableURL = exe; p.arguments = ["--panel-child"]
        let pipe = Pipe(); p.standardOutput = pipe
        try? p.run()
        let text = String(data: pipe.fileHandleForReading.availableData, encoding: .utf8) ?? ""
        let ids = Set(text.trimmingCharacters(in: .whitespacesAndNewlines).split(separator: ",").compactMap { Int($0) })
        pump(0.2)
        let before = hits(ids)
        kill(p.processIdentifier, SIGKILL); p.waitUntilExit()
        pump(0.4)
        let after = hits(ids)
        check(before.0 > 0 && after.0 == 0, "SIGKILL removes a capture panel: hit points \(before.0) before, \(after.0) after")
    }

    func frontApp() {
        section("front app detection (switches focus once to TextEdit, once to Calculator, then back)")
        let ws = NSWorkspace.shared
        let original = ws.frontmostApplication
        info("front app at start: \(original?.bundleIdentifier ?? "none")")
        var seen: [(String, Date)] = []
        let token = ws.notificationCenter.addObserver(forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main) { n in
            let a = n.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            seen.append((a?.bundleIdentifier ?? "?", Date()))
        }
        defer { ws.notificationCenter.removeObserver(token) }
        var launched: [String] = []
        func activate(_ url: URL) {
            let conf = NSWorkspace.OpenConfiguration(); conf.activates = true; conf.addsToRecentItems = false
            ws.openApplication(at: url, configuration: conf)
        }
        for id in ["com.apple.TextEdit", "com.apple.calculator"] {
            guard let url = ws.urlForApplication(withBundleIdentifier: id) else { check(false, "\(id) not installed"); continue }
            if NSRunningApplication.runningApplications(withBundleIdentifier: id).isEmpty { launched.append(id) }
            let start = Date()
            activate(url)
            while Date().timeIntervalSince(start) < 6, !seen.contains(where: { $0.0 == id && $0.1 >= start }) { pump(0.05) }
            if let hit = seen.first(where: { $0.0 == id && $0.1 >= start }) {
                check(true, String(format: "didActivate %@ after %.0f ms, profile=%@, frontmost=%@", id, hit.1.timeIntervalSince(start) * 1000,
                                   ProbeProfile.resolve(id).name, ws.frontmostApplication?.bundleIdentifier ?? "none"))
            } else { check(false, "no didActivate notification for \(id) within 6 s") }
            pump(0.4)
        }
        if let url = original?.bundleURL { activate(url); pump(1.0) }
        for id in launched { NSRunningApplication.runningApplications(withBundleIdentifier: id).forEach { _ = $0.terminate() } }
        pump(1.0)
        for id in launched {
            let left = NSRunningApplication.runningApplications(withBundleIdentifier: id)
            if !left.isEmpty { left.forEach { _ = $0.forceTerminate() }; info("\(id) needed force quit"); pump(0.5) }
        }
        check(launched.allSatisfy { NSRunningApplication.runningApplications(withBundleIdentifier: $0).isEmpty }, "closed what we opened: \(launched)")
        info("front app at end: \(ws.frontmostApplication?.bundleIdentifier ?? "none")")
    }

    func notVerified() {
        section("NOT VERIFIED by this self test (needs a finger or a permission grant)")
        for s in ["Fn/Globe seen by an event tap, and by any permission-free API while physically held",
                  "what the Press Globe key to action does while we hold Fn, with and without swallowing key code 179",
                  "real Carbon hot key press and release from the keyboard, including release order of the three keys",
                  "a finger on the trackpad reaching the panel: scroll routing, mouse moved routing, one and two fingers",
                  "cursor freeze from a background app, deltas while frozen, reconnection after the process dies",
                  "whether returning nil from an active tap stops the pointer",
                  "momentum after release not reaching the app underneath; natural scrolling sign on hardware",
                  "which system gestures still fire during a hold",
                  "event tap creation, AX menu reading, keystroke, media key and brightness key posting",
                  "tapDisabledByTimeout recovery; real emergency hot key while another app has focus",
                  "secure input fields, full screen apps, external keyboards, a device without software volume"] {
            Log.line("NOT VERIFIED \(s)")
        }
    }
}
