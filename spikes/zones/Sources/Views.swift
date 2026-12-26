import AppKit

/// Type scale: 20 title, 17 readout, 13 body, 11 caption. Spacing steps: 4, 8, 12, 16, 24.
enum Style {
    static func font(_ size: CGFloat, _ weight: NSFont.Weight = .regular) -> NSFont {
        .monospacedDigitSystemFont(ofSize: size, weight: weight)
    }

    static func height(_ s: String, size: CGFloat, weight: NSFont.Weight = .regular, width: CGFloat) -> CGFloat {
        ceil((s as NSString).boundingRect(with: NSSize(width: width, height: 1000), options: [.usesLineFragmentOrigin],
                                          attributes: [.font: font(size, weight)]).height)
    }

    /// Draws in a flipped view. `rect` wraps; text never spills past it.
    static func text(_ s: String, in rect: NSRect, size: CGFloat = 13, weight: NSFont.Weight = .regular,
                     color: NSColor = .labelColor, align: NSTextAlignment = .left) {
        let p = NSMutableParagraphStyle()
        p.alignment = align
        p.lineBreakMode = .byWordWrapping
        (s as NSString).draw(with: rect, options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine],
                             attributes: [.font: font(size, weight), .foregroundColor: color, .paragraphStyle: p])
    }

    static func dot(_ centre: NSPoint, radius: CGFloat, on: Bool) {
        let path = NSBezierPath(ovalIn: NSRect(x: centre.x - radius, y: centre.y - radius, width: radius * 2, height: radius * 2))
        if on { NSColor.systemGreen.setFill(); path.fill() }
        else { NSColor.tertiaryLabelColor.setStroke(); path.lineWidth = 1.5; path.stroke() }
    }
}

/// A view that paints itself with a closure, origin top left.
class Canvas: NSView {
    var paint: ((NSRect) -> Void)?
    override var isFlipped: Bool { true }
    override func draw(_ dirtyRect: NSRect) { paint?(bounds) }
}

final class Card: Canvas {
    override func draw(_ dirtyRect: NSRect) {
        let path = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: 12, yRadius: 12)
        NSColor.controlBackgroundColor.setFill(); path.fill()
        NSColor.separatorColor.setStroke(); path.lineWidth = 1; path.stroke()
        paint?(bounds)
    }
}

/// The drawing of the trackpad with its five areas and a dot for every finger.
final class PadView: Canvas {
    var model: TouchModel?
    var message = ""
    var compact = false

    private var padRect: NSRect {
        let d = model?.device ?? .zero
        let aspect = d.width > 0 && d.height > 0 ? d.width / d.height : 1.55
        let w = min(bounds.width, bounds.height * aspect)
        return NSRect(x: (bounds.width - w) / 2, y: (bounds.height - w / aspect) / 2, width: w, height: w / aspect)
    }

    private func point(_ n: CGPoint, _ r: NSRect) -> NSPoint {
        NSPoint(x: r.minX + n.x * r.width, y: r.minY + (1 - n.y) * r.height)
    }

    override func draw(_ dirtyRect: NSRect) {
        let r = padRect
        let outline = NSBezierPath(roundedRect: r.insetBy(dx: 1, dy: 1), xRadius: 16, yRadius: 16)
        NSColor.labelColor.withAlphaComponent(0.04).setFill(); outline.fill()
        NSGraphicsContext.saveGraphicsState()
        outline.addClip()
        let selected = model?.primary
        for zone in Zone.allCases {
            let path = NSBezierPath()
            for (i, n) in zone.polygon.enumerated() {
                if i == 0 { path.move(to: point(n, r)) } else { path.line(to: point(n, r)) }
            }
            path.close()
            if selected?.zone == zone { NSColor.controlAccentColor.withAlphaComponent(0.22).setFill(); path.fill() }
            NSColor.separatorColor.setStroke(); path.lineWidth = 1; path.stroke()
        }
        // Where along the edge the finger is.
        if let f = selected, let a = f.zone.along(f.pos) {
            let s = Zone.strip
            let line = NSBezierPath()
            switch f.zone {
            case .left: line.move(to: point(CGPoint(x: 0, y: a), r)); line.line(to: point(CGPoint(x: s, y: a), r))
            case .right: line.move(to: point(CGPoint(x: 1 - s, y: a), r)); line.line(to: point(CGPoint(x: 1, y: a), r))
            case .top: line.move(to: point(CGPoint(x: a, y: 1 - s), r)); line.line(to: point(CGPoint(x: a, y: 1), r))
            case .bottom: line.move(to: point(CGPoint(x: a, y: 0), r)); line.line(to: point(CGPoint(x: a, y: s), r))
            case .centre: break
            }
            NSColor.controlAccentColor.setStroke(); line.lineWidth = 3; line.stroke()
        }
        NSGraphicsContext.restoreGraphicsState()
        NSColor.separatorColor.setStroke(); outline.lineWidth = 1.5; outline.stroke()

        let size: CGFloat = compact ? 11 : 13
        let centres: [Zone: CGPoint] = [.left: CGPoint(x: Zone.strip / 2, y: 0.5), .right: CGPoint(x: 1 - Zone.strip / 2, y: 0.5),
                                        .top: CGPoint(x: 0.5, y: 1 - Zone.strip / 2), .bottom: CGPoint(x: 0.5, y: Zone.strip / 2),
                                        .centre: CGPoint(x: 0.5, y: 0.5)]
        for zone in Zone.allCases {
            let c = point(centres[zone]!, r)
            let on = selected?.zone == zone
            let name = zone == .right && !compact ? "Right\nvolume" : zone.title
            let lines: CGFloat = name.contains("\n") ? 2 : 1
            Style.text(name, in: NSRect(x: c.x - 48, y: c.y - lines * (size + 3) / 2, width: 96, height: lines * (size + 4)),
                       size: size, weight: on ? .semibold : .regular, color: on ? .labelColor : .secondaryLabelColor, align: .center)
        }
        if !message.isEmpty, model?.fingers.isEmpty != false {
            Style.text(message, in: NSRect(x: r.midX - 130, y: r.midY + 16, width: 260, height: 44),
                       size: 11, color: .secondaryLabelColor, align: .center)
        }
        for f in model?.active ?? [] {
            let c = point(f.pos, r)
            let radius: CGFloat = compact ? 9 : 14
            let circle = NSBezierPath(ovalIn: NSRect(x: c.x - radius, y: c.y - radius, width: radius * 2, height: radius * 2))
            if f.resting {
                NSColor.secondaryLabelColor.setStroke(); circle.lineWidth = 2; circle.stroke()
            } else {
                (f.id == selected?.id ? NSColor.controlAccentColor : NSColor.secondaryLabelColor).setFill(); circle.fill()
                NSColor.white.setStroke(); circle.lineWidth = 2; circle.stroke()
            }
        }
    }
}

struct HUDState {
    var model: TouchModel
    var path: TouchPath?
    var stage: TouchPath
    var pointer: Capture.Pointer
    var volume: String
}

/// The small card shown over the other app while the key is held.
final class HUDView: Canvas {
    private let pad = PadView(frame: NSRect(x: 16, y: 44, width: 328, height: 212))
    private var state: () -> HUDState

    init(state: @escaping () -> HUDState) {
        self.state = state
        super.init(frame: NSRect(x: 0, y: 0, width: 360, height: 356))
        pad.compact = true
        addSubview(pad)
    }
    convenience init(capture: Capture) {
        self.init { [unowned capture] in
            HUDState(model: capture.model, path: capture.shownPath, stage: capture.stage,
                     pointer: capture.pointer, volume: volumeText())
        }
    }
    required init?(coder: NSCoder) { fatalError() }

    // Touches go to the view under the pointer; let the full-screen view behind receive them.
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    func refresh() { needsDisplay = true; pad.needsDisplay = true }

    override func draw(_ dirtyRect: NSRect) {
        let s = state()
        pad.model = s.model
        let card = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: 16, yRadius: 16)
        NSColor.windowBackgroundColor.setFill(); card.fill()
        NSColor.separatorColor.setStroke(); card.stroke()
        Style.text(EasyTest.on ? "Slide one finger on the trackpad" : "Swaypad Test is capturing", in: NSRect(x: 16, y: 12, width: 328, height: 18), weight: .semibold)
        Style.text(EasyTest.on ? "" : "Let go to stop", in: NSRect(x: 16, y: 14, width: 328, height: 16), size: 11,
                   color: .secondaryLabelColor, align: .right)
        if let f = s.model.primary {
            Style.text("\(f.zone.title) · \(f.zone.value(f.pos))", in: NSRect(x: 16, y: 264, width: 328, height: 22), size: 17, weight: .semibold)
            let dx = Int(((f.pos.x - f.start.x) * 100).rounded()), dy = Int(((f.pos.y - f.start.y) * 100).rounded())
            Style.text("Fingers \(s.model.fingers.count) · moved \(dx >= 0 ? "+" : "")\(dx)% across, \(dy >= 0 ? "+" : "")\(dy)% up",
                       in: NSRect(x: 16, y: 290, width: 328, height: 16), size: 11, color: .secondaryLabelColor)
        } else {
            Style.text("Waiting for your finger", in: NSRect(x: 16, y: 264, width: 328, height: 22), size: 17, weight: .semibold)
            Style.text(EasyTest.on ? "Lift your finger, then slide again." : "Lift every finger, then slide again. Keep holding.",
                       in: NSRect(x: 16, y: 290, width: 328, height: 16), size: 11, color: .secondaryLabelColor)
        }
        let via = s.path.map { "Touches via \($0.code): \($0.title)" } ?? "Trying \(s.stage.code): \(s.stage.title)"
        Style.text(via, in: NSRect(x: 16, y: 312, width: 328, height: 16), size: 11, color: .secondaryLabelColor)
        Style.text("Pointer \(s.pointer.rawValue) · \(s.volume)", in: NSRect(x: 16, y: 330, width: 328, height: 16),
                   size: 11, color: .secondaryLabelColor)
    }
}

func volumeText() -> String {
    guard let v = Volume.get() else { return "No software volume" }
    return "Volume \(Int((v * 100).rounded()))%\(Volume.muted() == true ? ", muted" : "")"
}

func appIcon() -> NSImage {
    NSImage(size: NSSize(width: 512, height: 512), flipped: false) { _ in
        let tile = NSBezierPath(roundedRect: NSRect(x: 40, y: 40, width: 432, height: 432), xRadius: 96, yRadius: 96)
        NSColor(srgbRed: 0.10, green: 0.42, blue: 0.90, alpha: 1).setFill(); tile.fill()
        NSColor.white.setStroke()
        let pad = NSRect(x: 96, y: 140, width: 320, height: 232)
        let outer = NSBezierPath(roundedRect: pad, xRadius: 36, yRadius: 36)
        outer.lineWidth = 20; outer.stroke()
        let inner = pad.insetBy(dx: 64, dy: 50)
        let box = NSBezierPath(rect: inner); box.lineWidth = 10; box.stroke()
        NSColor.white.setFill()
        NSBezierPath(ovalIn: NSRect(x: 352, y: 226, width: 52, height: 52)).fill()
        return true
    }
}
