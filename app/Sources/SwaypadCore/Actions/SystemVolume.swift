import AudioToolbox
import CoreAudio
import Foundation

public struct VolumeReading: Equatable, Sendable {
    /// 0...1 as read back from the device. nil when there is nothing to read.
    public var value: Double?
    public var isMuted: Bool
    /// Why the volume cannot be changed, when it cannot.
    public var problem: String?
    public init(value: Double?, isMuted: Bool = false, problem: String? = nil) {
        self.value = value; self.isMuted = isMuted; self.problem = problem
    }
}

@MainActor
public protocol VolumeControlling: AnyObject {
    var reading: VolumeReading { get }
    var onChange: ((VolumeReading) -> Void)? { get set }
    /// Finishes queued writes and reads the device now, so a gesture never starts or ends on a stale value.
    func refresh()
    /// Unmutes when this raises the level. Writes are coalesced to one per frame.
    func set(_ value: Double)
}

/// The default output's virtual main volume. No permission needed.
@MainActor
public final class SystemVolume: VolumeControlling {
    public private(set) var reading = VolumeReading(value: nil)
    public var onChange: ((VolumeReading) -> Void)?
    private let hardware = Hardware()

    public init() {
        hardware.changed = { [weak self] r in Task { @MainActor in self?.publish(r) } }
        refresh()
    }

    public func refresh() { publish(hardware.sync { $0.attach(); $0.drain(); return $0.read() }) }

    public func set(_ value: Double) { hardware.write(min(1, max(0, value))) }

    private func publish(_ r: VolumeReading) {
        guard r != reading else { return }
        reading = r
        onChange?(r)
    }

    /// All CoreAudio calls happen on one queue, so a slow device never stalls the main thread.
    private final class Hardware: @unchecked Sendable {
        var changed: (@Sendable (VolumeReading) -> Void)?
        private let queue = DispatchQueue(label: "swaypad.volume", qos: .userInteractive)
        private var device = AudioDeviceID(kAudioObjectUnknown)
        private var listeners: [(AudioObjectID, AudioObjectPropertyAddress, AudioObjectPropertyListenerBlock)] = []
        private var pending: Double?
        private var lastWrite = DispatchTime(uptimeNanoseconds: 0)
        private var scheduled = false
        private static let frame = DispatchTimeInterval.milliseconds(16)

        init() {
            let system = AudioObjectID(kAudioObjectSystemObject)
            listen(system, Self.address(kAudioHardwarePropertyDefaultOutputDevice, kAudioObjectPropertyScopeGlobal), keep: false) { [weak self] in
                guard let self else { return }
                self.pending = nil // a level meant for the old device must not land on the new one
                self.attach()
                self.changed?(self.read())
            }
        }

        func sync<T>(_ body: (Hardware) -> T) -> T { queue.sync { body(self) } }

        func attach() {
            var a = Self.address(kAudioHardwarePropertyDefaultOutputDevice, kAudioObjectPropertyScopeGlobal)
            var id = AudioDeviceID(kAudioObjectUnknown), size = UInt32(MemoryLayout<AudioDeviceID>.size)
            let ok = AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &a, 0, nil, &size, &id) == noErr
            let next = ok ? id : AudioDeviceID(kAudioObjectUnknown)
            guard next != device else { return }
            for (object, address, block) in listeners { var address = address; AudioObjectRemovePropertyListenerBlock(object, &address, queue, block) }
            listeners = []
            device = next
            guard device != kAudioObjectUnknown else { return }
            for selector in [kAudioHardwareServiceDeviceProperty_VirtualMainVolume, kAudioDevicePropertyMute] {
                listen(device, Self.address(selector), keep: true) { [weak self] in
                    guard let self else { return }
                    self.changed?(self.read())
                }
            }
        }

        private func listen(_ object: AudioObjectID, _ address: AudioObjectPropertyAddress, keep: Bool, _ run: @escaping () -> Void) {
            var address = address
            let block: AudioObjectPropertyListenerBlock = { _, _ in run() }
            if AudioObjectAddPropertyListenerBlock(object, &address, queue, block) == noErr, keep { listeners.append((object, address, block)) }
        }

        func read() -> VolumeReading {
            guard device != kAudioObjectUnknown else { return VolumeReading(value: nil, problem: "No sound output was found. Pick one in Sound settings.") }
            var volume = Self.address(kAudioHardwareServiceDeviceProperty_VirtualMainVolume)
            var value = Float32(0), size = UInt32(MemoryLayout<Float32>.size)
            var settable = DarwinBoolean(false)
            let readable = AudioObjectHasProperty(device, &volume) && AudioObjectGetPropertyData(device, &volume, 0, nil, &size, &value) == noErr
            let writable = readable && AudioObjectIsPropertySettable(device, &volume, &settable) == noErr && settable.boolValue
            return VolumeReading(value: writable ? Double(value) : nil, isMuted: muted(),
                                 problem: writable ? nil : "This output has no software volume. Change it on the device itself, or pick another output in Sound settings.")
        }

        private func muted() -> Bool {
            var a = Self.address(kAudioDevicePropertyMute)
            var v = UInt32(0), size = UInt32(MemoryLayout<UInt32>.size)
            return AudioObjectHasProperty(device, &a) && AudioObjectGetPropertyData(device, &a, 0, nil, &size, &v) == noErr && v != 0
        }

        func write(_ value: Double) {
            queue.async {
                self.pending = value
                guard !self.scheduled else { return }
                self.scheduled = true
                self.queue.asyncAfter(deadline: max(.now(), self.lastWrite + Self.frame)) { self.drain() }
            }
        }

        func drain() {
            scheduled = false
            guard let value = pending, device != kAudioObjectUnknown else { return }
            pending = nil
            let before = read()
            guard let old = before.value else { changed?(before); return }
            var a = Self.address(kAudioHardwareServiceDeviceProperty_VirtualMainVolume)
            var v = Float32(value)
            AudioObjectSetPropertyData(device, &a, 0, nil, UInt32(MemoryLayout<Float32>.size), &v)
            // Writing a level leaves a muted device muted, so raising has to unmute on purpose.
            if before.isMuted && value > old {
                var m = Self.address(kAudioDevicePropertyMute), off = UInt32(0)
                AudioObjectSetPropertyData(device, &m, 0, nil, UInt32(MemoryLayout<UInt32>.size), &off)
            }
            lastWrite = .now()
            changed?(read())
        }

        private static func address(_ selector: AudioObjectPropertySelector, _ scope: AudioObjectPropertyScope = kAudioDevicePropertyScopeOutput) -> AudioObjectPropertyAddress {
            AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
        }
    }
}
