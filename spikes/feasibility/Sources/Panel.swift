import AppKit

/// Permission-free capture: a clear non-activating panel per screen receives scroll and
/// mouse-moved events itself, so the app underneath does not.
final class CaptureView: NSView {
    var onScroll: ((NSEvent) -> Void)?
    var onMove: ((NSEvent) -> Void)?
    var onClick: (() -> Void)?

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseMoved, .activeAlways, .inVisibleRect],
                                       owner: self, userInfo: nil))
    }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func scrollWheel(with event: NSEvent) { onScroll?(event) }
    override func mouseMoved(with event: NSEvent) { onMove?(event) }
    override func mouseDragged(with event: NSEvent) { onMove?(event) }
    override func mouseDown(with event: NSEvent) { onClick?() }
    override func rightMouseDown(with event: NSEvent) { onClick?() }   // Control-click arrives here
    override func magnify(with event: NSEvent) { Log.line("panel: received magnify") }
    override func rotate(with event: NSEvent) { Log.line("panel: received rotate") }
    override func swipe(with event: NSEvent) { Log.line("panel: received swipe") }
    override func smartMagnify(with event: NSEvent) { Log.line("panel: received smartMagnify") }
}

final class CapturePanels {
    private(set) var panels: [NSPanel] = []
    private(set) var views: [CaptureView] = []
    var label = NSTextField(labelWithString: "")

    static func make(frame: NSRect, explicitlyHitTestable: Bool?) -> NSPanel {
        let p = NSPanel(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        p.level = .screenSaver
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = false
        p.hidesOnDeactivate = false
        p.isReleasedWhenClosed = false
        p.animationBehavior = .none
        p.acceptsMouseMovedEvents = true
        if let v = explicitlyHitTestable { p.ignoresMouseEvents = !v }
        p.setFrame(frame, display: false)
        return p
    }

    func show(explicitlyHitTestable: Bool? = true, onScroll: @escaping (NSEvent) -> Void,
              onMove: @escaping (NSEvent) -> Void, onClick: @escaping () -> Void) {
        hide()
        for screen in NSScreen.screens {
            let p = CapturePanels.make(frame: screen.frame, explicitlyHitTestable: explicitlyHitTestable)
            let v = CaptureView(frame: NSRect(origin: .zero, size: screen.frame.size))
            v.onScroll = onScroll; v.onMove = onMove; v.onClick = onClick
            p.contentView = v
            p.orderFrontRegardless()      // never makeKey: the front app keeps keyboard focus
            panels.append(p); views.append(v)
        }
        label.textColor = .white; label.backgroundColor = NSColor.black.withAlphaComponent(0.7)
        label.drawsBackground = true; label.font = .monospacedDigitSystemFont(ofSize: 14, weight: .medium)
        label.stringValue = ""; label.isHidden = true
        views.first?.addSubview(label)
    }

    func status(_ text: String) {
        label.stringValue = " \(text) "
        label.sizeToFit()
        if let v = views.first { label.setFrameOrigin(NSPoint(x: v.bounds.midX - label.frame.width / 2, y: 80)) }
        label.isHidden = false
    }

    func hide() {
        panels.forEach { $0.orderOut(nil) }
        panels = []; views = []
    }
}
