import AppKit
import SwaypadCore
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private let input = TrackpadInput()
    lazy var engine = LiveEngine(input: input)
    let nav = Navigation()
    private var hud: HUDController?
    private var status: StatusMenu?
    private var window: NSWindow?

    func applicationDidFinishLaunching(_ note: Notification) {
        if let i = CommandLine.arguments.firstIndex(of: "--render"), CommandLine.arguments.count > i + 1 {
            let dir = URL(fileURLWithPath: CommandLine.arguments[i + 1])
            Snapshots.write(to: dir); Snapshots.icon(to: dir.appendingPathComponent("icon.png")); NSApp.terminate(nil); return
        }
        NSApp.setActivationPolicy(.accessory)
        if CommandLine.arguments.contains("--check") {
            Task { exit(await SelfCheck.run() ? 0 : 1) }
            return
        }
        hud = HUDController(engine: engine)
        input.onPending = { [weak self] in Task { self?.hud?.prepare() } } // after the key event is done with
        status = StatusMenu(engine: engine) { [weak self] in self?.showWindow($0) }
        engine.onReviewPermission = { [weak self] in self?.nav.reviewing = $0; self?.showWindow(.agents) }
        engine.start()
        if !UserDefaults.standard.bool(forKey: "didFinishTutorial") {
            UserDefaults.standard.set(true, forKey: "didFinishTutorial")
            showWindow(.controls)
            nav.isTutorialOpen = true
        }
    }

    /// Gives the pointer and keyboard back if Swaypad is quit in the middle of a hold.
    func applicationWillTerminate(_ note: Notification) { input.stop() }

    func applicationShouldHandleReopen(_ app: NSApplication, hasVisibleWindows: Bool) -> Bool { showWindow(nav.pane); return true }

    func showWindow(_ pane: Pane) {
        nav.pane = pane
        MainMenu.install()
        engine.isInterfaceVisible = true
        if window == nil {
            let w = NSWindow(contentRect: .init(x: 0, y: 0, width: 1040, height: 700), styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView], backing: .buffered, defer: false)
            w.title = "Swaypad"; w.titlebarAppearsTransparent = true; w.isReleasedWhenClosed = false; w.toolbarStyle = .unified
            w.contentView = NSHostingView(rootView: MainWindow(engine: engine, nav: nav))
            w.center(); w.setFrameAutosaveName("main"); w.delegate = self // where it was last left, if it was
            window = w
        }
        // A normal Dock app while its window is open, a menu bar app the rest of the time.
        NSApp.setActivationPolicy(.regular)
        window?.level = .normal // a hold over another app leaves it lowered
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate()
    }

    /// A closed window is destroyed, with its views, layers and images. The next one is new.
    func windowWillClose(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        engine.isInterfaceVisible = false
        nav.reviewing = nil
        let closing = window
        window = nil
        closing?.setFrameAutosaveName("") // the next window takes the name
        Task {
            closing?.contentView = nil // once AppKit is done closing it
            try? await Task.sleep(for: .seconds(1))
            Memory.release()
        }
    }
}
