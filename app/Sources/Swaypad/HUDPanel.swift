import AppKit
import SwaypadCore
import SwiftUI

/// The guide on the Mac display. Exists only while the key is held, plus a short settle.
/// It never takes focus or clicks; the app underneath stays in front.
///
/// The panel and its views are built for a hold and thrown away a little after it, so an idle
/// Swaypad keeps none of them.
@MainActor
final class HUDController {
    private let engine: any SwaypadEngine
    private var panel: NSPanel?
    private let presence = HUDPresence()
    private var hideTask: Task<Void, Never>?
    static let margin: CGFloat = 40 // room for the swell and the shadow
    /// Holds close together reuse the panel.
    static let keep = Duration.seconds(10)

    init(engine: any SwaypadEngine) {
        self.engine = engine
        observe()
    }

    private func build() -> NSPanel {
        let size = NSSize(width: FieldView.size.width + Self.margin * 2, height: FieldView.size.height + Self.margin * 2)
        let panel = NSPanel(contentRect: .init(origin: .zero, size: size), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.level = .screenSaver
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        panel.hidesOnDeactivate = false
        panel.canHide = false
        panel.isReleasedWhenClosed = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        panel.setAccessibilityLabel("Swaypad guide")
        panel.contentView = NSHostingView(rootView: HUDRoot(engine: engine, presence: presence))
        return panel
    }

    /// The key is down and a hold may follow. Building takes long enough to see, so it is done now,
    /// with the panel clear, and undone if no hold comes.
    func prepare() {
        guard panel == nil, !engine.isHeld else { return }
        let panel = build()
        self.panel = panel
        place(panel, at: NSEvent.mouseLocation)
        panel.orderFrontRegardless()
        panel.displayIfNeeded()
        hideTask?.cancel()
        hideTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled else { return }
            self?.panel?.orderOut(nil)
            await self?.discardLater()
        }
    }

    private func discardLater() async {
        try? await Task.sleep(for: Self.keep, tolerance: .seconds(2))
        guard !Task.isCancelled else { return }
        panel?.contentView = nil
        panel = nil
        try? await Task.sleep(for: .seconds(1))
        guard !Task.isCancelled else { return }
        Memory.release()
    }

    private func observe() {
        withObservationTracking { _ = engine.isHeld } onChange: { [weak self] in
            Task { @MainActor in self?.heldChanged(); self?.observe() }
        }
    }

    private func heldChanged() {
        if engine.isHeld {
            hideTask?.cancel()
            let isNew = self.panel == nil
            let panel = self.panel ?? build()
            self.panel = panel
            place(panel, at: engine.anchor)
            panel.orderFrontRegardless()
            // A new view is drawn once while hidden, so that it fades in like a kept one.
            if isNew { panel.displayIfNeeded(); Task { presence.isVisible = true } } else { presence.isVisible = true }
        } else {
            // A result or a reason stays long enough to read; a plain release leaves at once.
            let linger: Duration = switch engine.field.phase {
            case .blocked: .milliseconds(2200)
            case .fired: .milliseconds(420)
            case .adjusting: .milliseconds(260)
            default: .zero
            }
            hideTask = Task { [weak self] in
                try? await Task.sleep(for: linger)
                guard !Task.isCancelled, let self else { return }
                self.presence.isVisible = false
                try? await Task.sleep(for: .milliseconds(180))
                guard !Task.isCancelled else { return }
                self.panel?.orderOut(nil)
                await self.discardLater()
            }
        }
    }

    /// Sits just above the pointer, or below it near the top of the screen, always fully on screen.
    private func place(_ panel: NSPanel, at p: CGPoint) {
        let size = panel.frame.size, gap: CGFloat = 22
        let screen = NSScreen.screens.first { $0.frame.contains(p) } ?? NSScreen.main
        guard let area = screen?.visibleFrame else { return }
        let inset = Self.margin - 12
        var y = p.y + gap - Self.margin
        let above = y + size.height - inset <= area.maxY
        if !above { y = p.y - gap - size.height + Self.margin }
        presence.anchor = above ? .bottom : .top
        let x = min(max(p.x - size.width / 2, area.minX - inset), area.maxX - size.width + inset)
        panel.setFrameOrigin(.init(x: x.rounded(), y: max(y, area.minY - inset).rounded()))
    }
}

@MainActor @Observable
final class HUDPresence {
    var isVisible = false
    var anchor: UnitPoint = .bottom
}

private struct HUDRoot: View {
    let engine: any SwaypadEngine
    let presence: HUDPresence
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        FieldView(profile: engine.activeProfile, state: engine.field, isHeld: engine.isHeld, appName: engine.frontAppName)
            // Opened dozens of times a day: nearly instant in, quicker and quieter out.
            .scaleEffect(presence.isVisible || reduceMotion ? 1 : 0.96, anchor: presence.anchor)
            .opacity(presence.isVisible ? 1 : 0)
            .animation(presence.isVisible ? .easeOut(duration: 0.09) : .easeOut(duration: 0.14), value: presence.isVisible)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

enum Memory {
    /// Hands pages freed by a closed window or guide back to macOS.
    static func release() { malloc_zone_pressure_relief(nil, 0) }
}
