import CoreAudio

/// Looks at the audio devices so dictation can avoid Bluetooth headsets' microphones.
///
/// Opening a Bluetooth headset's mic makes macOS drop the headset into 16 kHz "call mode" (and mute or
/// degrade what you hear), and the capture often stalls during the switch. By default Coxicho therefore
/// records from the Mac's own microphone whenever the system default input is a Bluetooth device.
///
/// `defaults write com.marcossaura.coxicho micMode -string auto`    built-in mic when the default is Bluetooth (default)
/// `defaults write com.marcossaura.coxicho micMode -string system`  always the system default input
/// `defaults write com.marcossaura.coxicho micMode -string "Name"`  the input whose name contains "Name"
enum InputDevices {
    private static func address(_ selector: AudioObjectPropertySelector,
                                scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
    }

    static func defaultInput() -> AudioDeviceID? {
        var id = AudioDeviceID(0)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        var a = address(kAudioHardwarePropertyDefaultInputDevice)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &a, 0, nil, &size, &id) == noErr, id != 0 else { return nil }
        return id
    }

    static func defaultOutput() -> AudioDeviceID? {
        var id = AudioDeviceID(0)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        var a = address(kAudioHardwarePropertyDefaultOutputDevice)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &a, 0, nil, &size, &id) == noErr, id != 0 else { return nil }
        return id
    }

    /// Current sample rate in Hz. A Bluetooth headset reports 16000/24000 while in "call mode".
    static func sampleRate(_ id: AudioDeviceID) -> Double? {
        var rate = Float64(0)
        var size = UInt32(MemoryLayout<Float64>.size)
        var a = address(kAudioDevicePropertyNominalSampleRate)
        guard AudioObjectGetPropertyData(id, &a, 0, nil, &size, &rate) == noErr else { return nil }
        return rate
    }

    static func all() -> [AudioDeviceID] {
        var a = address(kAudioHardwarePropertyDevices)
        var size: UInt32 = 0
        let system = AudioObjectID(kAudioObjectSystemObject)
        guard AudioObjectGetPropertyDataSize(system, &a, 0, nil, &size) == noErr, size > 0 else { return [] }
        var ids = [AudioDeviceID](repeating: 0, count: Int(size) / MemoryLayout<AudioDeviceID>.size)
        guard AudioObjectGetPropertyData(system, &a, 0, nil, &size, &ids) == noErr else { return [] }
        return ids
    }

    static func name(_ id: AudioDeviceID) -> String {
        var cf: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        var a = address(kAudioObjectPropertyName)
        guard AudioObjectGetPropertyData(id, &a, 0, nil, &size, &cf) == noErr, let cf else { return "?" }
        return cf.takeRetainedValue() as String
    }

    static func transport(_ id: AudioDeviceID) -> UInt32? {
        var value: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        var a = address(kAudioDevicePropertyTransportType)
        guard AudioObjectGetPropertyData(id, &a, 0, nil, &size, &value) == noErr else { return nil }
        return value
    }

    static func inputChannels(_ id: AudioDeviceID) -> Int {
        var a = address(kAudioDevicePropertyStreamConfiguration, scope: kAudioObjectPropertyScopeInput)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(id, &a, 0, nil, &size) == noErr, size > 0 else { return 0 }
        let raw = UnsafeMutableRawPointer.allocate(byteCount: Int(size), alignment: MemoryLayout<AudioBufferList>.alignment)
        defer { raw.deallocate() }
        guard AudioObjectGetPropertyData(id, &a, 0, nil, &size, raw) == noErr else { return 0 }
        let list = UnsafeMutableAudioBufferListPointer(raw.assumingMemoryBound(to: AudioBufferList.self))
        return list.reduce(0) { $0 + Int($1.mNumberChannels) }
    }

    static func isBluetooth(_ id: AudioDeviceID) -> Bool {
        let t = transport(id)
        return t == kAudioDeviceTransportTypeBluetooth || t == kAudioDeviceTransportTypeBluetoothLE
    }

    static func builtInInput() -> AudioDeviceID? {
        all().first { inputChannels($0) > 0 && transport($0) == kAudioDeviceTransportTypeBuiltIn }
    }

    /// The device to record from, or nil to leave the system default untouched.
    static func preferred() -> AudioDeviceID? {
        let mode = UserDefaults.standard.string(forKey: "micMode") ?? "auto"
        switch mode.lowercased() {
        case "system":
            return nil
        case "auto":
            guard let current = defaultInput(), isBluetooth(current) else { return nil }
            return builtInInput()
        default:
            return all().first { inputChannels($0) > 0 && name($0).localizedCaseInsensitiveContains(mode) }
        }
    }
}
