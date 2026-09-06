import AppKit
import Carbon.HIToolbox

/// Content view of the window. Indirect touches go to the view under the pointer and travel up
/// the responder chain, so one place handles them wherever the pointer is in the window.
final class RootView: Canvas {
    var onTouches: (([TouchSample]) -> Void)?
    private func forward(_ e: NSEvent) { onTouches?(TouchSample.from(e.touches(matching: .any, in: nil))) }
    override func touchesBegan(with e: NSEvent) { forward(e) }
    override func touchesMoved(with e: NSEvent) { forward(e) }
    override func touchesEnded(with e: NSEvent) { forward(e) }
    override func touchesCancelled(with e: NSEvent) { forward(e) }
    override func draw(_ dirtyRect: NSRect) {
        NSColor.windowBackgroundColor.setFill(); bounds.fill()
        paint?(bounds)
    }
    func acceptTouchesEverywhere(_ v: NSView? = nil) {
        let view = v ?? self
        view.allowedTouchTypes = [.indirect]
        view.wantsRestingTouches = true
        view.subviews.forEach { acceptTouchesEverywhere($0) }
    }
}

final class AppController: NSObject, NSApplicationDelegate {
    static let size = NSSize(width: 920, height: 672)

    let window = NSWindow(contentRect: NSRect(origin: .zero, size: AppController.size),
                          styleMask: [.titled, .closable, .miniaturizable], backing: .buffered, defer: false)
    let capture = Capture()
    let model = TouchModel()                 // touches in our own window
    private let volume = RightStripVolume()
    private var logger = TouchLogger("window")
    private var windowRoutes = Set<String>()

    private let root = RootView(frame: NSRect(origin: .zero, size: AppController.size))
    private let padCard = Card(), pad = PadView(), readout = Canvas()
    private let stepsCard = Card(), keysCard = Card(), overCard = Card(), whyCard = Card()
    let overSwitch = NSSwitch()
    private let pathPopup = NSPopUpButton(), activationPopup = NSPopUpButton()
    private let tryButton = NSButton(title: "Try without a key", target: nil, action: nil)
    private let askButton = NSButton(title: "Ask macOS for permission", target: nil, action: nil)

    var keys = KeyState()
    var diagnostics = Diagnostics()
    private var seen: [Activation: Int] = [:]
    private var lastKey = "No key event has reached this window yet."
    private var trusted = AXIsProcessTrusted()
    private var zonesDone = Set<Zone>()
    private var globeDone = false, hotKeyDone = false, volumeDone = false, overDone: String?
    private var lastResult = "Switch this on, click another app, then hold the key."
    private var volumeLine = volumeText()

    // activation bookkeeping
    private var heldSince: [Activation: Date] = [:]
    private var keyCountAtPress: [Activation: UInt32] = [:]
    private var latched = Set<Activation>()
    private var captureActivation: Activation?
    private var missingTicks = 0
    private var pollSawModifiers = false
    private var countdown: Int?
    private var lastHotKey = Date.distantPast
    private var chordCount: UInt32?
    private var missedHotKey = false
    private var lastOtherApp: NSRunningApplication?
    private var tick = 0
    private var awake: NSObjectProtocol?
    var demo = false

    // MARK: launch

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.applicationIconImage = appIcon()
        buildMenu()
        buildWindow()
        registerHotKeys()
        capture.onUpdate = { [weak self] in self?.captureUpdated() }
        capture.onEnd = { [weak self] in self?.captureEnded($0) }
        capture.volume.onChange = { [weak self] _ in self?.volumeDone = true }
        volume.onChange = { [weak self] _ in self?.volumeDone = true }
        capture.installTaps()
        if let f = NSWorkspace.shared.frontmostApplication, f.processIdentifier != getpid() { lastOtherApp = f }
        observe()
        NSEvent.addLocalMonitorForEvents(matching: [.flagsChanged, .keyDown, .keyUp]) { [weak self] e in
            self?.windowKey(e) ?? e
        }
        // Second route to the same touches, in case the view callbacks deliver nothing.
        NSEvent.addLocalMonitorForEvents(matching: .gesture) { [weak self] e in
            let samples = TouchSample.from(e.allTouches())
            if !samples.isEmpty { self?.windowTouches(samples, route: "local monitor") }
            return e
        }
        let t = Timer(timeInterval: 1.0 / 30, repeats: true) { [weak self] _ in self?.step() }
        RunLoop.main.add(t, forMode: .common)
        window.makeKeyAndOrderFront(nil)
        diagnostics.refresh()
        Log.line("started pid=\(getpid()) accessibility=\(trusted) appActive=\(NSApp.isActive) window=\(window.isVisible)")
        Log.line("hot key facts: \(diagnostics.summary)")
        redraw()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

    func applicationWillTerminate(_ notification: Notification) {
        capture.stop("quit")
        CGAssociateMouseAndMouseCursorPosition(1)
        HotKeys.unregisterAll()
        Log.line("quit")
    }

    private func buildMenu() {
        let main = NSMenu()
        let appItem = NSMenuItem(); main.addItem(appItem)
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: "Hide Swaypad Test", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        appMenu.addItem(withTitle: "Quit Swaypad Test", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appItem.submenu = appMenu
        let winItem = NSMenuItem(); main.addItem(winItem)
        let winMenu = NSMenu(title: "Window")
        winMenu.addItem(withTitle: "Close", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        winMenu.addItem(withTitle: "Minimise", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        winItem.submenu = winMenu
        NSApp.mainMenu = main
    }

    private func buildWindow() {
        window.title = "Swaypad Test"
        window.isReleasedWhenClosed = false
        window.contentView = root
        window.collectionBehavior = [.moveToActiveSpace]    // activation must not jump Spaces
        window.center()

        root.paint = { [weak self] _ in self?.paintHeader() }
        root.onTouches = { [weak self] in self?.windowTouches($0, route: "view") }

        func place(_ v: NSView, _ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, in parent: NSView) {
            v.frame = NSRect(x: x, y: y, width: w, height: h); parent.addSubview(v)
        }
        place(padCard, 20, 72, 560, 408, in: root)
        place(pad, 16, 16, 528, 340, in: padCard)
        place(readout, 16, 364, 528, 36, in: padCard)
        place(stepsCard, 596, 72, 304, 244, in: root)
        place(keysCard, 596, 328, 304, 152, in: root)
        place(overCard, 20, 492, 560, 160, in: root)
        place(whyCard, 596, 492, 304, 160, in: root)
        pad.model = model
        readout.paint = { [weak self] _ in self?.paintReadout() }
        stepsCard.paint = { [weak self] _ in self?.paintSteps() }
        keysCard.paint = { [weak self] _ in self?.paintKeys() }
        overCard.paint = { [weak self] _ in self?.paintOver() }
        whyCard.paint = { [weak self] _ in self?.paintWhy() }

        overSwitch.target = self; overSwitch.action = #selector(switchChanged)
        overSwitch.setAccessibilityLabel("Test over other apps")
        place(overSwitch, 14, 12, 44, 24, in: overCard)
        pathPopup.addItems(withTitles: ["May take keyboard focus", "Never take focus"])
        pathPopup.setAccessibilityLabel("How far to go to get touches")
        pathPopup.controlSize = .small; pathPopup.font = .systemFont(ofSize: 11)
        place(pathPopup, 342, 14, 204, 20, in: overCard)
        activationPopup.addItems(withTitles: ["Any of these keys"] + Activation.allCases.map(\.title))
        activationPopup.setAccessibilityLabel("Activation key")
        activationPopup.controlSize = .small; activationPopup.font = .systemFont(ofSize: 11)
        place(activationPopup, 100, 48, 220, 20, in: overCard)
        tryButton.target = self; tryButton.action = #selector(tryWithoutKey)
        tryButton.bezelStyle = .rounded
        place(tryButton, 388, 42, 164, 32, in: overCard)
        askButton.target = self; askButton.action = #selector(askPermission)
        askButton.bezelStyle = .rounded
        place(askButton, 356, 76, 196, 32, in: overCard)
        root.acceptTouchesEverywhere()
    }

    private func observe() {
        let nc = NSWorkspace.shared.notificationCenter
        nc.addObserver(forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main) { [weak self] n in
            guard let a = n.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
                  a.processIdentifier != getpid() else { return }
            self?.lastOtherApp = a
        }
        for name in [NSWorkspace.willSleepNotification, NSWorkspace.screensDidSleepNotification,
                     NSWorkspace.sessionDidResignActiveNotification, NSWorkspace.activeSpaceDidChangeNotification] {
            nc.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                self?.capture.stop("sleep, session or Space change")
            }
        }
        NotificationCenter.default.addObserver(forName: NSWindow.didResignKeyNotification, object: window, queue: .main) { [weak self] _ in
            guard let self else { return }
            // Release events go elsewhere once the window loses focus.
            self.model.reset()
            self.keys.globeWindow = false; self.keys.controlOptionWindow = false; self.keys.rightOptionWindow = false
            self.redraw()
        }
    }

    func registerHotKeys() {
        let combo = controlKey | optionKey
        diagnostics.heldElsewhere = HotKeys.heldElsewhere(keyCode: kVK_Space, modifiers: combo)
        diagnostics.hotKeyStatus = HotKeys.register(HotKeys.activationID, keyCode: kVK_Space, modifiers: combo) { [weak self] down in
            self?.hotKey(down)
        }
        let st = HotKeys.register(HotKeys.emergencyID, keyCode: kVK_Escape, modifiers: combo | cmdKey) { [weak self] down in
            if down { self?.emergencyStop() }
        }
        Log.line("hot keys registered activation=\(diagnostics.hotKeyStatus) emergency=\(st) (0 is ok)")
    }

    // MARK: touches in our window

    func windowTouches(_ samples: [TouchSample], route: String) {
        guard !capture.running else { return }
        if let first = samples.first, windowRoutes.insert(route).inserted {
            Log.line("path window (\(route)) DELIVERED x=\(String(format: "%.3f", first.pos.x)) y=\(String(format: "%.3f", first.pos.y)) deviceSize=\(Int(first.device.width))x\(Int(first.device.height))")
        }
        let change = model.apply(samples)
        logger.log(model, change)
        volume.feed(model, change)
        for f in model.active where !f.resting && hypot(f.pos.x - f.start.x, f.pos.y - f.start.y) > 0.04 {
            if zonesDone.insert(f.zone).inserted {
                Log.line("step 1: slid in \(f.zone.rawValue) (\(zonesDone.count) of 5)")
            }
        }
        volumeLine = volumeText()
        redraw()
    }

    // MARK: keys

    private func windowKey(_ e: NSEvent) -> NSEvent? {
        let mods = KeyState.symbols(e.modifierFlags.intersection([.function, .control, .option, .shift, .command]).union(
            NSEvent.ModifierFlags(rawValue: e.modifierFlags.rawValue & 0x40)))
        let kind = e.type == .flagsChanged ? "modifier change" : (e.type == .keyDown ? "key down" : "key up")
        lastKey = "\(kind), key code \(e.keyCode), \(mods)"
        if e.type == .flagsChanged {
            keys.flagsChanged(e)
            Log.line("window event: flagsChanged keyCode=\(e.keyCode) mods=\(mods)")
        } else if e.type == .keyDown {
            // Codes of ordinary typing are never written to disk.
            let chord = !e.modifierFlags.intersection([.control, .option, .command, .function]).isEmpty
            Log.line(chord || e.keyCode == 49 || e.keyCode == 53 ? "window event: keyDown keyCode=\(e.keyCode) mods=\(mods)"
                                                               : "window event: keyDown (ordinary key, not recorded)")
        }
        step()
        redraw()
        if e.type != .keyDown || e.modifierFlags.contains(.command) { return e }
        if [48, 49, 36].contains(e.keyCode), window.firstResponder is NSControl { return e }   // keyboard use of controls
        return nil                                                                            // no alert beep
    }

    private var chosen: [Activation] {
        let i = activationPopup.indexOfSelectedItem
        return i <= 0 ? Activation.allCases : [Activation.allCases[i - 1]]
    }

    private var frontIsOther: NSRunningApplication? {
        guard let f = NSWorkspace.shared.frontmostApplication, f.processIdentifier != getpid() else { return nil }
        return f
    }

    private func note(_ a: Activation) {
        seen[a, default: 0] += 1
        let via: String
        switch a {
        case .hotKey: via = "Carbon hot key"
        case .globe: via = [keys.globeWindow ? "window event" : nil, keys.globePoll ? "flagsState poll" : nil].compactMap { $0 }.joined(separator: " + ")
        case .controlOption: via = [keys.controlOptionWindow ? "window event" : nil, keys.controlOptionPoll ? "flagsState poll" : nil].compactMap { $0 }.joined(separator: " + ")
        case .rightOption: via = [keys.rightOptionWindow ? "window event" : nil, keys.rightOptionPoll ? "system poll" : nil].compactMap { $0 }.joined(separator: " + ")
        }
        Log.line("key held: \(a.rawValue) via \(via) front=\(NSWorkspace.shared.frontmostApplication?.bundleIdentifier ?? "none") switch=\(overSwitch.state == .on ? "on" : "off")")
        if a == .globe { globeDone = true }
        if a == .hotKey { hotKeyDone = true }
        if overSwitch.state == .on, !capture.running, countdown == nil, frontIsOther == nil {
            lastResult = "Key seen. For this test, click another app first, then hold the key."
        }
    }

    func hotKey(_ down: Bool) {
        keys.hotKey = down
        Log.line("hot key Control+Option+Space \(down ? "PRESSED" : "RELEASED")")
        if down {
            lastHotKey = Date(); missedHotKey = false
            note(.hotKey)
            if capture.running { if captureActivation != nil { captureActivation = .hotKey } }
            else if overSwitch.state == .on, countdown == nil, chosen.contains(.hotKey), let front = frontIsOther {
                startCapture(.hotKey, front: front)
            }
        } else if capture.running, captureActivation == .hotKey {
            capture.stop("hot key up")
        }
        redraw()
    }

    private func startCapture(_ a: Activation?, front: NSRunningApplication) {
        captureActivation = a
        missingTicks = 0
        pollSawModifiers = keys.controlOptionPoll
        model.reset()
        capture.start(activation: a?.rawValue ?? "button, no key", front: front,
                      mayTakeFocus: pathPopup.indexOfSelectedItem == 0)
    }

    /// 30 times a second: poll the keys and run the hold logic.
    func step() {
        if demo { return }
        tick += 1
        let before = keys
        keys.poll()
        let count = KeyState.keyDownCount()
        for a in Activation.allCases {
            guard a != .hotKey else { continue }
            if !keys.held(a) { heldSince[a] = nil; latched.remove(a) }
            else if heldSince[a] == nil { heldSince[a] = Date(); keyCountAtPress[a] = count; note(a) }
        }
        detectMissedHotKey(count)

        if capture.running {
            if let a = captureActivation {
                if a == .hotKey {
                    if pollSawModifiers {
                        missingTicks = keys.controlOptionPoll ? 0 : missingTicks + 1
                        if missingTicks >= 4 { capture.stop("modifiers are up") }
                    }
                } else {
                    missingTicks = keys.held(a) ? 0 : missingTicks + 1
                    if count != keyCountAtPress[a] { latched.insert(a); capture.stop("another key was pressed") }
                    else if missingTicks >= 3 { capture.stop("key up") }
                }
            }
        } else if overSwitch.state == .on, countdown == nil, let front = frontIsOther {
            // A modifier alone must be held a moment with no other key, so typing chords do not trigger.
            for a in chosen where a != .hotKey {
                guard let since = heldSince[a], !latched.contains(a), Date().timeIntervalSince(since) > 0.4,
                      count == keyCountAtPress[a] else { continue }
                latched.insert(a)
                startCapture(a, front: front)
                break
            }
        }

        if tick % 30 == 0 { everySecond() }
        if tick % 15 == 0 || before.controlOption != keys.controlOption || before.globe != keys.globe
            || before.rightOption != keys.rightOption { redraw() }
    }

    /// A key went down while Control+Option were held and the hot key did not fire.
    private func detectMissedHotKey(_ count: UInt32) {
        if !keys.controlOptionPoll { chordCount = nil; return }
        guard let before = chordCount else { chordCount = count; return }
        guard count != before else { return }
        chordCount = count
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
            guard let self, Date().timeIntervalSince(self.lastHotKey) > 1 else { return }
            self.missedHotKey = true
            Log.line("WARNING: a key went down while control+option were held but the hot key did not fire (spaceKeyState=\(CGEventSource.keyState(.combinedSessionState, key: 49)) front=\(NSWorkspace.shared.frontmostApplication?.bundleIdentifier ?? "none"))")
            self.redraw()
        }
    }

    private func everySecond() {
        let now = AXIsProcessTrusted()
        if now != trusted {
            trusted = now
            Log.line("accessibility is now \(now ? "GRANTED" : "removed")")
            if now { capture.installTaps(); Log.line("gesture taps: \(capture.tapState)") }
        }
        if tick % 150 == 0 { diagnostics.refresh() }
        volumeLine = volumeText()
    }

    // MARK: capture

    private func captureUpdated() {
        for p in capture.panels { p.contentView?.subviews.compactMap { $0 as? HUDView }.forEach { $0.refresh() } }
    }

    private func captureEnded(_ r: Capture.Result) {
        captureActivation = nil
        if r.overOtherApp, let best = r.delivered.first {
            overDone = best.code
            lastResult = "Worked over \(r.front). Touches arrived by " + r.delivered.map { "\($0.code) (\($0.title))" }.joined(separator: ", ") + "."
        } else {
            let tried = r.tried.map(\.code).joined(separator: ", ")
            lastResult = "Over \(r.front): no finger positions arrived (tried \(tried)\(trusted ? ", d, e" : ", e; d needs Accessibility")). Hold longer and lift and slide a few times."
        }
        volumeLine = volumeText()
        redraw()
    }

    func emergencyStop() {
        Log.line("EMERGENCY STOP")
        countdown = nil
        overSwitch.state = .off
        stayAwake()
        capture.stop("emergency stop")
        CGAssociateMouseAndMouseCursorPosition(1)
        latched = Set(Activation.allCases)
        lastResult = "Emergency stop: capture is off and the pointer is free."
        redraw()
    }

    @objc private func switchChanged() {
        Log.line("switch 'Test over other apps' \(overSwitch.state == .on ? "on" : "off") path=\(pathPopup.titleOfSelectedItem ?? "") activation=\(activationPopup.titleOfSelectedItem ?? "")")
        if overSwitch.state == .off { capture.stop("switched off"); lastResult = "Switched off." }
        else { lastResult = "Now click another app, then hold the key and slide a finger." }
        stayAwake()
        redraw()
    }

    /// App Nap would slow the key polling of a background app.
    private func stayAwake() {
        if overSwitch.state == .on, awake == nil {
            awake = ProcessInfo.processInfo.beginActivity(options: .userInitiatedAllowingIdleSystemSleep, reason: "watching for the test key")
        } else if overSwitch.state == .off, let a = awake {
            ProcessInfo.processInfo.endActivity(a); awake = nil
        }
    }

    @objc func tryWithoutKey() {
        guard countdown == nil, !capture.running else { return }
        overSwitch.state = .on
        stayAwake()
        countdown = 3
        Log.line("try without a key: countdown started")
        count()
    }

    private func count() {
        guard let n = countdown else { return }
        if n > 0 {
            lastResult = "Starting in \(n)… the screen dims for 12 seconds. Slide, lift and slide again."
            redraw()
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in
                guard let self, self.countdown != nil else { return }
                self.countdown = n - 1; self.count()
            }
            return
        }
        // Make sure another app is in front, so this really tests the background case.
        if frontIsOther == nil {
            let other = lastOtherApp ?? NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.finder").first
            if let other { NSApp.yieldActivation(to: other); other.activate() }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self] in
            guard let self, self.countdown != nil else { return }
            self.countdown = nil
            guard let front = self.frontIsOther else {
                self.lastResult = "Could not put another app in front. Click one yourself, then use the key."
                self.redraw(); return
            }
            self.startCapture(nil, front: front)
            DispatchQueue.main.asyncAfter(deadline: .now() + 12) { [weak self] in
                if self?.captureActivation == nil { self?.capture.stop("12 seconds are up") }
            }
        }
    }

    @objc private func askPermission() {
        Log.line("user clicked: ask macOS for Accessibility permission")
        _ = AXIsProcessTrustedWithOptions([kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary)
    }

    // MARK: drawing

    func redraw() {
        let pointerInside = window.frame.contains(NSEvent.mouseLocation)
        if demo { pad.message = "Slide a finger on your trackpad" }
        else if capture.running { pad.message = "Capturing over another app" }
        else if !window.isKeyWindow { pad.message = "Click this window so it can read the trackpad" }
        else if !pointerInside { pad.message = "Move the pointer over this window" }
        else { pad.message = "Slide a finger on your trackpad" }
        askButton.isHidden = trusted
        tryButton.isEnabled = countdown == nil && !capture.running
        [root, pad, readout, stepsCard, keysCard, overCard, whyCard].forEach { $0.needsDisplay = true }
    }

    private func paintHeader() {
        Style.text("Swaypad Test", in: NSRect(x: 20, y: 16, width: 400, height: 26), size: 20, weight: .semibold)
        Style.text("Finger positions and modifier keys only. Nothing you type is saved. Stop everything: Control + Option + Command + Esc.",
                   in: NSRect(x: 20, y: 46, width: 700, height: 16), size: 11, color: .secondaryLabelColor)
        let live = window.isKeyWindow || demo
        Style.text(live ? "Window active: touches are live" : "Window not active: click it",
                   in: NSRect(x: 560, y: 22, width: 322, height: 18), color: .secondaryLabelColor, align: .right)
        Style.dot(NSPoint(x: 895, y: 30), radius: 5, on: live)
    }

    private func paintReadout() {
        if let f = model.primary {
            Style.text("\(f.zone.title) · \(f.zone.value(f.pos))", in: NSRect(x: 0, y: 4, width: 330, height: 22), size: 17, weight: .semibold)
            Style.text("\(model.fingers.count) finger\(model.fingers.count == 1 ? "" : "s")",
                       in: NSRect(x: 0, y: 26, width: 330, height: 14), size: 11, color: .secondaryLabelColor)
        } else {
            Style.text("No finger down", in: NSRect(x: 0, y: 4, width: 330, height: 22), size: 17, color: .secondaryLabelColor)
        }
        Style.text(volumeLine, in: NSRect(x: 298, y: 6, width: 230, height: 18), weight: .medium, align: .right)
        let bar = NSRect(x: 368, y: 28, width: 160, height: 6)
        NSColor.labelColor.withAlphaComponent(0.1).setFill()
        NSBezierPath(roundedRect: bar, xRadius: 3, yRadius: 3).fill()
        if let v = Volume.get() {
            (Volume.muted() == true ? NSColor.tertiaryLabelColor : NSColor.controlAccentColor).setFill()
            NSBezierPath(roundedRect: NSRect(x: bar.minX, y: bar.minY, width: max(6, bar.width * CGFloat(v)), height: 6), xRadius: 3, yRadius: 3).fill()
        }
    }

    private func paintSteps() {
        let done = Zone.allCases.filter { zonesDone.contains($0) }
        let steps: [(Bool, String, String)] = [
            (zonesDone.count == 5, "Slide a finger in all five areas",
             done.isEmpty ? "Keep the pointer over this window." : "\(done.count) of 5: \(done.map(\.title).joined(separator: ", "))"),
            (globeDone, "Hold the Globe (fn) key",
             diagnostics.willowRunning ? "Willow Voice may start listening too." : "Bottom left of the keyboard."),
            (hotKeyDone, "Hold Control + Option + Space", "Then let go."),
            (volumeDone, "Change the volume", "Slide up or down on the right strip."),
            (overDone != nil, "Use it over another app",
             overDone.map { "Worked, path \($0)." } ?? "Switch on below, click another app, hold."),
        ]
        for (i, s) in steps.enumerated() {
            let y = 14 + CGFloat(i) * 45
            let c = NSPoint(x: 26, y: y + 15)
            let circle = NSBezierPath(ovalIn: NSRect(x: c.x - 11, y: c.y - 11, width: 22, height: 22))
            if s.0 {
                NSColor.systemGreen.setFill(); circle.fill()
                let tick = NSBezierPath()
                tick.move(to: NSPoint(x: c.x - 5, y: c.y)); tick.line(to: NSPoint(x: c.x - 1.5, y: c.y + 4)); tick.line(to: NSPoint(x: c.x + 5.5, y: c.y - 4))
                tick.lineWidth = 2.2; tick.lineCapStyle = .round; tick.lineJoinStyle = .round
                NSColor.white.setStroke(); tick.stroke()
            } else {
                NSColor.tertiaryLabelColor.setStroke(); circle.lineWidth = 1.5; circle.stroke()
                Style.text("\(i + 1)", in: NSRect(x: c.x - 11, y: c.y - 8, width: 22, height: 16), size: 11, weight: .semibold,
                           color: .secondaryLabelColor, align: .center)
            }
            Style.text(s.1, in: NSRect(x: 48, y: y, width: 244, height: 17), weight: .medium)
            Style.text(s.2, in: NSRect(x: 48, y: y + 18, width: 244, height: 15), size: 11, color: .secondaryLabelColor)
        }
    }

    private func paintKeys() {
        Style.text("Keys", in: NSRect(x: 16, y: 10, width: 100, height: 17), weight: .semibold)
        for (x, title) in [(CGFloat(188), "window"), (236, "system"), (276, "seen")] {
            Style.text(title, in: NSRect(x: x - 24, y: 12, width: 48, height: 14), size: 11, color: .secondaryLabelColor, align: .center)
        }
        let rows: [(Activation, String, Bool?, Bool)] = [
            (.globe, "Globe (fn)", keys.globeWindow, keys.globePoll),
            (.hotKey, "Ctrl + Option + Space", nil, keys.hotKey),
            (.controlOption, "Ctrl + Option", keys.controlOptionWindow, keys.controlOptionPoll),
            (.rightOption, "Right Option", keys.rightOptionWindow, keys.rightOptionPoll),
        ]
        for (i, row) in rows.enumerated() {
            let y = 32 + CGFloat(i) * 19
            let lit = keys.held(row.0)
            if lit {
                NSColor.systemGreen.withAlphaComponent(0.18).setFill()
                NSBezierPath(roundedRect: NSRect(x: 8, y: y - 1, width: 288, height: 19), xRadius: 6, yRadius: 6).fill()
            }
            Style.text(row.1, in: NSRect(x: 16, y: y + 1, width: 150, height: 16), size: 11, weight: lit ? .semibold : .regular)
            if let w = row.2 { Style.dot(NSPoint(x: 188, y: y + 9), radius: 5, on: w) }
            Style.dot(NSPoint(x: 236, y: y + 9), radius: 5, on: row.3)
            Style.text("\(seen[row.0] ?? 0)×", in: NSRect(x: 254, y: y + 1, width: 44, height: 16), size: 11,
                       color: .secondaryLabelColor, align: .center)
        }
        Style.text("Last: \(lastKey)", in: NSRect(x: 16, y: 113, width: 276, height: 30), size: 11, color: .secondaryLabelColor)
    }

    private func paintOver() {
        Style.text("Test over other apps", in: NSRect(x: 66, y: 16, width: 240, height: 17), weight: .semibold)
        Style.text("Activate with", in: NSRect(x: 16, y: 51, width: 84, height: 15), size: 11, color: .secondaryLabelColor)
        Style.text("or", in: NSRect(x: 340, y: 51, width: 32, height: 15), size: 11, color: .secondaryLabelColor, align: .center)
        Style.dot(NSPoint(x: 22, y: 92), radius: 5, on: trusted)
        let ax = trusted ? "Accessibility: granted. Event tap: \(capture.tapState)."
                         : "Accessibility: off. Optional, one more way to read fingers."
        Style.text(ax, in: NSRect(x: 34, y: 85, width: 320, height: 15), size: 11)
        NSColor.separatorColor.setFill()
        NSRect(x: 16, y: 112, width: 528, height: 1).fill()
        Style.text(lastResult, in: NSRect(x: 16, y: 119, width: 528, height: 32), size: 11)
    }

    private func paintWhy() {
        let d = diagnostics
        Style.text("If a key does nothing", in: NSRect(x: 16, y: 10, width: 272, height: 17), weight: .semibold)
        var lines: [(String, Bool)] = []
        if d.hotKeyStatus != noErr { lines.append(("macOS refused Ctrl + Option + Space (\(d.hotKeyStatus)).", true)) }
        else if d.heldElsewhere { lines.append(("Another app has claimed Ctrl + Option + Space.", true)) }
        if d.inputSourceShortcutOn { lines.append(("macOS uses Ctrl + Option + Space to switch input source.", true)) }
        if missedHotKey { lines.append(("A key went down with Ctrl + Option held, but the hot key did not fire.", true)) }
        if d.secureInput { lines.append(("Secure input is on (a password field).", true)) }
        if lines.isEmpty { lines.append(("No conflict found for Ctrl + Option + Space.", false)) }
        if !d.keyTapOwners.isEmpty { lines.append(("\(d.keyTapOwners.joined(separator: ", ")) can intercept keys.", false)) }
        if d.willowRunning { lines.append(("Willow Voice also uses Globe (fn).", false)) }
        lines.append(("Other ways: hold Ctrl + Option or Right Option, or use Try without a key.", false))
        var y: CGFloat = 32
        for (text, warn) in lines {
            let h = Style.height(text, size: 11, width: 272)
            if y + h > 156 { break }
            Style.text(text, in: NSRect(x: 16, y: y, width: 272, height: h), size: 11, color: warn ? .systemOrange : .secondaryLabelColor)
            y += h + 4
        }
    }

    // MARK: screenshots

    /// Fills the window with made-up input so the drawing can be checked without a finger.
    func showDemo() {
        demo = true
        Log.line("demo: synthetic touches and ticks for a screenshot, not real input")
        let device = NSSize(width: 368, height: 234)
        func s(_ id: Int, _ x: CGFloat, _ y: CGFloat) -> TouchSample {
            TouchSample(id: id, pos: CGPoint(x: x, y: y), phase: .moved, resting: false, device: device)
        }
        model.apply([s(1, 0.91, 0.40)])
        model.apply([s(1, 0.92, 0.66), s(2, 0.45, 0.50)])
        zonesDone = [.left, .right, .centre]
        globeDone = true; hotKeyDone = true
        keys.globeWindow = true; keys.globePoll = true
        seen = [.globe: 2, .hotKey: 1]
        lastKey = "modifier change, key code 63, fn"
        redraw()
    }

    func demoHUD() -> HUDView {
        let m = TouchModel()
        let device = NSSize(width: 368, height: 234)
        m.apply([TouchSample(id: 1, pos: CGPoint(x: 0.07, y: 0.3), phase: .began, resting: false, device: device)])
        m.apply([TouchSample(id: 1, pos: CGPoint(x: 0.08, y: 0.71), phase: .moved, resting: false, device: device)])
        return HUDView { HUDState(model: m, path: .panel, stage: .panel, pointer: .frozen, volume: volumeText()) }
    }
}

/// Renders a view to PNG with cacheDisplay; no screen recording permission involved.
func writePNG(_ view: NSView, _ path: String) {
    view.layoutSubtreeIfNeeded()
    guard let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return }
    view.cacheDisplay(in: view.bounds, to: rep)
    try? FileManager.default.createDirectory(atPath: (path as NSString).deletingLastPathComponent, withIntermediateDirectories: true)
    try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path))
}
