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
    private var restart: Task<Void, Never>?
    private var restartFailed = false
    private var isReady = false
    /// Files that arrived with the launch, opened once everything is up.
    private var files: [URL] = []

    /// A layout file double-clicked, or dropped on the app.
    func application(_ application: NSApplication, open urls: [URL]) {
        files += urls.filter(LayoutFile.accepts)
        if isReady { openFiles() }
    }

    private func openFiles() {
        guard !files.isEmpty else { return }
        let waiting = files
        files = []
        nav.isTutorialOpen = false // the review needs the window to itself
        showWindow(.controls)
        waiting.forEach { nav.openLayout($0, in: engine) }
    }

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
        if CommandLine.arguments.contains("--resume") {
            // Started by the copy before this one: say so, then wait for it to leave.
            IdleRestart.announce(trusted: AXIsProcessTrusted())
            guard let handover = IdleRestart.inherit() else { exit(0) }
            let null = open("/dev/null", O_RDWR)
            dup2(null, STDIN_FILENO); dup2(null, STDOUT_FILENO); close(null)
            engine.adopt(handover)
            nav.pane = handover.pane.flatMap(Pane.init) ?? .controls
            nav.profileID = handover.profileID
        }
        hud = HUDController(engine: engine)
        input.onPending = { [weak self] in Task { self?.hud?.prepare() } } // after the key event is done with
        status = StatusMenu(engine: engine) { [weak self] in self?.showWindow($0) }
        engine.onReviewPermission = { [weak self] in self?.nav.reviewing = $0; self?.showWindow(.agents) }
        engine.start()
        // Not over a file waiting to be reviewed; the next ordinary launch shows it.
        if files.isEmpty && !UserDefaults.standard.bool(forKey: "didFinishTutorial") {
            UserDefaults.standard.set(true, forKey: "didFinishTutorial")
            showWindow(.controls)
            nav.isTutorialOpen = true
        }
        isReady = true
        openFiles()
        // For measuring memory: `-showWindowFor 10` opens the window and closes it again.
        let seconds = UserDefaults.standard.double(forKey: "showWindowFor")
        if seconds > 0, !CommandLine.arguments.contains("--resume") {
            showWindow(.controls)
            Task {
                try? await Task.sleep(for: .seconds(seconds))
                window?.close()
            }
        }
    }

    /// Gives the pointer and keyboard back if Swaypad is quit in the middle of a hold.
    func applicationWillTerminate(_ note: Notification) { input.stop() }

    func applicationShouldHandleReopen(_ app: NSApplication, hasVisibleWindows: Bool) -> Bool { showWindow(nav.pane); return true }

    func showWindow(_ pane: Pane) {
        restart?.cancel(); restart = nil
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
        nav.review = nil
        nav.problem = nil
        let closing = window
        window = nil
        closing?.setFrameAutosaveName("") // the next window takes the name
        Task {
            closing?.contentView = nil // once AppKit is done closing it
            try? await Task.sleep(for: .seconds(1))
            Memory.release()
        }
        restartLater(closedAt: Date())
    }

    /// One sleeping task, only after the window was used. It is not a repeating timer.
    private func restartLater(closedAt: Date) {
        restart?.cancel()
        let set = UserDefaults.standard.double(forKey: "idleRestartDelay")
        let delay = set > 0 ? set : IdleRestart.delay
        restart = Task { [weak self] in
            while !Task.isCancelled {
                guard let self, !self.restartFailed else { return }
                let wait = IdleRestart.wait(closedFor: -closedAt.timeIntervalSinceNow, sinceHold: self.engine.secondsSinceHold, delay: delay)
                if wait == 0, self.isQuiet, await self.restartNow() { return }
                try? await Task.sleep(for: .seconds(max(wait, min(delay, 10))), tolerance: .seconds(2))
            }
        }
    }

    private var isQuiet: Bool {
        engine.restartsWhenIdle && engine.isIdle && window == nil && status?.isOpen == false && !nav.isTutorialOpen
            && UserDefaults.standard.bool(forKey: "didFinishTutorial")
            // An About box or a file panel the user still has open.
            && !NSApp.windows.contains { $0.isVisible && $0.level == .normal && $0.canBecomeKey }
    }

    private func restartNow() async -> Bool {
        guard let executable = Bundle.main.executableURL else { return false }
        let arguments = CommandLine.arguments.dropFirst().filter { $0 != "--resume" }
        guard let next = Successor(executable: executable, arguments: arguments + ["--resume"]) else {
            restartFailed = true
            return false
        }
        let trusted = await Task.detached { next.ready() }.value
        // No answer in five seconds, or it lost Accessibility: keep this copy, and don't try again.
        guard let trusted, trusted || !AXIsProcessTrusted() else {
            next.abandon()
            restartFailed = true
            return false
        }
        // Something may have started while the new copy was coming up.
        guard !Task.isCancelled, isQuiet, engine.secondsSinceHold > IdleRestart.readyLimit else {
            next.abandon()
            return false
        }
        input.onPending = nil
        var handover = engine.handOver()
        handover.pane = nav.pane.rawValue
        handover.profileID = nav.profileID
        _ = next.takeOver(handover)
        NSApp.terminate(nil)
        return true
    }
}
