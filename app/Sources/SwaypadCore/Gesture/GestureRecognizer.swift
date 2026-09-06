import CoreGraphics
import Foundation

/// Every distance the recognizer uses, as a fraction of the pad along the axis in question.
public enum GestureTuning {
    public static let edgeWidth = 0.18
    /// Pad width over height, so "which axis is dominant" is judged in real distance.
    public static let padAspect = 1.55
    /// Travel before anything is taken to be deliberate.
    public static let lock = 0.03
    /// Travel that arms a release or confirm action, and the fraction of it that disarms.
    public static let arm = 0.16
    public static let disarm = 0.6
    public static let detent = 0.11
    /// How far back past a detent the finger goes before that step is undone.
    public static let hysteresis = 0.5
    /// Travel for the full range of a continuous target.
    public static let fullRange = 0.6
    public static let brightnessSteps = 16.0
    /// The ring: travel from the first touch that picks a slot, and how close back drops it.
    public static let ringPick = 0.14
    public static let ringDrop = 0.09
    /// Degrees from a slot's centre before its neighbour takes over. Half a slot is 22.5.
    public static let ringHold = 29.5
    /// Free caret movement: a character is this much of the width, a line this much of the height.
    public static let caretDetent = 0.03
    public static let lineDetent = 0.08
    /// How much further the other way the finger must go before a free slide turns.
    public static let turn = 1.5
}

/// Something that should happen. The recognizer only asks; it never performs.
public enum GestureEffect: Equatable, Sendable {
    case setVolume(Double)
    case stepBrightness(Int)
    case perform(Control)
    case tick
    /// A release or confirm action is now armed, so it can be checked before it is wanted.
    case armed(Control)
    /// A finished gesture that changed a continuous target.
    case adjusted(ContinuousTarget)
    case dropped(label: String, reason: String)
    case cancelled(CancelReason, label: String?)
    case blocked(label: String, reason: String)
}

/// One hold of the activation key. Pure and deterministic: events in, field state and effects out.
public struct GestureRecognizer: Sendable {
    public private(set) var state = FieldState()
    public private(set) var profile: Profile
    public private(set) var isFinished = false
    /// Current volume reading, set by the caller before each event. Captured when the finger lands.
    public var volume: Double?
    public var volumeProblem: String?

    private let sensitivity: Double
    private var landing: CGPoint?
    private var travel = CGPoint.zero
    private var hasLanded = false
    private var needsNewLanding = false
    private var lockedVertical: Bool?
    private var baseline: Double?
    private var anchorOffset = 0.0
    private var written: Double?
    private var steps = 0
    private var armed: Direction?
    private var wasArmed: Control?
    /// A confirm or click already ran; further movement is ignored until the finger lifts.
    private var spent = false
    /// A confirm action is waiting for the click.
    var isConfirming: Bool { armed != nil && wasArmed?.commit == .confirm }
    private var adjustedTarget: ContinuousTarget?
    /// Set for a hold on the ring, which reads the direction of travel instead of areas and axes.
    private let ring: Ring?
    private var sector: Int?
    /// A free slide: which way it is going now, where it last stepped, and whether it ever has.
    private var freeVertical: Bool?
    private var anchor = CGPoint.zero
    private var hasStepped = false
    private var isRingDone = false

    public init(ring: Ring, sensitivity: Double = 1) {
        self.ring = ring
        profile = Profile(id: Ring.listID, name: "Ring", mode: .system, bundleIDs: [], centre: Field())
        self.sensitivity = sensitivity.isFinite ? min(4, max(0.25, sensitivity)) : 1
        state.ring = RingState(slots: ring.slots)
    }

    /// Nothing has been done with the finger that is down, so another layer may take over. Coming
    /// back to where it started is not the same thing.
    public var isUnmoved: Bool { lockedVertical == nil && !spent && !isRingDone && state.phase == .ready && state.offset == .zero }

    /// The slot that would run now.
    public var ringPick: Control? { state.ring?.picked.flatMap { ring?[$0] } }

    public init(profile: Profile, sensitivity: Double = 1, leftHanded: Bool = false) {
        ring = nil
        self.profile = leftHanded ? profile.mirrored : profile
        let s = profile.sensitivity * sensitivity
        self.sensitivity = s.isFinite ? min(8, max(0.1, s)) : 1
    }

    public static func area(at p: CGPoint) -> Area {
        let w = GestureTuning.edgeWidth
        let distances: [(Area, Double)] = [(.left, p.x), (.right, 1 - p.x), (.bottom, p.y), (.top, 1 - p.y)]
        // Ties in the corners go to the side edges, which come first.
        let nearest = distances.min { $0.1 < $1.1 }!
        return nearest.1 < w ? nearest.0 : .centre
    }

    public mutating func handle(_ event: InputEvent) -> [GestureEffect] {
        guard !isFinished else { return [] }
        switch event {
        case .began, .shift, .command: return []
        case .landed(let p): land(p); return []
        case .moved(let delta, let touch): return move(delta, touch)
        case .lifted: needsNewLanding = true; state.touch = nil; return []
        case .click: return click()
        case .ended: return end()
        case .cancelled(let reason): return cancel(reason)
        }
    }

    // MARK: Movement

    private mutating func land(_ p: CGPoint?) {
        // A second finger or a repeated landing must not move the area mid-gesture.
        guard !isRingDone, !hasLanded || needsNewLanding else { return }
        hasLanded = true; needsNewLanding = false
        landing = p; travel = .zero; lockedVertical = nil; armed = nil; wasArmed = nil; steps = 0; spent = false
        baseline = volume; written = nil; anchorOffset = 0
        sector = nil; freeVertical = nil; anchor = .zero
        state = FieldState()
        state.touch = p
        state.area = ring == nil ? p.map(Self.area) ?? .centre : .centre
        state.ring = ring.map { RingState(slots: $0.slots) }
    }

    private mutating func move(_ delta: CGPoint, _ touch: CGPoint?) -> [GestureEffect] {
        guard delta.x.isFinite, delta.y.isFinite else { return [] }
        if !hasLanded || needsNewLanding {
            land(touch.map { CGPoint(x: $0.x - delta.x, y: $0.y - delta.y) })
        }
        state.touch = touch
        if let touch, let landing { travel = CGPoint(x: touch.x - landing.x, y: touch.y - landing.y) }
        else { travel.x += delta.x; travel.y += delta.y }
        guard !spent, !isRingDone else { return [] }
        if ring != nil { return aim() }
        if state.area == .centre, profile.centre.free == true, profile.centre.canBeFree { return glide() }

        if lockedVertical == nil {
            if state.area != .centre {
                // An edge only listens along itself.
                guard abs(state.area.isVertical ? travel.y : travel.x) > GestureTuning.lock else { return [] }
                lockedVertical = state.area.isVertical
            } else {
                let x = travel.x * GestureTuning.padAspect, y = travel.y
                guard hypot(x, y) > GestureTuning.lock * GestureTuning.padAspect else { return [] }
                lockedVertical = abs(y) >= abs(x)
            }
        }
        let vertical = lockedVertical!
        let along = vertical ? travel.y : travel.x
        let band = tanh(along * sensitivity / GestureTuning.arm)
        state.offset = vertical ? CGPoint(x: 0, y: band) : CGPoint(x: band, y: 0)

        let axis = state.area == .centre ? (vertical ? profile.centre.vertical : profile.centre.horizontal) : profile.edges[state.area]
        switch axis {
        case .continuous(let target): return adjust(target, along)
        case .pair(let negative, let positive): return commit(negative, positive, along, vertical)
        case nil:
            state.phase = .tracking(direction(along, vertical))
            return []
        }
    }

    /// The ring: where the finger has gone from where it landed picks one of eight slots.
    private mutating func aim() -> [GestureEffect] {
        let x = travel.x * GestureTuning.padAspect * sensitivity, y = travel.y * sensitivity
        let reach = hypot(x, y)
        guard reach > GestureTuning.lock || lockedVertical != nil else { return [] }
        lockedVertical = true // under way: a layer change no longer applies
        state.offset = CGPoint(x: tanh(x / GestureTuning.arm), y: tanh(y / GestureTuning.arm))
        // Clockwise from straight up.
        let angle = atan2(x, y) * 180 / .pi
        let nearest = (Int((angle / 45).rounded()) + Ring.count) % Ring.count
        if let current = sector {
            if reach < GestureTuning.ringDrop { sector = nil }
            else if abs((angle - Double(current) * 45).remainder(dividingBy: 360)) > GestureTuning.ringHold { sector = nearest }
        } else if reach >= GestureTuning.ringPick {
            sector = nearest
        }
        let picked = sector.flatMap { ring?[$0] == nil ? nil : $0 }
        guard picked != state.ring?.picked else { return [] }
        state.ring?.picked = picked
        guard let control = ringPick else {
            state.phase = .ready
            return [.tick]
        }
        wasArmed = control
        state.phase = .picked(needsClick: control.ringNeedsClick)
        return [.armed(control), .tick]
    }

    /// Command was let go while the ring was up. What is picked runs if a slide is enough for it,
    /// and nothing else happens until the key is let go.
    public mutating func releaseRing() -> [GestureEffect] {
        guard !isFinished, !isRingDone, let control = ringPick else { return [] }
        isRingDone = true
        if control.ringNeedsClick {
            state.ring?.picked = nil
            state.phase = .ready
            return [.dropped(label: control.label, reason: "You let go of Command without clicking, so it did not run.")]
        }
        state.phase = .fired(nil, label: control.label)
        return [.perform(control)]
    }

    /// Both ways in one slide, like moving an insertion point. Each step is measured from the last,
    /// and the slide only turns when the other way clearly wins, so it doesn't zig-zag.
    private mutating func glide() -> [GestureEffect] {
        let dx = travel.x - anchor.x, dy = travel.y - anchor.y
        let x = abs(dx) * GestureTuning.padAspect * sensitivity, y = abs(dy) * sensitivity
        let needX = GestureTuning.caretDetent * GestureTuning.padAspect, needY = GestureTuning.lineDetent
        let vertical: Bool
        if let current = freeVertical {
            let turns = current ? x > y * GestureTuning.turn && x >= needX : y > x * GestureTuning.turn && y >= needY
            vertical = turns ? !current : current
        } else {
            guard x >= needX || y >= needY else { return [] }
            vertical = y > x
        }
        let detent = vertical ? GestureTuning.lineDetent : GestureTuning.caretDetent
        let position = (vertical ? dy : dx) * sensitivity / detent
        state.offset = CGPoint(x: tanh(travel.x * sensitivity / GestureTuning.arm), y: tanh(travel.y * sensitivity / GestureTuning.arm))
        // A hair under a whole step counts, so the distances don't depend on rounding.
        let n = Int(position + (position < 0 ? -1e-9 : 1e-9))
        guard n != 0 else { return [] }
        freeVertical = vertical; lockedVertical = vertical
        // The part of a step left over is kept along the way; drift across it is forgotten.
        let used = Double(n) * detent / sensitivity
        anchor = vertical ? CGPoint(x: travel.x, y: anchor.y + used) : CGPoint(x: anchor.x + used, y: travel.y)
        let axis = vertical ? profile.centre.vertical : profile.centre.horizontal
        guard case .pair(let negative, let positive)? = axis, let control = n > 0 ? positive : negative else { return [] }
        let d = direction(Double(n), vertical)
        let count = min(abs(n), 20)
        if case .fired(let last, _) = state.phase, last == d { state.stepCount += n } else { state.stepCount = n }
        state.phase = .fired(d, label: control.label)
        hasStepped = true
        return Array(repeating: .perform(control), count: count) + [.tick]
    }

    private func direction(_ along: Double, _ vertical: Bool) -> Direction {
        vertical ? (along >= 0 ? .up : .down) : (along >= 0 ? .right : .left)
    }

    private mutating func adjust(_ target: ContinuousTarget, _ along: Double) -> [GestureEffect] {
        if state.phase != .adjusting {
            // Measure from where the axis became live, so the value never jumps.
            anchorOffset = along >= 0 ? GestureTuning.lock : -GestureTuning.lock
        }
        let amount = (along - anchorOffset) * sensitivity / GestureTuning.fullRange
        switch target {
        case .volume:
            guard let baseline else {
                if case .blocked = state.phase { return [] }
                let reason = volumeProblem ?? "This output has no software volume. Change it on the device itself, or pick another output in Sound settings."
                state.phase = .blocked(reason: reason)
                return [.blocked(label: "Volume", reason: reason)]
            }
            state.phase = .adjusting
            let value = min(1, max(0, baseline + amount))
            state.value = value
            guard abs(value - (written ?? baseline)) > 0.001 else { return [] }
            written = value; adjustedTarget = .volume
            return [.setVolume(value)]
        case .brightness:
            state.phase = .adjusting
            let n = stepped(amount * GestureTuning.brightnessSteps)
            let change = n - steps
            steps = n; state.stepCount = n; state.value = nil
            guard change != 0 else { return [] }
            adjustedTarget = .brightness
            return Array(repeating: .stepBrightness(change > 0 ? 1 : -1), count: abs(change)) + [.tick]
        }
    }

    /// Whole steps with hysteresis. `position` is measured in steps from the start.
    private func stepped(_ position: Double) -> Int {
        var n = steps
        let h = GestureTuning.hysteresis
        while position >= Double(n + 1) || (n < 0 && position >= Double(n) + h) { n += 1 }
        while position <= Double(n - 1) || (n > 0 && position <= Double(n) - h) { n -= 1 }
        return n
    }

    private mutating func commit(_ negative: Control?, _ positive: Control?, _ along: Double, _ vertical: Bool) -> [GestureEffect] {
        let towards = along >= 0 ? positive : negative
        if steps != 0 || (armed == nil && towards?.commit == .step) {
            return step(negative, positive, along, vertical)
        }
        let reach = along * sensitivity
        let d = direction(along, vertical)
        if let armed {
            let sign: Double = armed == .up || armed == .right ? 1 : -1
            if reach * sign >= GestureTuning.arm * GestureTuning.disarm { return [] }
            self.armed = nil
        }
        guard abs(reach) >= GestureTuning.arm, let control = towards, control.commit != .step else {
            state.phase = .tracking(d)
            return []
        }
        armed = d; wasArmed = control
        state.phase = control.commit == .confirm ? .needsConfirm(d) : .armed(d)
        return [.armed(control), .tick]
    }

    private mutating func step(_ negative: Control?, _ positive: Control?, _ along: Double, _ vertical: Bool) -> [GestureEffect] {
        var n = stepped(along * sensitivity / GestureTuning.detent)
        // Never count towards a side that has no step action, or coming back would fire the other one.
        if (n > 0 && positive?.commit != .step) || (n < 0 && negative?.commit != .step) { n = 0 }
        guard n != steps else {
            if steps == 0 { state.phase = .tracking(direction(along, vertical)) }
            return []
        }
        let up = n > steps
        let count = abs(n - steps)
        steps = n; state.stepCount = n
        guard let control = up ? positive : negative, control.commit == .step else { return [] }
        state.phase = .fired(vertical ? (up ? .up : .down) : (up ? .right : .left), label: control.label)
        return Array(repeating: .perform(control), count: count) + [.tick]
    }

    // MARK: Commit

    /// The engine used this click itself, to send what was chosen. Nothing else happens until the finger lifts.
    public mutating func claimClick(label: String) {
        armed = nil; wasArmed = nil; spent = true
        state.phase = .fired(nil, label: label)
    }

    private mutating func click() -> [GestureEffect] {
        if ring != nil {
            guard !isRingDone, let control = ringPick, control.ringNeedsClick else { return [] }
            isRingDone = true
            state.phase = .fired(nil, label: control.label)
            return [.perform(control)]
        }
        if let d = armed, let control = wasArmed, control.commit == .confirm {
            armed = nil; wasArmed = nil; spent = true
            state.phase = .fired(d, label: control.label)
            return [.perform(control)]
        }
        // With movement under way a click is most likely an accident, so it does nothing.
        guard lockedVertical == nil, armed == nil, let control = profile.click else { return [] }
        state.phase = .fired(nil, label: control.label)
        return [.perform(control)]
    }

    private mutating func end() -> [GestureEffect] {
        isFinished = true
        if ring != nil {
            guard !isRingDone else { return [] }
            if let control = ringPick {
                if control.ringNeedsClick {
                    state.phase = .ready
                    state.ring?.picked = nil
                    return [.dropped(label: control.label, reason: "You released the key without clicking, so it did not run.")]
                }
                state.phase = .fired(nil, label: control.label)
                return [.perform(control)]
            }
            return wasArmed.map { [.dropped(label: $0.label, reason: "You moved back to the middle before releasing the key.")] } ?? []
        }
        if let d = armed, let control = wasArmed {
            armed = nil
            if control.commit == .release {
                state.phase = .fired(d, label: control.label)
                return [.perform(control)]
            }
            state.phase = .ready
            return [.dropped(label: control.label, reason: "You released the key without clicking, so it did not run.")]
        }
        if let control = wasArmed {
            return [.dropped(label: control.label, reason: "You moved back to the middle before releasing the key.")]
        }
        return adjustedTarget.map { [.adjusted($0)] } ?? []
    }

    private mutating func cancel(_ reason: CancelReason) -> [GestureEffect] {
        isFinished = true
        let label = isRingDone ? nil : ringPick?.label ?? (armed != nil ? wasArmed?.label : nil)
        // Something that already happened is not reported as dropped.
        // A trackpad that could never be read is always worth saying.
        let moved = ring == nil ? lockedVertical != nil && steps == 0 && adjustedTarget == nil && !spent && !hasStepped
            : ringPick != nil && !isRingDone
        let underWay = reason == .noFocus || moved
        state.ring?.picked = nil
        armed = nil
        state.phase = underWay && reason != .otherKey ? .blocked(reason: reason.explanation) : .ready
        state.offset = .zero
        if underWay { return [.cancelled(reason, label: label)] }
        return adjustedTarget.map { [.adjusted($0)] } ?? []
    }
}

extension Control {
    /// On the ring a slide and a release are enough, except for what the safety rules always hold
    /// back for a click: a saved command, a sequence, a new session, or anything set to confirm.
    public var ringNeedsClick: Bool {
        switch action {
        case .shell, .sequence, .agent(.runSavedTest), .agent(.startSession): true
        default: commit == .confirm
        }
    }
}

extension Profile {
    /// Left-handed layout: the two side edges change places. Directions keep their meaning.
    public var mirrored: Profile {
        var p = self
        (p.edges.left, p.edges.right) = (edges.right, edges.left)
        return p
    }
}
