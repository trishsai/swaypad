import AppKit
import Carbon.HIToolbox

/// What can be checked without a finger. Restores volume and mute. "synthetic" means the test
/// built the input itself, which says nothing about the hardware.
final class SelfTest {
    let controller: AppController
    private var failures = 0, total = 0

    init(_ controller: AppController) { self.controller = controller }

    private func check(_ name: String, _ ok: Bool, _ detail: String = "") {
        total += 1; if !ok { failures += 1 }
        Log.line("\(ok ? "PASS" : "FAIL") \(name)\(detail.isEmpty ? "" : " — \(detail)")")
    }

    /// Dispatches AppKit events too; without that NSApp.isActive and key window state go stale.
    private func pump(_ seconds: Double) {
        let end = Date().addingTimeInterval(seconds)
        repeat {
            autoreleasepool {
                if let e = NSApp.nextEvent(matching: .any, until: min(end, Date().addingTimeInterval(0.01)),
                                           inMode: .default, dequeue: true) { NSApp.sendEvent(e) }
            }
        } while Date() < end
    }

    private let device = NSSize(width: 368, height: 234)
    private func t(_ id: Int, _ x: CGFloat, _ y: CGFloat, _ phase: NSTouch.Phase = .moved, resting: Bool = false) -> TouchSample {
        TouchSample(id: id, pos: CGPoint(x: x, y: y), phase: phase, resting: resting, device: device)
    }

    func run() {
        Log.line("selftest start accessibility=\(AXIsProcessTrusted())")
        zones()
        volume()
        keys()
        watchdog()
        if has("--activation") { activation() }
        if has("--capture") { captureRun() } else { Log.line("capture checks skipped (pass --capture)") }
        Log.line("RESULT \(total - failures) of \(total) passed")
        controller.capture.stop("selftest end")
        exit(failures == 0 ? 0 : 1)
    }

    private func zones() {
        let cases: [(CGFloat, CGFloat, Zone)] = [
            (0.05, 0.5, .left), (0.95, 0.5, .right), (0.5, 0.95, .top), (0.5, 0.05, .bottom), (0.5, 0.5, .centre),
            (0.179, 0.5, .left), (0.181, 0.5, .centre), (0.819, 0.5, .centre), (0.821, 0.5, .right),
            (0.02, 0.10, .left), (0.10, 0.02, .bottom), (0.98, 0.90, .right), (0.90, 0.98, .top), (0, 0, .left), (1, 1, .right)]
        let wrong = cases.filter { Zone.at(CGPoint(x: $0.0, y: $0.1)) != $0.2 }
        check("zone classification, \(cases.count) points (synthetic)", wrong.isEmpty, "\(wrong)")

        let m = TouchModel()
        m.apply([t(1, 0.9, 0.5, .began)])
        m.apply([t(1, 0.5, 0.5)])
        check("area stays where the finger landed (synthetic)", m.primary?.zone == .right)
        m.apply([t(1, 0.5, 0.5), t(2, 0.05, 0.5, .began)])
        check("a second finger does not take over (synthetic)", m.primary?.id == 1)
        m.apply([t(1, 0.5, 0.5, .ended), t(2, 0.05, 0.5)])
        check("next finger is selected after the first lifts (synthetic)", m.primary?.zone == .left)
        m.apply([t(2, 0.05, 0.5, .ended)])
        check("lift clears the selection (synthetic)", m.primary == nil && m.fingers.isEmpty)
        m.apply([t(3, 0.5, 0.05, .began, resting: true)])
        check("a resting finger is not selected (synthetic)", m.primary == nil && m.fingers.count == 1)
        m.apply([t(4, 0.5, 0.95, .began)])
        check("a finger missing from the snapshot is dropped (synthetic)", m.fingers[3] == nil && m.primary?.zone == .top)
    }

    /// Keeps the output silent: level 0 and muted, then a short raise to about 10%.
    private func volume() {
        guard let before = Volume.get(), let wasMuted = Volume.muted() else {
            check("output has software volume and mute", false); return
        }
        Log.line("volume before test: \(before) muted=\(wasMuted)")
        defer {
            Volume.set(before); Volume.setMuted(wasMuted)
            let after = Volume.get() ?? -1
            check("volume and mute restored", abs(after - before) < 0.011 && Volume.muted() == wasMuted,
                  "volume=\(after) muted=\(String(describing: Volume.muted()))")
        }
        Volume.setMuted(true); Volume.set(0)
        let m = TouchModel(), strip = RightStripVolume()
        var reported: Float?
        strip.onChange = { reported = $0 }
        for y in stride(from: CGFloat(0.40), through: 0.481, by: 0.01) { strip.feed(m, m.apply([t(1, 0.95, y)])) }
        check("right strip raises the real volume (synthetic finger)", (reported ?? 0) > 0.03, "read back \(reported ?? -1)")
        check("raising unmutes on purpose", Volume.muted() == false)
        Volume.setMuted(true)
        let leftModel = TouchModel(), other = RightStripVolume()
        let level = Volume.get() ?? -1
        for y in stride(from: CGFloat(0.3), through: 0.7, by: 0.05) { other.feed(leftModel, leftModel.apply([t(9, 0.05, y)])) }
        check("left strip leaves volume alone (synthetic finger)", Volume.get() == level)
    }

    private func keys() {
        check("activation hot key registered", controller.diagnostics.hotKeyStatus == noErr, "\(controller.diagnostics.hotKeyStatus)")
        controller.overSwitch.state = .off
        HotKeys.sendSynthetic(HotKeys.activationID, pressed: true)
        pump(0.1)
        check("hot key press reaches the handler (synthetic event)", controller.keys.hotKey)
        HotKeys.sendSynthetic(HotKeys.activationID, pressed: false)
        pump(0.1)
        check("hot key release reaches the handler (synthetic event)", !controller.keys.hotKey)
        controller.diagnostics.refresh()
        Log.line("facts: \(controller.diagnostics.summary)")
        Log.line("poll with nothing held: globe=\(controller.keys.globePoll) controlOption=\(controller.keys.controlOptionPoll) rightOption=\(controller.keys.rightOptionPoll)")
    }

    private func watchdog() {
        let child = Process()
        child.executableURL = Bundle.main.executableURL
        child.arguments = ["--watchdog-child", "--log", NSTemporaryDirectory() + "swaypad-watchdog.log"]
        child.standardOutput = FileHandle.nullDevice
        let start = Date()
        do { try child.run() } catch { check("watchdog child started", false, "\(error)"); return }
        child.waitUntilExit()
        check("watchdog ends a hung main thread", child.terminationStatus == 70,
              "status=\(child.terminationStatus) after \(String(format: "%.1f", Date().timeIntervalSince(start))) s")
    }

    /// The whole key path with the switch on, using only the panel that does not take focus:
    /// each hold here ends long before the next stage could start.
    private func activation() {
        let c = controller.capture
        guard let front = NSWorkspace.shared.frontmostApplication, front.processIdentifier != getpid() else {
            check("another app is in front", false, "run with open -g"); return
        }
        controller.overSwitch.state = .on
        HotKeys.sendSynthetic(HotKeys.activationID, pressed: true)
        pump(0.4)
        check("hot key with the switch on starts capture (synthetic key)", c.running && !c.panels.isEmpty)
        HotKeys.sendSynthetic(HotKeys.activationID, pressed: false)
        pump(0.4)
        check("hot key release ends capture (synthetic key)", !c.running && c.panels.isEmpty)
        HotKeys.sendSynthetic(HotKeys.activationID, pressed: true)
        pump(0.3)
        HotKeys.sendSynthetic(HotKeys.emergencyID, pressed: true)
        pump(0.3)
        check("emergency stop ends capture and switches the test off (synthetic key)",
              !c.running && controller.overSwitch.state == .off)
        HotKeys.sendSynthetic(HotKeys.activationID, pressed: false)
        pump(0.2)
        controller.tryWithoutKey()
        pump(4.4)
        check("'Try without a key' starts capture with no key", c.running)
        c.stop("selftest")
        pump(0.3)
        check("capture stopped, pointer reconnected", !c.running && CGAssociateMouseAndMouseCursorPosition(1) == .success)
        controller.overSwitch.state = .off
    }

    /// Puts the capture panel up for a few seconds and walks the three stages. Briefly takes focus.
    private func captureRun() {
        guard let front = NSWorkspace.shared.frontmostApplication, front.processIdentifier != getpid() else {
            check("another app is in front", false, "run with open -g"); return
        }
        let c = controller.capture
        c.start(activation: "selftest", front: front, mayTakeFocus: false)
        pump(0.4)
        let panel = c.panels.first
        let mouse = NSEvent.mouseLocation
        let hit = NSWindow.windowNumber(at: mouse, belowWindowWithWindowNumber: 0)
        check("panel is the window under the pointer", hit == panel?.windowNumber, "hit=\(hit) panel=\(panel?.windowNumber ?? -1)")
        check("stage a: panel up, not key, app not active", panel?.isVisible == true && panel?.isKeyWindow == false && !NSApp.isActive)
        check("stage a: front app unchanged", NSWorkspace.shared.frontmostApplication?.processIdentifier == front.processIdentifier)
        c.advance()
        pump(0.5)
        check("stage b: panel is key", panel?.isKeyWindow == true)
        check("stage b: front app unchanged", NSWorkspace.shared.frontmostApplication?.processIdentifier == front.processIdentifier)
        Log.line("MEASURED stage b: NSApp.isActive=\(NSApp.isActive)")
        c.advance()
        pump(0.6)
        Log.line("MEASURED stage c: appActive=\(NSApp.isActive) front=\(NSWorkspace.shared.frontmostApplication?.bundleIdentifier ?? "none") panelKey=\(panel?.isKeyWindow ?? false)")
        c.stop("selftest")
        pump(0.8)
        check("panels removed", panel?.isVisible == false)
        check("own window did not keep the keyboard", !controller.window.isKeyWindow || !NSApp.isActive,
              "windowKey=\(controller.window.isKeyWindow) appActive=\(NSApp.isActive) front=\(NSWorkspace.shared.frontmostApplication?.bundleIdentifier ?? "none")")
        pump(0.8)
        // A second hold that stops at stage b, the case where nothing was activated on purpose.
        c.start(activation: "selftest b only", front: front, mayTakeFocus: false)
        pump(0.3)
        c.advance()
        pump(0.4)
        c.stop("selftest")
        pump(0.8)
        check("after stage b only: keyboard is back with the front app",
              !(NSApp.isActive && controller.window.isKeyWindow) && NSWorkspace.shared.frontmostApplication?.processIdentifier == front.processIdentifier,
              "windowKey=\(controller.window.isKeyWindow) appActive=\(NSApp.isActive)")
        check("front app restored", NSWorkspace.shared.frontmostApplication?.processIdentifier == front.processIdentifier,
              "front=\(NSWorkspace.shared.frontmostApplication?.bundleIdentifier ?? "none")")
        check("pointer reconnect call ok", CGAssociateMouseAndMouseCursorPosition(1) == .success)
    }
}
