import AppKit

/// `Swaypad --check`: the parts of capture that need no finger, run on the real Mac in a throwaway home.
///
/// The hot key events are built in-process, so this says nothing about the keyboard. Taking and
/// returning focus is only tried when nobody has touched the Mac for a minute.
@MainActor
public enum SelfCheck {
    public static func run() async -> Bool {
        let home = FileManager.default.temporaryDirectory.appendingPathComponent("swaypad-check-\(UUID().uuidString)")
        try? FileManager.default.createDirectory(at: home, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: home) }
        let paths = EnginePaths(home: home, helper: home.appendingPathComponent("swaypad-hook"))
        let defaults = UserDefaults(suiteName: home.appendingPathComponent("defaults").path)!
        defaults.set(false, forKey: "haptics")
        defaults.set(ActivationKey.hotKey.rawValue, forKey: "activationKey") // the one that can be pressed in-process
        let log = InputLog(url: home.appendingPathComponent("input.log"))
        let host = MacInputHost()
        let input = TrackpadInput(host: host, defaults: defaults, log: log)
        let engine = LiveEngine(input: input, paths: paths, defaults: defaults, tools: AgentTools(), emergencyKey: false)

        var passed = true
        func check(_ ok: Bool, _ name: String, _ detail: String = "") {
            passed = passed && ok
            print("\(ok ? "PASS" : "FAIL") \(name)\(detail.isEmpty ? "" : " (\(detail))")")
        }
        func wait(_ ms: Int) async { try? await Task.sleep(for: .milliseconds(ms)) }
        /// Swaypad's windows on screen, front to back, with everyone else's ordinary windows.
        func windows() -> [(number: Int, pid: Int, layer: Int)] {
            let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
            return list.compactMap { w in
                guard let n = w[kCGWindowNumber as String] as? Int, let p = w[kCGWindowOwnerPID as String] as? Int,
                      let l = w[kCGWindowLayer as String] as? Int else { return nil }
                return (n, p, l)
            }
        }
        let me = Int(ProcessInfo.processInfo.processIdentifier)
        let panelLayer = Int(NSWindow.Level.screenSaver.rawValue) - 1
        func panels() -> Int { windows().filter { $0.pid == me && $0.layer == panelLayer }.count }

        engine.start()
        let problem = engine.systemConflicts.first { $0.id == "input" }?.detail
        check(problem == nil && engine.activationKey == .hotKey, "hot key ⌃⌥Space registered with no permission", problem ?? "")

        let idle = CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: CGEventType(rawValue: ~0)!)
        guard idle >= 60 else {
            print("SKIP focus round trip and panel teardown: the Mac was used \(Int(idle)) s ago. Run again after a minute without touching it.")
            engine.emergencyDisable()
            return passed
        }

        // Stands in for the main window, to see that capturing does not bring it over the user's work.
        let dummy = NSWindow(contentRect: NSRect(x: 80, y: 80, width: 320, height: 200), styleMask: [.titled], backing: .buffered, defer: false)
        dummy.title = "Swaypad check"
        dummy.isReleasedWhenClosed = false
        dummy.orderFront(nil)
        await wait(200)
        let before = host.frontApp
        for way in ["release", "emergency stop"] {
            MacInputHost.sendSyntheticHotKey(down: true)
            MacInputHost.sendSyntheticHotKey(down: true) // a repeat must change nothing
            await wait(450)
            check(engine.isHeld, "\(way): hold started and survived Swaypad activating")
            check(host.hasFocus, "\(way): Swaypad active with the capture panel key", "active=\(host.isActive)")
            check(panels() == 1, "\(way): one capture panel on screen", "found \(panels())")
            check(input.focusOwner?.pid == before?.pid && engine.frontAppName == before?.name, "\(way): target is still the app that was in front")
            check(dummy.level == MacInputHost.behind, "\(way): own window kept behind the user's work")
            if way == "release" { MacInputHost.sendSyntheticHotKey(down: false) } else { engine.emergencyDisable() }
            let returned = await input.focusReturned()
            await wait(250)
            check(returned && host.frontApp?.pid == before?.pid && !host.isActive, "\(way): focus is back where it was",
                  "front=\(host.frontApp?.bundleID ?? "none")")
            check(!engine.isHeld && panels() == 0, "\(way): hold over and panel gone", "panels \(panels())")
            // Ordinary windows are listed at layer 0; a lowered one sits under all of them.
            let layer = windows().first { $0.number == dummy.windowNumber }?.layer
            check(layer == Int(MacInputHost.behind.rawValue), "\(way): own window still behind after focus returned", "layer \(layer.map(String.init) ?? "none")")
            dummy.level = .normal
        }
        check(!engine.records.contains { $0.outcome == .blocked }, "nothing was blocked")
        dummy.orderOut(nil)
        print("--- input log ---")
        print((try? String(contentsOf: log.url!, encoding: .utf8)) ?? "(empty)")
        return passed
    }
}
