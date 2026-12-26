import CoreAudio
import AudioToolbox
import Foundation

enum Volume {
    static func address(_ selector: AudioObjectPropertySelector,
                        _ scope: AudioObjectPropertyScope = kAudioDevicePropertyScopeOutput,
                        _ element: AudioObjectPropertyElement = kAudioObjectPropertyElementMain) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: element)
    }

    static func defaultDevice() -> AudioDeviceID? {
        var a = address(kAudioHardwarePropertyDefaultOutputDevice, kAudioObjectPropertyScopeGlobal)
        var id = AudioDeviceID(0); var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        let st = AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &a, 0, nil, &size, &id)
        return st == noErr && id != 0 ? id : nil
    }

    static func allDevices() -> [AudioDeviceID] {
        var a = address(kAudioHardwarePropertyDevices, kAudioObjectPropertyScopeGlobal)
        var size = UInt32(0)
        let sys = AudioObjectID(kAudioObjectSystemObject)
        guard AudioObjectGetPropertyDataSize(sys, &a, 0, nil, &size) == noErr else { return [] }
        var ids = [AudioDeviceID](repeating: 0, count: Int(size) / MemoryLayout<AudioDeviceID>.size)
        guard AudioObjectGetPropertyData(sys, &a, 0, nil, &size, &ids) == noErr else { return [] }
        return ids
    }

    static func hasOutput(_ d: AudioDeviceID) -> Bool {
        var a = address(kAudioDevicePropertyStreams)
        var size = UInt32(0)
        return AudioObjectGetPropertyDataSize(d, &a, 0, nil, &size) == noErr && size > 0
    }

    static func transport(_ d: AudioDeviceID) -> String {
        var a = address(kAudioDevicePropertyTransportType, kAudioObjectPropertyScopeGlobal)
        var v = UInt32(0); var size = UInt32(4)
        guard AudioObjectGetPropertyData(d, &a, 0, nil, &size, &v) == noErr else { return "?" }
        return String(bytes: [24, 16, 8, 0].map { UInt8((v >> $0) & 0xff) }, encoding: .ascii) ?? "?"
    }

    static func settable(_ d: AudioDeviceID, _ a: AudioObjectPropertyAddress) -> Bool {
        var a = a
        guard AudioObjectHasProperty(d, &a) else { return false }
        var s = DarwinBoolean(false)
        return AudioObjectIsPropertySettable(d, &a, &s) == noErr && s.boolValue
    }

    static func canSetVolume(_ d: AudioDeviceID) -> Bool {
        settable(d, address(kAudioHardwareServiceDeviceProperty_VirtualMainVolume))
    }

    static func get(_ d: AudioDeviceID) -> Float? {
        var a = address(kAudioHardwareServiceDeviceProperty_VirtualMainVolume)
        guard AudioObjectHasProperty(d, &a) else { return nil }
        var v = Float32(0); var size = UInt32(4)
        return AudioObjectGetPropertyData(d, &a, 0, nil, &size, &v) == noErr ? v : nil
    }

    @discardableResult
    static func set(_ d: AudioDeviceID, _ value: Float) -> OSStatus {
        var a = address(kAudioHardwareServiceDeviceProperty_VirtualMainVolume)
        var v = Float32(min(1, max(0, value)))
        return AudioObjectSetPropertyData(d, &a, 0, nil, 4, &v)
    }

    static func muted(_ d: AudioDeviceID) -> Bool? {
        var a = address(kAudioDevicePropertyMute)
        guard AudioObjectHasProperty(d, &a) else { return nil }
        var v = UInt32(0); var size = UInt32(4)
        return AudioObjectGetPropertyData(d, &a, 0, nil, &size, &v) == noErr ? v != 0 : nil
    }

    @discardableResult
    static func setMuted(_ d: AudioDeviceID, _ m: Bool) -> Bool {
        var a = address(kAudioDevicePropertyMute)
        guard settable(d, a) else { return false }
        var v: UInt32 = m ? 1 : 0
        return AudioObjectSetPropertyData(d, &a, 0, nil, 4, &v) == noErr
    }
}
