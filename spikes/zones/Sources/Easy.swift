import AppKit
import Carbon.HIToolbox

/// The whole finger test as one floating card: one button, then two keys. It never takes focus,
/// so whatever app was in front stays there.
final class EasyTest: NSObject, NSApplicationDelegate {
    static var on = false
    private enum Step { case ready, sliding, keys, done }
    private var step = Step.ready { didSet { redraw() } }
    private let capture = Capture()
    private let card = Canvas(frame: NSRect(x: 0, y: 0, width: 440, height: 250))
    private let button = NSButton(title: "Start", target: nil, action: nil)
    private lazy var panel: NSPanel = {
        let p = NSPanel(contentRect: card.frame, styleMask: [.titled, .closable, .nonactivatingPanel, .utilityWindow], backing: .buffered, defer: false)
        p.title = "Swaypad finger test"; p.level = .floating; p.hidesOnDeactivate = false; p.isReleasedWhenClosed = false
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        p.contentView = card
        return p
    }()
    private var result: Capture.Result?
    private var firstTouch: Date?
    private var zones = Set<Zone>()
    private var keys = KeyState(), sawGlobe = false, sawPair = false, keysStarted = Date(), timer: Timer?

    func applicationDidFinishLaunching(_ n: Notification) {
        button.bezelStyle = .rounded; button.controlSize = .large; button.keyEquivalent = ""
        button.font = Style.font(17, .semibold); button.target = self; button.action = #selector(press)
        button.frame = NSRect(x: 130, y: 178, width: 180, height: 44)
        card.addSubview(button)
        card.paint = { [weak self] in self?.paint($0) }
        let st = HotKeys.register(HotKeys.emergencyID, keyCode: kVK_Escape, modifiers: controlKey | optionKey | cmdKey) { [weak self] down in if down { self?.capture.stop("emergency") } }
        capture.onUpdate = { [weak self] in self?.updated() }
        capture.onEnd = { [weak self] r in self?.ended(r) }
        panel.center(); panel.orderFrontRegardless()
        Log.line("easy test started pid=\(getpid()) emergency=\(st) appActive=\(NSApp.isActive) accessibility=\(AXIsProcessTrusted())")
    }
    func applicationWillTerminate(_ n: Notification) { capture.stop("quit"); Log.line("easy test quit") }
    func applicationShouldTerminateAfterLastWindowClosed(_ s: NSApplication) -> Bool { true }

    @objc private func press() {
        if step == .done || step == .keys { NSApp.terminate(nil); return }
        guard let front = NSWorkspace.shared.frontmostApplication else { return }
        firstTouch = nil; zones = []; step = .sliding
        capture.start(activation: "easy button", front: front, mayTakeFocus: true)
    }

    private func updated() {
        if let z = capture.model.primary?.zone { zones.insert(z); if firstTouch == nil { firstTouch = Date() } }
        if let firstTouch, Date().timeIntervalSince(firstTouch) > 9 { DispatchQueue.main.async { self.capture.stop("easy test complete") } }
        capture.panels.first?.contentView?.subviews.compactMap { $0 as? HUDView }.forEach { $0.refresh() }
    }

    private func ended(_ r: Capture.Result) {
        result = r
        Log.line("easy slide result front=\(r.front) otherApp=\(r.overOtherApp) delivered=\(r.delivered.map(\.code)) areas=\(zones.map(\.rawValue).sorted())")
        step = .keys; keysStarted = Date()
        let t = Timer(timeInterval: 1.0 / 30, repeats: true) { [weak self] _ in self?.pollKeys() }
        RunLoop.main.add(t, forMode: .common); timer = t
    }

    private func pollKeys() {
        keys.poll()
        if keys.globePoll, !sawGlobe { sawGlobe = true; Log.line("easy key globe SEEN by polling, appActive=\(NSApp.isActive)"); redraw() }
        if keys.controlOptionPoll, !sawPair { sawPair = true; Log.line("easy key control+option SEEN by polling, appActive=\(NSApp.isActive)"); redraw() }
        if (sawGlobe && sawPair) || Date().timeIntervalSince(keysStarted) > 60 {
            timer?.invalidate(); timer = nil
            Log.line("easy test finished globe=\(sawGlobe) controlOption=\(sawPair)")
            step = .done
        }
    }

    private func redraw() {
        button.title = step == .ready ? "Start" : "Close"
        button.isHidden = step == .sliding || step == .keys
        card.needsDisplay = true
    }

    private func paint(_ b: NSRect) {
        NSColor.windowBackgroundColor.setFill(); b.fill()
        func text(_ title: String, _ detail: String) {
            Style.text(title, in: NSRect(x: 28, y: 26, width: 384, height: 30), size: 20, weight: .semibold, align: .center)
            Style.text(detail, in: NSRect(x: 28, y: 64, width: 384, height: 90), size: 14, color: .secondaryLabelColor, align: .center)
        }
        switch step {
        case .ready: text("Click Start, then slide", "Lift your finger after you click. Then slide one finger along each edge of the trackpad, and across the middle. It stops by itself.\n\nThe right edge changes your volume.")
        case .sliding: text("Slide your finger", "Try every edge, then the middle.")
        case .keys:
            text(sawGlobe ? "Now hold control and option" : "Now hold the fn key", sawGlobe ? "Both at once, for a second. They are next to fn." : "It is the bottom left key. Hold it for a second.")
            Style.dot(NSPoint(x: 208, y: 196), radius: 7, on: sawGlobe); Style.dot(NSPoint(x: 232, y: 196), radius: 7, on: sawPair)
        case .done: text("Done, thank you", (result?.delivered.isEmpty == false ? "Your finger was picked up." : "Your finger was not picked up.") + " The results are saved. Go back to the chat and say done.")
        }
    }
}
