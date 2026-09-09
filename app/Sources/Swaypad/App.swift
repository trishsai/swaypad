import AppKit
import SwaypadCore
import SwiftUI

@main
struct SwaypadApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    var body: some Scene {
        MenuBarExtra {
            MenuContent(engine: delegate.engine, nav: delegate.nav, open: delegate.showWindow)
        } label: {
            Image(nsImage: MenuBarIcon.image(paused: delegate.engine.isPaused, alert: delegate.engine.sessions.contains { $0.status.needsAttention }))
                .accessibilityLabel(delegate.engine.isPaused ? "Swaypad, paused" : "Swaypad")
        }
    }
}

private struct MenuContent: View {
    let engine: any SwaypadEngine
    let nav: Navigation
    let open: (Pane) -> Void
    var body: some View {
        Text(engine.isPaused ? "Paused. Your trackpad is normal." : "Hold \(engine.activationKey.name) for \(engine.activeProfile.name) controls")
        Button(engine.isPaused ? "Turn on" : "Pause") { engine.isPaused.toggle() }
        Divider()
        let waiting = engine.sessions.filter(\.status.needsAttention)
        if !waiting.isEmpty {
            Section("Needs you") { ForEach(waiting.prefix(6)) { s in Button("\(s.project): \(s.status.title)") { engine.open(s) } } }
        }
        Button("Controls…") { open(.controls) }
        Button("Why didn’t it work?") { open(.why) }
        Button("Settings…") { open(.settings) }.keyboardShortcut(",")
        Divider()
        Button("Quit Swaypad") { NSApp.terminate(nil) }.keyboardShortcut("q")
    }
}

enum MenuBarIcon {
    /// Monochrome template of the mark. Paused drops the finger; waiting agents add a second dot.
    static func image(paused: Bool, alert: Bool) -> NSImage {
        let img = NSImage(size: .init(width: 20, height: 16), flipped: true) { _ in
            let slab = SwellShape(dx: 0, dy: 1, radius: 3.4, reach: 1.5).path(in: CGRect(x: 1.75, y: 3.25, width: 16.5, height: 11.25))
            let path = NSBezierPath(cgPath: slab.cgPath)
            NSColor.black.setStroke(); path.lineWidth = 1.5; path.stroke()
            if !paused { NSBezierPath(ovalIn: .init(x: 8, y: 4.6, width: 4, height: 4)).fill() }
            if alert { NSBezierPath(ovalIn: .init(x: 13.4, y: 10, width: 2.4, height: 2.4)).fill() }
            return true
        }
        img.isTemplate = true
        return img
    }
}
