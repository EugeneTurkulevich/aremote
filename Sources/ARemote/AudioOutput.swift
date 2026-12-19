import AudioToolbox
import CoreAudio

/// System sound output: devices, volume, mute.
enum AudioOutput {
    struct Device { let id: AudioDeviceID, name: String }

    private static let system = AudioObjectID(kAudioObjectSystemObject)

    static var current: AudioDeviceID { read(system, kAudioHardwarePropertyDefaultOutputDevice, AudioDeviceID(0)) ?? 0 }

    static func select(_ id: AudioDeviceID) { write(system, kAudioHardwarePropertyDefaultOutputDevice, id) }

    static var devices: [Device] {
        var addr = address(kAudioHardwarePropertyDevices), size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(system, &addr, 0, nil, &size) == noErr else { return [] }
        var ids = [AudioDeviceID](repeating: 0, count: Int(size) / MemoryLayout<AudioDeviceID>.size)
        guard AudioObjectGetPropertyData(system, &addr, 0, nil, &size, &ids) == noErr else { return [] }
        return ids.compactMap { id in
            var streams = address(kAudioDevicePropertyStreams, kAudioObjectPropertyScopeOutput), bytes: UInt32 = 0
            guard AudioObjectGetPropertyDataSize(id, &streams, 0, nil, &bytes) == noErr, bytes > 0,
                  read(id, kAudioDevicePropertyIsHidden, UInt32(0)) != 1 else { return nil }
            let name = read(id, kAudioObjectPropertyName, nil as Unmanaged<CFString>?) ?? nil
            return Device(id: id, name: name.map { $0.takeRetainedValue() as String } ?? tr("Untitled"))
        }
    }

    /// nil when the device has no volume control, for example many HDMI outputs.
    static var volume: Float? {
        read(current, kAudioHardwareServiceDeviceProperty_VirtualMainVolume, Float(0), kAudioDevicePropertyScopeOutput)
    }

    /// One step is a sixteenth, like the volume keys. Turning it up also ends the mute.
    static func changeVolume(by steps: Int) {
        guard let now = volume else { return }
        if steps > 0, muted == true { setMuted(false) }
        let target = min(1, max(0, ((now * 16).rounded() + Float(steps)) / 16))
        write(current, kAudioHardwareServiceDeviceProperty_VirtualMainVolume, target, kAudioDevicePropertyScopeOutput)
    }

    static var muted: Bool? {
        read(current, kAudioDevicePropertyMute, UInt32(0), kAudioDevicePropertyScopeOutput).map { $0 != 0 }
    }

    static func setMuted(_ on: Bool) {
        write(current, kAudioDevicePropertyMute, UInt32(on ? 1 : 0), kAudioDevicePropertyScopeOutput)
    }

    private static func address(_ selector: AudioObjectPropertySelector,
                                _ scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
    }

    private static func read<V>(_ object: AudioObjectID, _ selector: AudioObjectPropertySelector, _ initial: V,
                               _ scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal) -> V? {
        var addr = address(selector, scope), value = initial, size = UInt32(MemoryLayout<V>.size)
        let status = withUnsafeMutablePointer(to: &value) { AudioObjectGetPropertyData(object, &addr, 0, nil, &size, $0) }
        return status == noErr ? value : nil
    }

    private static func write<V>(_ object: AudioObjectID, _ selector: AudioObjectPropertySelector, _ value: V,
                               _ scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal) {
        var addr = address(selector, scope), value = value
        let status = withUnsafePointer(to: &value) {
            AudioObjectSetPropertyData(object, &addr, 0, nil, UInt32(MemoryLayout<V>.size), $0)
        }
        if status != noErr { NSLog("ARemote audio: set %u failed, %d", selector, status) }
    }
}
