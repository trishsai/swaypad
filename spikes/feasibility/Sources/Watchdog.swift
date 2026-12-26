import CoreGraphics
import Foundation

/// Armed only while input is being captured. If the main thread stops beating, reconnect the
/// cursor and exit: process death removes the tap, the panels and the hot keys.
final class Watchdog {
    private let queue = DispatchQueue(label: "watchdog", qos: .userInteractive)
    private var timer: DispatchSourceTimer?
    private var beat: Timer?
    private let lock = NSLock()
    private var last = DispatchTime.now()
    private var activity: NSObjectProtocol?

    func arm(limit: Double = 2.0) {
        disarm()
        touch()
        // Without this, App Nap may throttle the heartbeat of a background app and trip the watchdog.
        activity = ProcessInfo.processInfo.beginActivity(options: .userInitiatedAllowingIdleSystemSleep, reason: "input capture")
        let b = Timer(timeInterval: 0.25, repeats: true) { [weak self] _ in self?.touch() }
        RunLoop.main.add(b, forMode: .common); beat = b
        let t = DispatchSource.makeTimerSource(queue: queue)
        t.schedule(deadline: .now() + 0.25, repeating: 0.25)
        t.setEventHandler { [weak self] in
            guard let self else { return }
            self.lock.lock(); let age = Double(DispatchTime.now().uptimeNanoseconds - self.last.uptimeNanoseconds) / 1e9; self.lock.unlock()
            if age > limit {
                CGAssociateMouseAndMouseCursorPosition(1)
                Log.line("watchdog: main thread silent for \(String(format: "%.2f", age)) s, exiting 70")
                _exit(70)
            }
        }
        t.resume(); timer = t
    }

    private func touch() { lock.lock(); last = .now(); lock.unlock() }
    func disarm() {
        timer?.cancel(); timer = nil; beat?.invalidate(); beat = nil
        if let activity { ProcessInfo.processInfo.endActivity(activity) }
        activity = nil
    }
}
