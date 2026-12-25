import AppKit

/// Five areas of the trackpad. Positions are NSTouch.normalizedPosition: (0,0) is bottom left.
enum Zone: String, CaseIterable {
    case left, right, top, bottom, centre

    static let strip: CGFloat = 0.18

    var title: String {
        switch self {
        case .left: return "Left"
        case .right: return "Right"
        case .top: return "Top"
        case .bottom: return "Bottom"
        case .centre: return "Centre"
        }
    }

    /// Corners go to whichever edge is nearer, so the strips meet on the diagonal.
    static func at(_ p: CGPoint) -> Zone {
        let h = min(p.x, 1 - p.x), v = min(p.y, 1 - p.y)
        if h >= strip && v >= strip { return .centre }
        if h <= v { return p.x < 0.5 ? .left : .right }
        return p.y < 0.5 ? .bottom : .top
    }

    /// Outline in normalized coordinates.
    var polygon: [CGPoint] {
        let s = Zone.strip, t = 1 - Zone.strip
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }
        switch self {
        case .left: return [p(0, 0), p(s, s), p(s, t), p(0, 1)]
        case .right: return [p(1, 0), p(1, 1), p(t, t), p(t, s)]
        case .top: return [p(0, 1), p(s, t), p(t, t), p(1, 1)]
        case .bottom: return [p(0, 0), p(1, 0), p(t, s), p(s, s)]
        case .centre: return [p(s, s), p(t, s), p(t, t), p(s, t)]
        }
    }

    /// Position along the edge, 0 to 1 (up on the sides, rightwards on top and bottom).
    func along(_ p: CGPoint) -> CGFloat? {
        switch self {
        case .left, .right: return min(1, max(0, p.y))
        case .top, .bottom: return min(1, max(0, p.x))
        case .centre: return nil
        }
    }

    func value(_ p: CGPoint) -> String {
        if let a = along(p) { return "\(Int((a * 100).rounded()))% \(self == .left || self == .right ? "up" : "across")" }
        return "\(Int((p.x * 100).rounded()))% across, \(Int((p.y * 100).rounded()))% up"
    }
}

struct TouchSample {
    var id: Int
    var pos: CGPoint
    var phase: NSTouch.Phase
    var resting: Bool
    var device: NSSize

    static func from(_ touches: Set<NSTouch>) -> [TouchSample] {
        touches.filter { $0.type == .indirect }.map {
            TouchSample(id: $0.identity.hash, pos: $0.normalizedPosition, phase: $0.phase,
                        resting: $0.isResting, device: $0.deviceSize)
        }
    }
}

/// Fingers currently on the pad. The area a finger landed in stays with it until it lifts.
final class TouchModel {
    struct Finger {
        var id: Int
        var order: Int
        var zone: Zone
        var start: CGPoint
        var pos: CGPoint
        var resting: Bool
    }

    private(set) var fingers: [Int: Finger] = [:]
    private var primaryID: Int?
    private var counter = 0
    private(set) var device = NSSize.zero

    /// The finger whose area is selected: the first one down that is not resting.
    var primary: Finger? { primaryID.flatMap { fingers[$0] } }
    var active: [Finger] { fingers.values.sorted { $0.order < $1.order } }

    struct Change {
        var began: [Finger] = []
        var ended: [Finger] = []
        var dx: CGFloat = 0      // movement of the primary finger in this update
        var dy: CGFloat = 0
    }

    /// `samples` is a full snapshot of the event's touches. An empty one is ignored.
    @discardableResult
    func apply(_ samples: [TouchSample]) -> Change {
        var change = Change()
        guard !samples.isEmpty else { return change }
        var seen = Set<Int>()
        for s in samples {
            seen.insert(s.id)
            device = s.device
            if s.phase == .ended || s.phase == .cancelled {
                if let f = fingers.removeValue(forKey: s.id) { change.ended.append(f) }
                continue
            }
            if var f = fingers[s.id] {
                if s.id == primaryID { change.dx = s.pos.x - f.pos.x; change.dy = s.pos.y - f.pos.y }
                f.pos = s.pos; f.resting = s.resting
                fingers[s.id] = f
            } else {
                counter += 1
                let f = Finger(id: s.id, order: counter, zone: Zone.at(s.pos), start: s.pos, pos: s.pos, resting: s.resting)
                fingers[s.id] = f
                change.began.append(f)
            }
        }
        for (id, f) in fingers where !seen.contains(id) {   // lifted without an end event
            fingers[id] = nil
            change.ended.append(f)
        }
        if primaryID == nil || fingers[primaryID!] == nil {
            primaryID = active.first { !$0.resting }?.id
        }
        return change
    }

    func reset() { fingers = [:]; primaryID = nil }
}

/// Logs finger positions: every landing and lift, and movement at most four times a second.
struct TouchLogger {
    let label: String
    private var last = Date.distantPast

    init(_ label: String) { self.label = label }

    mutating func log(_ model: TouchModel, _ change: TouchModel.Change) {
        for f in change.began { line("landed", f) }
        for f in change.ended { line("lifted", f) }
        if change.began.isEmpty, change.ended.isEmpty, change.dx != 0 || change.dy != 0,
           Date().timeIntervalSince(last) > 0.25, let f = model.primary {
            last = Date(); line("moved", f)
        }
    }

    private func line(_ phase: String, _ f: TouchModel.Finger) {
        Log.line("touch \(label) \(phase) area=\(f.zone.rawValue) x=\(String(format: "%.3f", f.pos.x)) y=\(String(format: "%.3f", f.pos.y))\(f.resting ? " resting" : "")")
    }
}

/// The one real control in this test: the right strip changes system volume.
final class RightStripVolume {
    private var finger: Int?
    private var travelled: CGFloat = 0
    private var upTravel: CGFloat = 0
    private var target: Float = 0
    private var startValue: Float?
    private var lastLog = Date.distantPast
    /// Called with the value read back from the device after a real change.
    var onChange: ((Float) -> Void)?

    func feed(_ model: TouchModel, _ change: TouchModel.Change) {
        guard let f = model.primary, f.zone == .right else { finger = nil; return }
        if finger != f.id { finger = f.id; travelled = 0; upTravel = 0; startValue = nil; return }
        travelled += change.dy
        guard change.dy != 0, abs(travelled) >= 0.03, let now = Volume.get() else { return }   // ignore a wobble
        if startValue == nil { startValue = now; target = now }
        target = min(1, max(0, target + Float(change.dy) * 1.25))
        upTravel = change.dy > 0 ? upTravel + change.dy : 0
        if upTravel > 0.02, Volume.muted() == true {
            Log.line("volume: unmuting because the finger is raising it")
            Volume.setMuted(false)
        }
        Volume.set(target)
        guard let read = Volume.get() else { return }
        if Date().timeIntervalSince(lastLog) > 0.2 {
            lastLog = Date()
            Log.line("volume wrote=\(String(format: "%.3f", target)) read=\(String(format: "%.3f", read)) muted=\(Volume.muted().map(String.init) ?? "n/a")")
        }
        if let s = startValue, abs(read - s) > 0.005 { onChange?(read) }
    }
}
