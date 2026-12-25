import SwiftUI

/// A rounded slab that leans toward the finger. The leading edge swells, the trailing edge draws in.
/// The app icon, the HUD, the editor and the website all use this one outline.
struct SwellShape: Shape {
    /// -1...1, right positive.
    var dx: CGFloat
    /// -1...1, up positive.
    var dy: CGFloat
    var radius: CGFloat = Radius.field
    /// Points the leading edge moves at full travel.
    var reach: CGFloat = 13

    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { .init(dx, dy) }
        set { dx = newValue.first; dy = newValue.second }
    }

    func path(in r: CGRect) -> Path { Path(Self.outline(in: r, dx: dx, dy: dy, radius: radius, reach: reach)) }

    /// Every side is a single bow and every corner takes its tangents from the two bows it joins,
    /// so the outline never ripples, at 16 px or full size.
    static func outline(in r: CGRect, dx: CGFloat, dy: CGFloat, radius: CGFloat, reach: CGFloat) -> CGPath {
        let c = min(radius, min(r.width, r.height) / 2.2)
        func push(_ v: CGFloat) -> CGFloat { v > 0 ? v * reach : v * reach * 0.3 }
        struct Side { var a, b, along, out: CGPoint; var push: CGFloat }
        let sides = [
            Side(a: .init(x: r.minX + c, y: r.minY), b: .init(x: r.maxX - c, y: r.minY), along: .init(x: 1, y: 0), out: .init(x: 0, y: -1), push: push(dy)),
            Side(a: .init(x: r.maxX, y: r.minY + c), b: .init(x: r.maxX, y: r.maxY - c), along: .init(x: 0, y: 1), out: .init(x: 1, y: 0), push: push(dx)),
            Side(a: .init(x: r.maxX - c, y: r.maxY), b: .init(x: r.minX + c, y: r.maxY), along: .init(x: -1, y: 0), out: .init(x: 0, y: 1), push: push(-dy)),
            Side(a: .init(x: r.minX, y: r.maxY - c), b: .init(x: r.minX, y: r.minY + c), along: .init(x: 0, y: -1), out: .init(x: -1, y: 0), push: push(-dx)),
        ]
        func at(_ p: CGPoint, _ d: CGPoint, _ t: CGFloat, _ o: CGPoint, _ u: CGFloat) -> CGPoint { .init(x: p.x + d.x * t + o.x * u, y: p.y + d.y * t + o.y * u) }
        let p = CGMutablePath()
        p.move(to: sides[0].a)
        for i in 0..<4 {
            let s = sides[i], n = sides[(i + 1) % 4]
            let run = abs(s.b.x - s.a.x) + abs(s.b.y - s.a.y), handle = run * 0.36, lift = s.push * 4 / 3
            p.addCurve(to: s.b, control1: at(s.a, s.along, handle, s.out, lift), control2: at(s.b, s.along, -handle, s.out, lift))
            // Corner: leave along this bow's end tangent, arrive along the next bow's start tangent.
            let k = c * 0.62, nRun = abs(n.b.x - n.a.x) + abs(n.b.y - n.a.y)
            let slope = lift / handle, nSlope = (n.push * 4 / 3) / (nRun * 0.36)
            p.addCurve(to: n.a, control1: at(s.b, s.along, k, s.out, -k * slope), control2: at(n.a, n.along, -k, n.out, -k * nSlope))
        }
        p.closeSubpath()
        return p
    }
}

/// The mark: the slab lifting toward the finger that moves it.
struct Mark: View {
    var slab: Color = Ink.base
    var finger: Color = lamp
    var body: some View {
        GeometryReader { g in
            let s = min(g.size.width, g.size.height)
            let w = s * 0.88, h = s * 0.62
            ZStack {
                SwellShape(dx: 0, dy: 1, radius: h * 0.3, reach: s * 0.06).fill(slab)
                    .frame(width: w, height: h)
                    .offset(y: s * 0.03)
                Circle().fill(finger).frame(width: s * 0.19, height: s * 0.19)
                    .offset(y: -s * 0.1)
            }
            .frame(width: g.size.width, height: g.size.height)
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityHidden(true)
    }
}
