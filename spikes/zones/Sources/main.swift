import AppKit

let args = Array(CommandLine.arguments.dropFirst())
func has(_ f: String) -> Bool { args.contains(f) }
func value(_ f: String) -> String? {
    guard let i = args.firstIndex(of: f), i + 1 < args.count else { return nil }
    return args[i + 1]
}

let app = NSApplication.shared
app.setActivationPolicy(.regular)

Log.open(value("--log") ?? NSHomeDirectory() + "/Library/Logs/SwaypadTest.log")

if has("--watchdog-child") {          // used by the self test: hang the main thread on purpose
    let w = Watchdog(); w.arm(limit: 1.0)
    RunLoop.main.run(until: Date().addingTimeInterval(0.5))
    Thread.sleep(forTimeInterval: 8)
    exit(1)
}

// A second copy would fight over the hot keys: show the running one instead.
if !has("--selftest"), !has("--shot"),
   let other = NSRunningApplication.runningApplications(withBundleIdentifier: "app.swaypad.test")
    .first(where: { $0.processIdentifier != getpid() }) {
    Log.line("already running as pid \(other.processIdentifier); showing it")
    other.activate()
    exit(0)
}

EasyTest.on = has("--easy")
let controller = AppController(), easy = EasyTest()
if EasyTest.on { app.setActivationPolicy(.accessory); app.delegate = easy } else { app.delegate = controller }

var signalSources: [DispatchSourceSignal] = []
for sig in [SIGTERM, SIGINT, SIGHUP] {
    signal(sig, SIG_IGN)
    let s = DispatchSource.makeSignalSource(signal: sig, queue: .main)
    s.setEventHandler { NSApp.terminate(nil) }
    s.resume(); signalSources.append(s)
}

if let path = value("--shot") {
    DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
        controller.demo = true       // draw the window as active even when launched in the background
        controller.redraw()
        if has("--demo") { controller.showDemo() }
        let base = (path as NSString).deletingPathExtension
        writePNG(controller.window.contentView!, path)
        if has("--demo") { writePNG(controller.demoHUD(), base + "-hud.png") }
        NSApp.terminate(nil)
    }
} else if has("--selftest") {
    // A run loop timer, not the main queue: the test pumps the run loop, and main queue
    // callbacks cannot run while we are inside one.
    Timer.scheduledTimer(withTimeInterval: 1.0, repeats: false) { _ in SelfTest(controller).run() }
}

app.run()
