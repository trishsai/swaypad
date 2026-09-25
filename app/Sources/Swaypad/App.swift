import AppKit
import SwaypadCore
import SwiftUI

/// Plain AppKit, so that an idle Swaypad builds no SwiftUI views at all: the guide and the window
/// are built when they are first wanted and destroyed afterwards.
@main
enum SwaypadApp {
    @MainActor static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }
}

/// The menu bar item. Its menu is filled only when it is opened.
@MainActor
final class StatusMenu: NSObject, NSMenuDelegate {
    private let engine: any SwaypadEngine
    private let open: (Pane) -> Void
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private(set) var isOpen = false

    func menuWillOpen(_ menu: NSMenu) { isOpen = true }
    func menuDidClose(_ menu: NSMenu) { isOpen = false }

    init(engine: any SwaypadEngine, open: @escaping (Pane) -> Void) {
        self.engine = engine; self.open = open
        super.init()
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
        observe()
    }

    private func observe() {
        withObservationTracking {
            let paused = engine.isPaused
            let image = MenuBarIcon.image(paused: paused, alert: engine.sessions.contains { $0.status.needsAttention })
            image.accessibilityDescription = paused ? "Swaypad, paused" : "Swaypad"
            item.button?.image = image
        } onChange: { [weak self] in
            Task { @MainActor in self?.observe() }
        }
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        menu.addItem(withTitle: engine.isPaused ? "Paused. Your trackpad is normal." : "Hold \(engine.activationKey.name) for \(engine.activeProfile.name) controls", action: nil, keyEquivalent: "")
        menu.addItem(MenuItem(engine.isPaused ? "Turn on" : "Pause") { [engine] in engine.isPaused.toggle() })
        menu.addItem(.separator())
        let waiting = engine.sessions.filter(\.status.needsAttention)
        if !waiting.isEmpty {
            menu.addItem(.sectionHeader(title: "Needs you"))
            for s in waiting.prefix(6) { menu.addItem(MenuItem("\(s.project): \(s.status.title)") { [engine] in engine.open(s) }) }
            menu.addItem(.separator())
        }
        if !engine.proposals.isEmpty { menu.addItem(MenuItem("Review a suggested layout…") { [open] in open(.controls) }) }
        menu.addItem(MenuItem("Controls…") { [open] in open(.controls) })
        menu.addItem(MenuItem("Why didn’t it work?") { [open] in open(.why) })
        menu.addItem(MenuItem("Settings…", key: ",") { [open] in open(.settings) })
        menu.addItem(.separator())
        menu.addItem(MenuItem("Quit Swaypad", key: "q") { NSApp.terminate(nil) })
    }
}

private final class MenuItem: NSMenuItem {
    private let run: @MainActor () -> Void
    init(_ title: String, key: String = "", _ run: @escaping @MainActor () -> Void) {
        self.run = run
        super.init(title: title, action: #selector(chosen), keyEquivalent: key)
        target = self
    }
    required init(coder: NSCoder) { fatalError("not used") }
    @objc private func chosen() { MainActor.assumeIsolated { run() } }
}

/// The menus of an open window: without them text fields have no Copy or Paste, and ⌘W does nothing.
@MainActor
enum MainMenu {
    static func install() {
        guard NSApp.mainMenu == nil else { return }
        let bar = NSMenu()
        @discardableResult func menu(_ title: String, _ items: [(String, Selector?, String, NSEvent.ModifierFlags)]) -> NSMenu {
            let m = NSMenu(title: title)
            for (name, action, key, flags) in items {
                if name.isEmpty { m.addItem(.separator()) }
                else { m.addItem(withTitle: name, action: action, keyEquivalent: key).keyEquivalentModifierMask = flags }
            }
            bar.addItem(withTitle: title, action: nil, keyEquivalent: "").submenu = m
            return m
        }
        menu("Swaypad", [("About Swaypad", #selector(NSApplication.orderFrontStandardAboutPanel(_:)), "", []), ("", nil, "", []),
                         ("Hide Swaypad", #selector(NSApplication.hide(_:)), "h", .command),
                         ("Hide Others", #selector(NSApplication.hideOtherApplications(_:)), "h", [.command, .option]),
                         ("Show All", #selector(NSApplication.unhideAllApplications(_:)), "", []), ("", nil, "", []),
                         ("Quit Swaypad", #selector(NSApplication.terminate(_:)), "q", .command)])
        menu("File", [("Close Window", #selector(NSWindow.performClose(_:)), "w", .command)])
        menu("Edit", [("Undo", Selector(("undo:")), "z", .command), ("Redo", Selector(("redo:")), "z", [.command, .shift]), ("", nil, "", []),
                      ("Cut", #selector(NSText.cut(_:)), "x", .command), ("Copy", #selector(NSText.copy(_:)), "c", .command),
                      ("Paste", #selector(NSText.paste(_:)), "v", .command), ("Delete", #selector(NSText.delete(_:)), "", []),
                      ("Select All", #selector(NSText.selectAll(_:)), "a", .command)])
        NSApp.windowsMenu = menu("Window", [("Minimize", #selector(NSWindow.performMiniaturize(_:)), "m", .command),
                                            ("Zoom", #selector(NSWindow.performZoom(_:)), "", [])])
        NSApp.mainMenu = bar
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
