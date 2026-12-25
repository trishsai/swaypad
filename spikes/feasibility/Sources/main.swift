import AppKit
import Carbon.HIToolbox

let args = Array(CommandLine.arguments.dropFirst())
func has(_ f: String) -> Bool { args.contains(f) }
func value(_ f: String) -> String? {
    guard let i = args.firstIndex(of: f), i + 1 < args.count else { return nil }
    return args[i + 1]
}

let app = NSApplication.shared
app.setActivationPolicy(.accessory)

func pump(_ seconds: Double) {
    let end = Date().addingTimeInterval(seconds)
    repeat {
        autoreleasepool {
            if let e = app.nextEvent(matching: .any, until: min(end, Date().addingTimeInterval(0.01)), inMode: .default, dequeue: true) {
                app.sendEvent(e)
            }
        }
    } while Date() < end
}

func permissionLine() -> String {
    "permissions: AXIsProcessTrusted=\(AXIsProcessTrusted()) listen=\(CGPreflightListenEventAccess()) post=\(CGPreflightPostEventAccess()) secureInput=\(IsSecureEventInputEnabled())"
}

let defaultLog = NSHomeDirectory() + "/Library/Logs/SwaypadProbe.log"

if has("--watchdog-child") {          // used by the self test
    let w = Watchdog(); w.arm(limit: 1.0); pump(0.5)
    Thread.sleep(forTimeInterval: 8)  // hang the main thread on purpose
    exit(1)
} else if has("--panel-child") {      // used by the self test: parent kills us with SIGKILL
    app.finishLaunching()
    let panels = CapturePanels()
    panels.show(onScroll: { _ in }, onMove: { _ in }, onClick: {})
    pump(0.2)
    print(panels.panels.map { String($0.windowNumber) }.joined(separator: ",")); fflush(stdout)
    pump(3); exit(0)
} else if has("--selftest") {
    Log.open(value("--log") ?? buildDir + "/selftest.log")
    app.finishLaunching()
    exit(SelfTest(switchApps: !has("--no-switch")).run())
} else {
    Log.open(value("--log") ?? defaultLog, append: true)
    app.finishLaunching()
    Modes.run()
}
