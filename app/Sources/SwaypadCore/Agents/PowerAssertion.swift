import Foundation
import IOKit.pwr_mgt

@MainActor
protocol PowerHolding: AnyObject {
    /// Keeps the Mac from sleeping when idle until that time, at the latest.
    func hold(until: Date)
    func release()
}

/// A public power assertion with a timeout of its own, so no timer is needed to let it go. macOS
/// drops it when Swaypad quits. The display may still sleep, and closing the lid still sleeps the Mac.
@MainActor
final class PowerAssertion: PowerHolding {
    static let name = "Swaypad: a coding agent is working"
    private var id = IOPMAssertionID(0)
    private var until = Date.distantPast

    func hold(until: Date) {
        // Events arrive often; only a real change is worth making again.
        if id != 0 && abs(until.timeIntervalSince(self.until)) < 60 && self.until > Date() { return }
        release()
        let seconds = until.timeIntervalSinceNow
        guard seconds > 0, IOPMAssertionCreateWithDescription(kIOPMAssertionTypePreventUserIdleSystemSleep as CFString, Self.name as CFString,
              nil, nil, nil, seconds, kIOPMAssertionTimeoutActionRelease as CFString, &id) == kIOReturnSuccess else { return }
        self.until = until
    }

    func release() {
        if id != 0 { IOPMAssertionRelease(id) }
        id = 0
    }
}
