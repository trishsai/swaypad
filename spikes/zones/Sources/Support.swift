import AppKit
import AudioToolbox
import CoreAudio

/// Append-only line log. Never records characters, window titles or URLs.
enum Log {
    static var handle: FileHandle?
    static let lock = NSLock()
    static let stamp: DateFormatter = {
        let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd HH:mm:ss.SSS"; return f
    }()

    static func open(_ path: String) {
        let url = URL(fileURLWithPath: path)
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        if !FileManager.default.fileExists(atPath: path) { FileManager.default.createFile(atPath: path, contents: nil) }
        handle = FileHandle(forWritingAtPath: path)
        _ = try? handle?.seekToEnd()
    }

    static func line(_ s: String) {
        lock.lock(); defer { lock.unlock() }
        let text = Data("\(stamp.string(from: Date())) \(s)\n".utf8)
        FileHandle.standardOutput.write(text)
        handle?.write(text)
    }
}

/// Default output device volume through CoreAudio. No permission needed.
enum Volume {
    private static func address(_ selector: AudioObjectPropertySelector,
                                _ scope: AudioObjectPropertyScope = kAudioDevicePropertyScopeOutput) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
    }

    static func device() -> AudioDeviceID? {
        var a = address(kAudioHardwarePropertyDefaultOutputDevice, kAudioObjectPropertyScopeGlobal)
        var id = AudioDeviceID(0); var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        let st = AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &a, 0, nil, &size, &id)
        return st == noErr && id != 0 ? id : nil
    }

    static func get() -> Float? {
        guard let d = device() else { return nil }
        var a = address(kAudioHardwareServiceDeviceProperty_VirtualMainVolume)
        guard AudioObjectHasProperty(d, &a) else { return nil }
        var v = Float32(0); var size = UInt32(4)
        return AudioObjectGetPropertyData(d, &a, 0, nil, &size, &v) == noErr ? v : nil
    }

    @discardableResult
    static func set(_ value: Float) -> Bool {
        guard let d = device() else { return false }
        var a = address(kAudioHardwareServiceDeviceProperty_VirtualMainVolume)
        var v = Float32(min(1, max(0, value)))
        return AudioObjectSetPropertyData(d, &a, 0, nil, 4, &v) == noErr
    }

    static func muted() -> Bool? {
        guard let d = device() else { return nil }
        var a = address(kAudioDevicePropertyMute)
        guard AudioObjectHasProperty(d, &a) else { return nil }
        var v = UInt32(0); var size = UInt32(4)
        return AudioObjectGetPropertyData(d, &a, 0, nil, &size, &v) == noErr ? v != 0 : nil
    }

    @discardableResult
    static func setMuted(_ m: Bool) -> Bool {
        guard let d = device() else { return false }
        var a = address(kAudioDevicePropertyMute)
        var v: UInt32 = m ? 1 : 0
        return AudioObjectSetPropertyData(d, &a, 0, nil, 4, &v) == noErr
    }
}

/// Armed only while input is captured. If the main thread stops beating, reconnect the pointer
/// and exit: process death removes the taps, the panels and the hot keys.
final class Watchdog {
    private let queue = DispatchQueue(label: "watchdog", qos: .userInteractive)
    private var timer: DispatchSourceTimer?
    private var beat: Timer?
    private let lock = NSLock()
    private var last = DispatchTime.now()

    func arm(limit: Double = 2.0) {
        disarm()
        touch()
        let b = Timer(timeInterval: 0.25, repeats: true) { [weak self] _ in self?.touch() }
        RunLoop.main.add(b, forMode: .common); beat = b
        let t = DispatchSource.makeTimerSource(queue: queue)
        t.schedule(deadline: .now() + 0.25, repeating: 0.25)
        t.setEventHandler { [weak self] in
            guard let self else { return }
            self.lock.lock()
            let age = Double(DispatchTime.now().uptimeNanoseconds - self.last.uptimeNanoseconds) / 1e9
            self.lock.unlock()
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
        timer?.cancel(); timer = nil
        beat?.invalidate(); beat = nil
    }
}
