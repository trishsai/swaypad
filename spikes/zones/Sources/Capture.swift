import AppKit

/// The routes by which finger positions could reach a background app. Every one is tried and
/// logged, so one hold answers which of them work.
enum TouchPath: Int, CaseIterable {
    case panel, panelKey, activeApp, listenTap, activeTap, monitor

    var code: String { ["a", "b", "c", "d1", "d2", "e"][rawValue] }
    var title: String {
        ["panel, not key", "panel, key, app not in front", "app brought to front",
         "listen-only event tap", "active event tap", "global event monitor"][rawValue]
    }
    var isPanel: Bool { self == .panel || self == .panelKey || self == .activeApp }
    /// Which source drives the screen when several deliver at once.
    var priority: Int { isPanel ? 3 : (self == .listenTap ? 2 : (self == .activeTap ? 1 : 0)) }
}

/// Transparent view over a whole screen: receives indirect touches and swallows scrolls and clicks.
final class CaptureView: NSView {
    var onTouches: (([TouchSample]) -> Void)?
    var onMotion: (() -> Void)?

    override init(frame: NSRect) {
        super.init(frame: frame)
        allowedTouchTypes = [.indirect]
        wantsRestingTouches = true
    }
    required init?(coder: NSCoder) { fatalError() }

    override var acceptsFirstResponder: Bool { true }
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseMoved, .activeAlways, .inVisibleRect],
                                       owner: self, userInfo: nil))
    }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    private func forward(_ e: NSEvent) { onTouches?(TouchSample.from(e.touches(matching: .any, in: nil))) }
    override func touchesBegan(with e: NSEvent) { forward(e) }
    override func touchesMoved(with e: NSEvent) { forward(e) }
    override func touchesEnded(with e: NSEvent) { forward(e) }
    override func touchesCancelled(with e: NSEvent) { forward(e) }

    override func scrollWheel(with event: NSEvent) { onMotion?() }
    override func mouseMoved(with event: NSEvent) { onMotion?() }
    override func mouseDragged(with event: NSEvent) { onMotion?() }
    override func mouseDown(with event: NSEvent) { Log.line("click while captured (swallowed)") }
    override func rightMouseDown(with event: NSEvent) { Log.line("click while captured (swallowed)") }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.black.withAlphaComponent(0.12).setFill()
        bounds.fill()
        NSColor.controlAccentColor.setStroke()
        let border = NSBezierPath(rect: bounds.insetBy(dx: 2, dy: 2))
        border.lineWidth = 4
        border.stroke()
    }
}

final class CapturePanel: NSPanel {
    var allowKey = false
    override var canBecomeKey: Bool { allowKey }

    static func make(_ frame: NSRect) -> CapturePanel {
        let p = CapturePanel(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        p.level = .screenSaver
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = false
        p.hidesOnDeactivate = false
        p.isReleasedWhenClosed = false
        p.animationBehavior = .none
        p.acceptsMouseMovedEvents = true
        p.ignoresMouseEvents = false     // must be set explicitly or clicks fall through a clear window
        p.setFrame(frame, display: false)
        return p
    }
}

/// An event tap on the gesture event type, converted with NSEvent(cgEvent:) to read NSTouch.
/// The technique is the one in ris58h/Touch-Tab (SwipeManager.swift). Needs Accessibility.
final class GestureTap {
    private(set) var port: CFMachPort?
    private var wanted = false
    var onTouches: (([TouchSample]) -> Void)?

    init?(options: CGEventTapOptions) {
        let callback: CGEventTapCallBack = { _, type, event, info in
            let me = Unmanaged<GestureTap>.fromOpaque(info!).takeUnretainedValue()
            me.handle(type, event)
            return Unmanaged.passUnretained(event)     // never changes or drops anything
        }
        let info = Unmanaged.passUnretained(self).toOpaque()
        for location in [CGEventTapLocation.cghidEventTap, .cgSessionEventTap] {
            if let p = CGEvent.tapCreate(tap: location, place: .headInsertEventTap, options: options,
                                         eventsOfInterest: NSEvent.EventTypeMask.gesture.rawValue,
                                         callback: callback, userInfo: info) {
                Log.line("gesture tap created options=\(options == .listenOnly ? "listenOnly" : "default") location=\(location == .cghidEventTap ? "hid" : "session")")
                port = p
                break
            }
        }
        guard let port else { return nil }
        CFRunLoopAddSource(CFRunLoopGetMain(), CFMachPortCreateRunLoopSource(nil, port, 0), .commonModes)
        CGEvent.tapEnable(tap: port, enable: false)
    }

    func enable(_ on: Bool) {
        wanted = on
        if let port { CGEvent.tapEnable(tap: port, enable: on) }
    }

    private func handle(_ type: CGEventType, _ event: CGEvent) {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if wanted, let port {
                Log.line("gesture tap was disabled by the system, enabling again")
                CGEvent.tapEnable(tap: port, enable: true)
            }
            return
        }
        guard wanted, type.rawValue == UInt32(NSEvent.EventType.gesture.rawValue), let e = NSEvent(cgEvent: event) else { return }
        onTouches?(TouchSample.from(e.allTouches()))
    }
}

/// One hold over another app: panels up, every touch path listening, pointer held still.
final class Capture {
    struct Stat { var events = 0, withTouches = 0, maxFingers = 0 }
    struct Result {
        var front: String
        var delivered: [TouchPath]
        var tried: [TouchPath]
        var overOtherApp: Bool
        var lines: [String]
    }
    enum Pointer: String { case untouched = "not frozen yet", frozen = "frozen", warping = "warping back" }

    private(set) var running = false
    private(set) var stage = TouchPath.panel
    private(set) var stats: [TouchPath: Stat] = [:]
    private(set) var shownPath: TouchPath?
    private(set) var pointer = Pointer.untouched
    private(set) var panels: [CapturePanel] = []
    let model = TouchModel()
    let volume = RightStripVolume()
    var onUpdate: (() -> Void)?
    var onEnd: ((Result) -> Void)?

    private var listenTap: GestureTap?
    private var activeTap: GestureTap?
    private var monitor: Any?
    private let watchdog = Watchdog()
    private var timer: Timer?
    private var activity: NSObjectProtocol?
    private var logger = TouchLogger("over-apps")
    private var front: NSRunningApplication?
    private var mayTakeFocus = true
    private var tried: [TouchPath] = []
    private var stageStarted = Date()
    private var started = Date()
    private var motionAtStageStart: UInt32 = 0
    private var motionAtStart: UInt32 = 0
    private var anchor = CGPoint.zero
    private var frozenAt = Date()
    
    var tapState: String {
        if !AXIsProcessTrusted() { return "needs Accessibility" }
        return listenTap != nil || activeTap != nil ? "ready" : "could not be created"
    }

    /// Taps are only attempted when trusted, so an untrusted run never triggers a system prompt.
    func installTaps() {
        guard AXIsProcessTrusted() else { return }
        if listenTap == nil {
            listenTap = GestureTap(options: .listenOnly)
            listenTap?.onTouches = { [weak self] in self?.deliver($0, .listenTap) }
            if listenTap == nil { Log.line("listen-only gesture tap could not be created") }
        }
        if activeTap == nil {
            activeTap = GestureTap(options: .defaultTap)
            activeTap?.onTouches = { [weak self] in self?.deliver($0, .activeTap) }
            if activeTap == nil { Log.line("active gesture tap could not be created") }
        }
    }

    private static func motionCount() -> UInt32 {
        [CGEventType.mouseMoved, .scrollWheel, .leftMouseDragged].reduce(0) {
            $0 &+ CGEventSource.counterForEventType(.combinedSessionState, eventType: $1)
        }
    }

    func start(activation: String, front: NSRunningApplication?, mayTakeFocus: Bool) {
        guard !running else { return }
        running = true
        self.front = front
        self.mayTakeFocus = mayTakeFocus
        stats = [:]; shownPath = nil; pointer = .untouched
        model.reset(); logger = TouchLogger("over-apps")
        stage = .panel; tried = [.panel]
        started = Date(); stageStarted = started
        motionAtStart = Capture.motionCount(); motionAtStageStart = motionAtStart
        activity = ProcessInfo.processInfo.beginActivity(options: .userInitiatedAllowingIdleSystemSleep, reason: "input capture")
        installTaps()

        let mouse = NSEvent.mouseLocation
        for screen in NSScreen.screens {
            let p = CapturePanel.make(screen.frame)
            let v = CaptureView(frame: NSRect(origin: .zero, size: screen.frame.size))
            v.onTouches = { [weak self] samples in
                guard let self else { return }
                self.deliver(samples, self.stage)
            }
            p.contentView = v
            if screen.frame.contains(mouse) {
                let hud = HUDView(capture: self)
                hud.setFrameOrigin(NSPoint(x: (screen.frame.width - hud.frame.width) / 2, y: 90))
                v.addSubview(hud)
                panels.insert(p, at: 0)
            } else {
                panels.append(p)
            }
            p.orderFrontRegardless()
        }
        listenTap?.enable(true)
        activeTap?.enable(true)
        monitor = NSEvent.addGlobalMonitorForEvents(matching: .gesture) { [weak self] e in
            self?.deliver(TouchSample.from(e.allTouches()), .monitor)
        }
        watchdog.arm()
        let t = Timer(timeInterval: 1.0 / 30, repeats: true) { [weak self] _ in self?.tick() }
        RunLoop.main.add(t, forMode: .common); timer = t
        Log.line("activation source=\(activation) front=\(front?.bundleIdentifier ?? "none") panels=\(panels.count) appActive=\(NSApp.isActive) accessibility=\(AXIsProcessTrusted()) taps=\(tapState) mayTakeFocus=\(mayTakeFocus)")
        onUpdate?()
    }

    func deliver(_ samples: [TouchSample], _ path: TouchPath) {
        guard running else { return }
        var s = stats[path] ?? Stat()
        s.events += 1
        let touching = samples.filter { $0.phase != .ended && $0.phase != .cancelled }
        if !touching.isEmpty {
            if s.withTouches == 0, let first = touching.first {
                Log.line("path \(path.code) (\(path.title)) DELIVERED touches=\(touching.count) x=\(String(format: "%.3f", first.pos.x)) y=\(String(format: "%.3f", first.pos.y)) appActive=\(NSApp.isActive) panelKey=\(panels.first?.isKeyWindow ?? false)")
            }
            s.withTouches += 1
            s.maxFingers = max(s.maxFingers, touching.count)
        }
        stats[path] = s
        guard !samples.isEmpty, path.priority >= (shownPath?.priority ?? 0) else { return }
        // Panel stages share one view; the other sources have their own touch identities.
        if let old = shownPath, old.priority != path.priority { model.reset() }
        shownPath = path
        let change = model.apply(samples)
        logger.log(model, change)
        volume.feed(model, change)
        onUpdate?()
    }

    private func tick() {
        let now = Date()
        if now.timeIntervalSince(started) > 20 { stop("held longer than 20 s"); return }
        holdPointer(now)
        // Move to the next, more intrusive panel stage only when a finger is evidently moving
        // and this stage has delivered nothing.
        if mayTakeFocus, stage != .activeApp, (stats[stage]?.withTouches ?? 0) == 0,
           now.timeIntervalSince(stageStarted) >= 3, Capture.motionCount() &- motionAtStageStart > 20 {
            advance()
        }
        onUpdate?()
    }

    private func holdPointer(_ now: Date) {
        guard let location = CGEvent(source: nil)?.location else { return }
        switch pointer {
        case .untouched:
            guard Capture.motionCount() != motionAtStart else { return }     // not before the first motion
            anchor = location
            let st = CGAssociateMouseAndMouseCursorPosition(0)
            pointer = .frozen; frozenAt = now
            Log.line("pointer: CGAssociateMouseAndMouseCursorPosition(0) status=\(st.rawValue) appActive=\(NSApp.isActive)")
        case .frozen:
            let drift = hypot(location.x - anchor.x, location.y - anchor.y)
            if now.timeIntervalSince(frozenAt) < 0.15 { anchor = location }
            else if drift > 4 {
                pointer = .warping
                Log.line("pointer: moved \(Int(drift)) pt although frozen; switching to warp-back")
            }
        case .warping:
            CGWarpMouseCursorPosition(anchor)
            CGAssociateMouseAndMouseCursorPosition(1)     // also ends the pause a warp causes
        }
    }

    /// Activation is a request, not a command, so check that it happened and ask again if not.
    private func handBack(to front: NSRunningApplication, attempt: Int) {
        NSApp.yieldActivation(to: front)
        front.activate()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
            guard let self, !self.running else { return }
            let now = NSWorkspace.shared.frontmostApplication
            let ok = !NSApp.isActive && now?.processIdentifier == front.processIdentifier
            Log.line("focus hand-back attempt \(attempt): ok=\(ok) appActive=\(NSApp.isActive) front=\(now?.bundleIdentifier ?? "none")")
            // Stop if the user has already moved on to a third app.
            let movedOn = now != nil && now?.processIdentifier != front.processIdentifier && now?.processIdentifier != getpid()
            guard !ok, !movedOn, attempt < 3 else { return }
            NSApp.deactivate()
            self.handBack(to: front, attempt: attempt + 1)
        }
    }

    /// Public so the self test can exercise the stages without a finger.
    func advance() {
        guard let panel = panels.first, let next = TouchPath(rawValue: stage.rawValue + 1), next.isPanel else { return }
        stage = next
        tried.append(next)
        stageStarted = Date(); motionAtStageStart = Capture.motionCount()
        model.reset(); shownPath = nil
        panel.allowKey = true
        if next == .activeApp { NSApp.activate(ignoringOtherApps: true) }
        panel.makeKeyAndOrderFront(nil)
        panel.makeFirstResponder(panel.contentView)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in
            guard let self, self.running, self.stage == next else { return }
            Log.line("stage \(next.code) (\(next.title)): panelKey=\(panel.isKeyWindow) appActive=\(NSApp.isActive) front=\(NSWorkspace.shared.frontmostApplication?.bundleIdentifier ?? "none")")
        }
        onUpdate?()
    }

    func stop(_ why: String) {
        guard running else { return }
        running = false
        timer?.invalidate(); timer = nil
        watchdog.disarm()
        let reconnect = CGAssociateMouseAndMouseCursorPosition(1).rawValue
        listenTap?.enable(false)
        activeTap?.enable(false)
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        panels.forEach { $0.orderOut(nil); $0.contentView = nil }
        panels = []
        // A key panel makes AppKit treat this app as active even though the other app stays in
        // front, so hand focus back after either of the later stages.
        if stage != .panel, let front, front.processIdentifier != getpid() { handBack(to: front, attempt: 1) }
        if let activity { ProcessInfo.processInfo.endActivity(activity) }
        activity = nil

        let name = front?.localizedName ?? "another app"
        let lines = TouchPath.allCases.map { p -> String in
            let s = stats[p] ?? Stat()
            if p.isPanel && !tried.contains(p) { return "path \(p.code) (\(p.title)): not tried" }
            if (p == .listenTap && listenTap == nil) || (p == .activeTap && activeTap == nil) {
                return "path \(p.code) (\(p.title)): not available, \(tapState)"
            }
            return "path \(p.code) (\(p.title)): events=\(s.events) withTouches=\(s.withTouches) maxFingers=\(s.maxFingers)"
        }
        Log.line("release (\(why)) held=\(String(format: "%.1f", Date().timeIntervalSince(started)))s pointer=\(pointer.rawValue) associate(true)=\(reconnect) motionEvents=\(Capture.motionCount() &- motionAtStart)")
        lines.forEach { Log.line("result " + $0) }
        let delivered = TouchPath.allCases.filter { (stats[$0]?.withTouches ?? 0) > 3 }
        let over = front?.processIdentifier != getpid()
        model.reset()
        onEnd?(Result(front: name, delivered: delivered, tried: tried, overOtherApp: over, lines: lines))
    }
}
