import CoreGraphics
import Foundation

/// What the Mac tells the capture layer.
enum HostSignal {
    case hotKey(down: Bool, shift: Bool)
    /// The modifiers now held, as reported by an event and not by polling.
    case modifiers(Set<KeyPart>)
    case touches([TouchSample])
    /// The pointer or scroll was pushed, with or without a known finger.
    case motion
    case click
    /// An ordinary key went down while captured.
    case key
    /// The Space or the displays changed, or macOS switched the event tap off.
    case interrupted
    case tick
}

/// Everything `TrackpadInput` needs from the Mac, so its rules can be tested without one.
@MainActor
protocol InputHost: AnyObject {
    var signal: ((HostSignal) -> Void)? { get set }
    var now: TimeInterval { get }
    var isTrusted: Bool { get }
    var selfPID: pid_t { get }
    var frontApp: FrontApp? { get }
    /// The last app in front that was not Swaypad.
    var lastOtherApp: FrontApp? { get }
    var hasVisibleWindow: Bool { get }
    var isActive: Bool { get }
    /// Swaypad is active and the capture panel is key, so touches reach it.
    var hasFocus: Bool { get }
    func polledKeys() -> Set<KeyPart>
    /// Key presses since login. A count only.
    func keyPressCount() -> UInt32
    func listen(_ key: ActivationKey) throws
    func unlisten()
    func setTicking(_ on: Bool)
    func showPanel()
    func takeFocus()
    func hidePanel()
    func giveFocus(to app: FrontApp, retry: Bool)
    /// The capture is over: focus is back or was never taken.
    func captureEnded()
    func startTap() -> Bool
    func stopTap()
    func freezePointer()
    func holdPointer()
    func releasePointer()
}

public enum CapturePath: String, Sendable {
    /// An active gesture event tap. Needs Accessibility and leaves focus where it is.
    case tap
    /// Swaypad becomes the active app for the hold, then hands the keyboard back.
    case focus
}

/// The real trackpad: activation key, finger positions and the keyboard hand-back.
@MainActor
public final class TrackpadInput: InputSource {
    static let chordDelay = 0.2, focusRetry = 0.25, focusLimit = 0.6, tapPatience = 0.35, holdLimit = 22.0
    static let tapWorksKey = "captureTapWorks", tapDeafKey = "captureTapDeaf"

    public var onEvent: ((InputEvent) -> Void)?
    /// The activation keys went down and a hold may start in `chordDelay`: time to get ready.
    public var onPending: (() -> Void)?
    public private(set) var focusOwner: FrontApp?

    private struct Hold {
        var path: CapturePath
        let started: TimeInterval
        var shift: Bool
        var command: Bool
        var commandWatch = ChordWatch([.command])
        var watch: ChordWatch
        var fingers = FingerTracker()
        var touches = 0
        var frozen = false
        var motions = 0
        var motionAt: TimeInterval?
        var askedAt: TimeInterval = 0
        var focused = false
        var retried = false
    }

    let host: InputHost
    private let defaults: UserDefaults
    private let log: InputLog
    private let system: String
    private var key: ActivationKey?
    private var hold: Hold?
    /// A modifier chord that has to stay down, alone, for a moment before it counts.
    private var pending: (since: TimeInterval, presses: UInt32)?
    /// Set after a modifier hold ends any other way than release, until the chord is let go.
    private var latched = false
    private var returning: (app: FrontApp, watch: FocusReturn)?
    private let gate = FocusGate()

    public convenience init() { self.init(host: MacInputHost(), defaults: .standard, log: .standard) }

    init(host: InputHost, defaults: UserDefaults, log: InputLog, system: String = ProcessInfo.processInfo.operatingSystemVersionString) {
        self.host = host; self.defaults = defaults; self.log = log; self.system = system
        host.signal = { [weak self] in self?.receive($0) }
    }

    // MARK: InputSource

    public func start(_ key: ActivationKey) throws {
        stop()
        try host.listen(key)
        self.key = key
        latched = false
        log.line("listening key=\(key.rawValue) accessibility=\(host.isTrusted)")
    }

    public func stop() {
        end(nil, because: "stopped")
        pending = nil
        key = nil
        host.unlisten()
    }

    public func cancelHold(_ reason: CancelReason) { end(nil, because: "cancelled, \(reason.rawValue)") }

    public func focusReturned() async -> Bool { await gate.passage() }

    // MARK: Signals

    private func receive(_ signal: HostSignal) {
        switch signal {
        case .hotKey(let down, let shift):
            guard key == .hotKey else { return }
            // A repeated press while already holding is swallowed by `begin`.
            if down { begin(shift: shift, command: false) } else { end(.ended, because: "released") }
        case .modifiers(let parts): modifiers(parts)
        case .touches(let samples): touches(samples)
        case .motion: motion()
        case .click: if hold != nil { onEvent?(.click) }
        case .key: end(.cancelled(.otherKey), because: "another key")
        case .interrupted: end(.cancelled(.captureLost), because: "Space, display or tap changed")
        case .tick: tick()
        }
    }

    private func modifiers(_ parts: Set<KeyPart>) {
        guard let key else { return }
        if hold != nil {
            // Events report what is held now, so one is enough.
            if !parts.isSuperset(of: key.chord.subtracting([.space])) { end(.ended, because: "released") }
            else {
                setShift(parts.contains(.shift))
                setCommand(parts.contains(.command))
            }
            return
        }
        // The hot key itself starts its holds; ⌃⌥ is only an early warning of one.
        if key == .hotKey {
            if parts.isSuperset(of: [.control, .option]), !parts.contains(.command) { onPending?() }
            return
        }
        if parts.isDisjoint(with: key.chord) { latched = false }
        if latched || !(pending == nil ? key.canStart(parts) : key.stillPending(parts)) { pending = nil }
        else if pending == nil {
            pending = (host.now, host.keyPressCount())
            host.setTicking(true)
            onPending?()
        }
    }

    private func touches(_ samples: [TouchSample]) {
        guard var h = hold else { return }
        let events = h.fingers.apply(samples)
        if let first = samples.first(where: \.isDown) {
            if h.touches == 0 {
                log.line("first touch after \(seconds(since: h.started)) at \(String(format: "%.2f,%.2f", first.position.x, first.position.y)) path=\(h.path.rawValue)")
                if h.path == .tap { defaults.set(true, forKey: Self.tapWorksKey) }
            }
            h.touches += 1
        }
        if !h.frozen, events.contains(where: { if case .moved = $0 { true } else { false } }) {
            h.frozen = true
            host.freezePointer()
        }
        hold = h
        for event in events {
            // The engine can end the hold in the middle of a batch.
            guard hold != nil else { return }
            onEvent?(event)
        }
    }

    private func motion() {
        guard var h = hold else { return }
        h.motions += 1
        if h.motionAt == nil { h.motionAt = host.now }
        if !h.frozen { h.frozen = true; host.freezePointer() }
        hold = h
    }

    private func tick() {
        let now = host.now
        if let waiting = pending, hold == nil, let key, now - waiting.since >= Self.chordDelay {
            pending = nil
            let down = host.polledKeys()
            if host.keyPressCount() != waiting.presses { latched = true }
            else if key.stillPending(down) { begin(shift: down.contains(.shift), command: down.contains(.command)) }
        }
        if hold != nil { watchHold(now) }
        if returning != nil { watchReturn(now) }
        if hold == nil && pending == nil && returning == nil { host.setTicking(false) }
    }

    private func watchHold(_ now: TimeInterval) {
        guard var h = hold else { return }
        if now - h.started > Self.holdLimit { return end(.cancelled(.timeout), because: "time limit") }
        let down = host.polledKeys()
        if h.watch.released(down) { return end(.ended, because: "released (seen by polling)") }
        if h.path == .focus {
            if !h.focused {
                if host.hasFocus {
                    h.focused = true
                    log.line("trackpad focus after \(seconds(since: h.askedAt))")
                } else if now - h.askedAt > Self.focusLimit {
                    return end(.cancelled(.noFocus), because: "macOS refused focus")
                } else if !h.retried && now - h.askedAt > Self.focusRetry {
                    h.retried = true
                    host.takeFocus()
                }
            } else if !host.isActive {
                return end(.cancelled(.captureLost), because: "focus was taken away")
            }
        }
        if h.frozen { host.holdPointer() }
        hold = h
        // Only believe Shift from a reading that can see the chord itself.
        if !down.isDisjoint(with: key?.chord.subtracting([.space]) ?? []) {
            setShift(down.contains(.shift))
            // Letting go of Command can run something, so polling has to have seen it down and then
            // up twice before it is believed.
            let released = hold?.commandWatch.released(down) == true
            if down.contains(.command) { setCommand(true) } else if released { setCommand(false) }
        }
        if h.path == .tap, h.touches == 0, h.motions >= 3, let moved = h.motionAt, now - moved > Self.tapPatience { leaveTap() }
    }

    private func setShift(_ on: Bool) {
        guard var h = hold, h.shift != on else { return }
        h.shift = on
        hold = h
        onEvent?(.shift(on))
    }

    private func setCommand(_ on: Bool) {
        guard var h = hold, h.command != on else { return }
        h.command = on
        hold = h
        onEvent?(.command(on))
    }

    // MARK: Hold

    private var tapIsDeaf: Bool { defaults.string(forKey: Self.tapDeafKey) == system }

    private func begin(shift: Bool, command: Bool) {
        guard hold == nil, let key else { return }
        var front = host.frontApp
        // While Swaypad is still active macOS may name it, or nothing at all.
        if let returning, front == nil || front?.pid == host.selfPID {
            front = returning.app       // pressed again before the keyboard got back
        } else if front == nil || (front?.pid == host.selfPID && !host.hasVisibleWindow) {
            front = host.lastOtherApp ?? front
        }
        let tap = returning == nil && front?.pid != host.selfPID && host.isTrusted && !tapIsDeaf && host.startTap()
        returning = nil
        let h = Hold(path: tap ? .tap : .focus, started: host.now, shift: shift, command: command, watch: ChordWatch(key.chord), askedAt: host.now)
        hold = h
        if !tap { borrow(from: front) }
        log.line("hold start key=\(key.rawValue) path=\(h.path.rawValue) front=\(front?.bundleID ?? "none") shift=\(shift)")
        host.setTicking(true)
        onEvent?(.began(shift: shift))
        if command, hold != nil { onEvent?(.command(true)) }
        // Only now, so the engine has read the front app before Swaypad takes its place.
        if !tap, hold != nil {
            host.showPanel()
            host.takeFocus()
        }
    }

    private func borrow(from app: FrontApp?) {
        focusOwner = app?.pid == host.selfPID ? nil : app
        if focusOwner != nil { gate.close() }
    }

    /// The tap saw the trackpad move but never a finger, so use the path that is known to work.
    private func leaveTap() {
        guard var h = hold else { return }
        log.line("event tap gave no finger positions; switching to the focus path")
        if !defaults.bool(forKey: Self.tapWorksKey) { defaults.set(system, forKey: Self.tapDeafKey) }
        host.stopTap()
        h.path = .focus
        h.askedAt = host.now
        hold = h
        borrow(from: host.frontApp)
        host.showPanel()
        host.takeFocus()
    }

    /// Gives the trackpad back first, then tells the engine.
    private func end(_ event: InputEvent?, because why: String) {
        guard let h = hold else { return }
        hold = nil
        if h.frozen { host.releasePointer() }
        if h.path == .tap { host.stopTap() } else { host.hidePanel() }
        if event != .ended, key != .hotKey { latched = true }
        log.line("hold end: \(why); held \(seconds(since: h.started)), touch events \(h.touches), pointer events \(h.motions), path \(h.path.rawValue)")
        if let app = focusOwner {
            // Let go before focus ever arrived: it may still arrive, so watch a little longer.
            let quiet = h.path == .focus && !h.focused ? Self.focusRetry : 0
            returning = (app, FocusReturn(target: app.pid, me: host.selfPID, started: host.now, quiet: quiet))
            let front = host.frontApp?.pid
            // Not if the user is already somewhere else.
            if front == nil || front == app.pid || front == host.selfPID { host.giveFocus(to: app, retry: false) }
        } else {
            host.captureEnded()
        }
        if let event { onEvent?(event) }
    }

    private func watchReturn(_ now: TimeInterval) {
        guard var r = returning else { return }
        let step = r.watch.step(front: host.frontApp?.pid, selfActive: host.isActive, now: now)
        returning = r
        switch step {
        case .wait: break
        case .retry: host.giveFocus(to: r.app, retry: true)
        case .done, .movedOn, .gaveUp:
            returning = nil
            focusOwner = nil
            host.captureEnded()
            if step == .done { log.line("focus returned after \(seconds(since: r.watch.started))") }
            else { log.line("focus NOT returned (\(step == .movedOn ? "another app is in front" : "gave up"))") }
            gate.open(step == .done)
        }
    }

    private func seconds(since start: TimeInterval) -> String { String(format: "%.2f s", host.now - start) }
}
