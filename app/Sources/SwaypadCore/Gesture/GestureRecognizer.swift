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

    public init(profile: Profile, sensitivity: Double = 1, leftHanded: Bool = false) {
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
        case .began, .shift: return []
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
        guard !hasLanded || needsNewLanding else { return }
        hasLanded = true; needsNewLanding = false
        landing = p; travel = .zero; lockedVertical = nil; armed = nil; wasArmed = nil; steps = 0; spent = false
        baseline = volume; written = nil; anchorOffset = 0
        state = FieldState()
        state.touch = p
        state.area = p.map(Self.area) ?? .centre
    }

    private mutating func move(_ delta: CGPoint, _ touch: CGPoint?) -> [GestureEffect] {
        guard delta.x.isFinite, delta.y.isFinite else { return [] }
        if !hasLanded || needsNewLanding {
            land(touch.map { CGPoint(x: $0.x - delta.x, y: $0.y - delta.y) })
        }
        state.touch = touch
        if let touch, let landing { travel = CGPoint(x: touch.x - landing.x, y: touch.y - landing.y) }
        else { travel.x += delta.x; travel.y += delta.y }
        guard !spent else { return [] }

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
        let label = armed != nil ? wasArmed?.label : nil
        // Something that already happened is not reported as dropped.
        // A trackpad that could never be read is always worth saying.
        let underWay = reason == .noFocus || (lockedVertical != nil && steps == 0 && adjustedTarget == nil && !spent)
        armed = nil
        state.phase = underWay && reason != .otherKey ? .blocked(reason: reason.explanation) : .ready
        state.offset = .zero
        if underWay { return [.cancelled(reason, label: label)] }
        return adjustedTarget.map { [.adjusted($0)] } ?? []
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
