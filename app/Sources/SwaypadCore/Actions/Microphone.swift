import CoreAudio
import Foundation

/// Mutes the default input with public Core Audio. No permission needed: nothing is listened to.
public enum Microphone {
    private static func address(_ selector: AudioObjectPropertySelector, _ scope: AudioObjectPropertyScope) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
    }

    private static func device() -> AudioDeviceID? {
        var a = address(kAudioHardwarePropertyDefaultInputDevice, kAudioObjectPropertyScopeGlobal)
        var id = AudioDeviceID(kAudioObjectUnknown), size = UInt32(MemoryLayout<AudioDeviceID>.size)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &a, 0, nil, &size, &id) == noErr, id != kAudioObjectUnknown else { return nil }
        return id
    }

    /// Whether it is muted now, or why it can't be muted.
    static func state() -> Result<(device: AudioDeviceID, muted: Bool), LinkPolicy.Refusal> {
        guard let device = device() else { return .failure(.init(message: "No microphone was found.")) }
        var a = address(kAudioDevicePropertyMute, kAudioDevicePropertyScopeInput)
        var settable = DarwinBoolean(false), value = UInt32(0), size = UInt32(MemoryLayout<UInt32>.size)
        guard AudioObjectHasProperty(device, &a), AudioObjectIsPropertySettable(device, &a, &settable) == noErr, settable.boolValue,
              AudioObjectGetPropertyData(device, &a, 0, nil, &size, &value) == noErr else {
            return .failure(.init(message: "This microphone has no mute that Swaypad can set. Mute it in the app you’re using."))
        }
        return .success((device, value != 0))
    }

    static func toggle() -> ActionResult {
        switch state() {
        case .failure(let refusal): return .failed(refusal.message)
        case .success(let now):
            var a = address(kAudioDevicePropertyMute, kAudioDevicePropertyScopeInput)
            var value: UInt32 = now.muted ? 0 : 1
            guard AudioObjectSetPropertyData(now.device, &a, 0, nil, UInt32(MemoryLayout<UInt32>.size), &value) == noErr,
                  case .success(let after) = state(), after.muted != now.muted else { return .failed("macOS would not change the microphone’s mute.") }
            return .ok(after.muted ? mutedMessage : "Microphone on.")
        }
    }

    static let mutedMessage = "Microphone muted."
}
