import AppKit

@MainActor
public final class WindowPlacer {
    private var previous: (window: AXUIElement, frame: CGRect)?

    public init() {}

    /// All rects share one coordinate space. `center` keeps the window's size where it fits.
    nonisolated static func frame(_ placement: WindowPlacement, window: CGSize, visible v: CGRect) -> CGRect {
        switch placement {
        case .left: return CGRect(x: v.minX, y: v.minY, width: (v.width / 2).rounded(.down), height: v.height)
        case .right:
            let half = (v.width / 2).rounded(.down)
            return CGRect(x: v.maxX - half, y: v.minY, width: half, height: v.height)
        case .maximize: return v
        case .center:
            let w = min(window.width, v.width), h = min(window.height, v.height)
            return CGRect(x: (v.midX - w / 2).rounded(), y: (v.midY - h / 2).rounded(), width: w, height: h)
        }
    }

    func place(_ placement: WindowPlacement, app: FrontApp) -> ActionResult {
        guard AXIsProcessTrusted() else { return .failed("Swaypad needs Accessibility to move windows. Allow it in System Settings, Privacy & Security, Accessibility.") }
        let element = AXUIElementCreateApplication(app.pid)
        AXUIElementSetMessagingTimeout(element, 0.25)
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXFocusedWindowAttribute as CFString, &value) == .success, let value,
              CFGetTypeID(value) == AXUIElementGetTypeID() else { return .failed("\(app.name) has no window in front to move.") }
        let window = value as! AXUIElement
        var full: CFTypeRef?
        if AXUIElementCopyAttributeValue(window, "AXFullScreen" as CFString, &full) == .success, full as? Bool == true {
            return .failed("This window is full screen. Leave full screen first.")
        }
        guard let current = frame(of: window), let primary = NSScreen.screens.first else { return .failed("\(app.name) would not report its window.") }
        // Accessibility counts down from the top of the main display; AppKit counts up from its bottom.
        func flip(_ r: CGRect) -> CGRect { CGRect(x: r.minX, y: primary.frame.height - r.maxY, width: r.width, height: r.height) }
        let centre = CGPoint(x: current.midX, y: current.midY)
        let screen = NSScreen.screens.first { flip($0.frame).contains(centre) } ?? primary
        let target = Self.frame(placement, window: current.size, visible: flip(screen.visibleFrame))
        guard set(window, target) else { return .failed("\(app.name) did not allow its window to be moved.") }
        previous = (window, current)
        return .ok("Moved the window.")
    }

    /// Puts the last moved window back where it was.
    public func undoLastPlacement() -> ActionResult {
        guard let last = previous else { return .failed("There is no window placement to undo.") }
        guard set(last.window, last.frame) else { return .failed("That window is no longer there to move back.") }
        previous = nil
        return .ok("Put the window back.")
    }

    private func frame(of window: AXUIElement) -> CGRect? {
        var position: CFTypeRef?, size: CFTypeRef?
        guard AXUIElementCopyAttributeValue(window, kAXPositionAttribute as CFString, &position) == .success,
              AXUIElementCopyAttributeValue(window, kAXSizeAttribute as CFString, &size) == .success,
              let position, let size else { return nil }
        var p = CGPoint.zero, s = CGSize.zero
        guard AXValueGetValue(position as! AXValue, .cgPoint, &p), AXValueGetValue(size as! AXValue, .cgSize, &s) else { return nil }
        return CGRect(origin: p, size: s)
    }

    private func set(_ window: AXUIElement, _ rect: CGRect) -> Bool {
        var origin = rect.origin, size = rect.size
        guard let p = AXValueCreate(.cgPoint, &origin), let s = AXValueCreate(.cgSize, &size) else { return false }
        // Position, size, position: an app may clamp the size while the window is still in the old place.
        let moved = AXUIElementSetAttributeValue(window, kAXPositionAttribute as CFString, p)
        AXUIElementSetAttributeValue(window, kAXSizeAttribute as CFString, s)
        AXUIElementSetAttributeValue(window, kAXPositionAttribute as CFString, p)
        return moved == .success
    }
}
