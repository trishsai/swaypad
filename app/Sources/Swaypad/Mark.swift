import SwiftUI

/// The mark: a trackpad, and the S a finger draws across it. model/mark.py draws the two halves.
enum MarkPath {
    static let size = CGSize(width: 152, height: 104)
    static let left = "M -45 -52 L 7.9 -52 C 1.7 -48.5 -2.9 -44.7 -6.3 -40.5 C -9.7 -36.2 -11.6 -31.5 -12.3 -26.9 C -13 -22.2 -12.6 -17.7 -11.6 -13.5 C -10.6 -9.3 -9.1 -5.2 -7.6 -1.4 C -6 2.5 -4.4 6.2 -3.2 9.7 C -1.9 13.2 -0.9 16.5 -0.5 19.4 C -0.2 22.4 -0.3 24.9 -1.1 27.3 C -1.9 29.8 -3.4 32.3 -6.3 35 C -9.2 37.7 -13.6 40.6 -19.9 43.5 C -26.2 46.4 -34.3 49.3 -44.7 52 L -45 52 C -62.12 52.00 -76.00 38.12 -76 21 L -76 -21 C -76.00 -38.12 -62.12 -52.00 -45 -52 Z"
    static let right = "M 44.7 -52 L 45 -52 C 62.12 -52.00 76.00 -38.12 76 -21 L 76 21 C 76.00 38.12 62.12 52.00 45 52 L -7.9 52 C -1.7 48.5 2.9 44.7 6.3 40.5 C 9.7 36.2 11.6 31.5 12.3 26.9 C 13 22.2 12.6 17.7 11.6 13.5 C 10.6 9.3 9.1 5.2 7.6 1.4 C 6 -2.5 4.4 -6.2 3.2 -9.7 C 1.9 -13.2 0.9 -16.5 0.5 -19.4 C 0.2 -22.4 0.3 -24.9 1.1 -27.3 C 1.9 -29.8 3.4 -32.3 6.3 -35 C 9.2 -37.7 13.6 -40.6 19.9 -43.5 C 26.2 -46.4 34.3 -49.3 44.7 -52 Z"

    /// Reads the small subset of path commands the generator writes.
    static func path(_ d: String) -> CGPath {
        let p = CGMutablePath(), t = d.split(separator: " ")
        var i = 0
        func point() -> CGPoint { defer { i += 2 }; return .init(x: Double(t[i]) ?? 0, y: Double(t[i + 1]) ?? 0) }
        while i < t.count {
            let command = t[i]
            i += 1
            switch command {
            case "M": p.move(to: point())
            case "L": p.addLine(to: point())
            case "C": let a = point(), b = point(); p.addCurve(to: point(), control1: a, control2: b)
            default: p.closeSubpath()
            }
        }
        return p
    }
    /// Both halves, or one, scaled to fill `rect` in height.
    static func fitted(_ d: [String], in rect: CGRect) -> CGPath {
        let k = min(rect.width / size.width, rect.height / size.height)
        let t = CGAffineTransform(translationX: rect.midX, y: rect.midY).scaledBy(x: k, y: k)
        let all = CGMutablePath()
        for one in d { all.addPath(path(one), transform: t) }
        return all
    }
}

struct Mark: View {
    var body: some View {
        GeometryReader { g in
            let r = CGRect(origin: .zero, size: g.size)
            Path(MarkPath.fitted([MarkPath.left], in: r)).fill(lamp)
            Path(MarkPath.fitted([MarkPath.right], in: r)).fill(coral)
        }
        .aspectRatio(MarkPath.size.width / MarkPath.size.height, contentMode: .fit)
        .accessibilityHidden(true)
    }
}
