import AppKit

/// Pure motion math: AppKit events in, finger travel out (up and right are positive).
struct Motion {
    enum Source: String { case oneFinger, twoFinger }
    var source: Source?
    var x = 0.0, y = 0.0
    var lockedVertical: Bool?

    static func fingerDelta(scrollX: Double, scrollY: Double, inverted: Bool) -> (x: Double, y: Double) {
        // AppKit: positive deltaY moves content down. "inverted" is true when natural scrolling is on.
        (inverted ? scrollX : -scrollX, inverted ? -scrollY : scrollY)
    }

    /// Returns false when the event must not move anything (momentum, or the other finger count).
    mutating func scroll(_ e: NSEvent) -> Bool {
        guard e.momentumPhase.isEmpty else { return false }
        let scale = e.hasPreciseScrollingDeltas ? 1.0 : 10.0
        let d = Motion.fingerDelta(scrollX: e.scrollingDeltaX * scale, scrollY: e.scrollingDeltaY * scale,
                                   inverted: e.isDirectionInvertedFromDevice)
        return add(.twoFinger, d.x, d.y)
    }

    mutating func move(dx: Double, dy: Double) -> Bool { add(.oneFinger, dx, -dy) }

    private mutating func add(_ s: Source, _ dx: Double, _ dy: Double) -> Bool {
        if dx == 0 && dy == 0 { return false }
        if source == nil { source = s }
        guard source == s else { return false }
        x += dx; y += dy
        if lockedVertical == nil, max(abs(x), abs(y)) > 12 { lockedVertical = abs(y) >= abs(x) }
        return true
    }
}
