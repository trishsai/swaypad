import AudioToolbox
import CoreAudio
import XCTest
@testable import SwaypadCore

/// Uses the real output, muted throughout, and puts level and mute back.
@MainActor
final class VolumeTests: XCTestCase {
    private func address(_ selector: AudioObjectPropertySelector, _ scope: AudioObjectPropertyScope = kAudioDevicePropertyScopeOutput) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
    }
    private func device() -> AudioDeviceID {
        var a = address(kAudioHardwarePropertyDefaultOutputDevice, kAudioObjectPropertyScopeGlobal)
        var id = AudioDeviceID(0), size = UInt32(4)
        AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &a, 0, nil, &size, &id)
        return id
    }
    private func setMute(_ on: Bool) {
        var a = address(kAudioDevicePropertyMute), v: UInt32 = on ? 1 : 0
        AudioObjectSetPropertyData(device(), &a, 0, nil, 4, &v)
    }
    private func setLevel(_ level: Float32) {
        var a = address(kAudioHardwareServiceDeviceProperty_VirtualMainVolume), v = level
        AudioObjectSetPropertyData(device(), &a, 0, nil, 4, &v)
    }

    func testReadsBackWhatItWritesAndUnmutesOnlyWhenRaising() async throws {
        let volume = SystemVolume()
        let before = volume.reading
        let level = try XCTUnwrapOrSkip(before.value, "this output has no software volume")
        defer { setLevel(Float32(level)); setMute(before.isMuted) }

        setMute(true)
        setLevel(0.5)
        volume.refresh()
        try XCTSkipUnless(volume.reading.isMuted, "this output cannot be muted, so it is not swept")

        // Lowering keeps mute on.
        for target in [0.4, 0.25, 0.0] {
            volume.set(target)
            volume.refresh()
            XCTAssertEqual(volume.reading.value ?? -1, target, accuracy: 0.03)
            XCTAssertTrue(volume.reading.isMuted)
        }
        // Raising unmutes on purpose. Kept at one percent so it is as good as silent.
        volume.set(0.01)
        volume.refresh()
        XCTAssertFalse(volume.reading.isMuted)
        XCTAssertGreaterThan(volume.reading.value ?? 0, 0)
        setMute(true)

        // A burst of writes ends on the last one.
        var heard: [VolumeReading] = []
        volume.onChange = { heard.append($0) }
        volume.set(0)
        volume.refresh()
        for i in 0..<40 { volume.set(0.01 - Double(i) * 0.00025) }
        try await Task.sleep(for: .milliseconds(150))
        volume.refresh()
        XCTAssertLessThanOrEqual(volume.reading.value ?? 1, 0.02)

        // A change made elsewhere is noticed.
        setMute(true)
        setLevel(0.3)
        try await Task.sleep(for: .milliseconds(300))
        XCTAssertEqual(volume.reading.value ?? -1, 0.3, accuracy: 0.03)
        XCTAssertFalse(heard.isEmpty)
    }

    private func XCTUnwrapOrSkip<T>(_ value: T?, _ reason: String) throws -> T {
        guard let value else { throw XCTSkip(reason) }
        return value
    }
}
