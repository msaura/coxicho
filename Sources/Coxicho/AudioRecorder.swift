import AVFoundation
import CoreAudio

/// Records the active microphone. When that microphone is a Bluetooth headset, the Mac's built-in mic is
/// recorded alongside as a safety net: headset mics sometimes deliver pure digital silence (the link drops
/// into a bad state, or another device grabs the headset's mic). The headset audio is used when it has sound;
/// only if it is silent does the built-in mic's audio take over, so a dictation is never lost.
final class AudioRecorder {
    private var primary: MicCapture?
    private var backup: MicCapture?
    private let levelLock = NSLock()
    private var levels: (primary: Float, backup: Float) = (0, 0)

    /// Name of the microphone whose audio was used (valid after `stop()`).
    private(set) var deviceName = ""

    /// Called on an audio thread with a 0...1 loudness value.
    var onLevel: ((Float) -> Void)?

    func start() throws {
        guard let device = InputDevices.preferred() ?? InputDevices.defaultInput() else {
            throw MicCapture.failure("Nenhum microfone disponível")
        }
        levels = (0, 0)
        let main = MicCapture(device: device)
        main.onLevel = { [weak self] level in self?.report(primary: level) }
        try main.start()
        primary = main
        deviceName = main.name

        if InputDevices.isBluetooth(device), let builtIn = InputDevices.builtInInput() {
            let extra = MicCapture(device: builtIn)
            extra.onLevel = { [weak self] level in self?.report(backup: level) }
            if (try? extra.start()) != nil { backup = extra }
        }
    }

    func stop() -> [Float] {
        let main = primary?.stop() ?? []
        let extra = backup?.stop()
        let mainName = primary?.name ?? ""
        let extraName = backup?.name ?? ""
        primary = nil
        backup = nil

        deviceName = mainName
        if let extra, AudioStats(main).isSilent, !AudioStats(extra).isSilent {
            deviceName = "\(extraName) (o microfone \"\(mainName)\" veio mudo)"
            return extra
        }
        return main
    }

    private func report(primary level: Float) {
        levelLock.lock(); levels.primary = level; let value = max(levels.primary, levels.backup); levelLock.unlock()
        onLevel?(value)
    }

    private func report(backup level: Float) {
        levelLock.lock(); levels.backup = level; let value = max(levels.primary, levels.backup); levelLock.unlock()
        onLevel?(value)
    }
}

/// Captures one specific microphone and converts it to 16 kHz mono Float32, the format Whisper expects.
///
/// This talks to Core Audio directly instead of using AVAudioEngine on purpose: AVAudioEngine's input node
/// always opens the system *default* input first. With a Bluetooth headset as default, that alone makes
/// macOS flip the headset into 16 kHz "call mode" and the capture stalls mid-switch. Here the device is
/// chosen up front, so a headset that is not being recorded is never touched.
final class MicCapture {
    private static let outFormat = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: 16_000, channels: 1, interleaved: false)!

    let device: AudioDeviceID
    let name: String

    private let queue = DispatchQueue(label: "coxicho.audio", qos: .userInteractive)
    private let lock = NSLock()
    private var samples: [Float] = []
    private var procID: AudioDeviceIOProcID?
    private var converter: AVAudioConverter?

    /// Called on the audio thread with a 0...1 loudness value.
    var onLevel: ((Float) -> Void)?

    init(device: AudioDeviceID) {
        self.device = device
        self.name = InputDevices.name(device)
    }

    func start() throws {
        // The device's own stream format; everything is converted from it.
        var asbd = AudioStreamBasicDescription()
        var size = UInt32(MemoryLayout<AudioStreamBasicDescription>.size)
        var address = AudioObjectPropertyAddress(mSelector: kAudioDevicePropertyStreamFormat,
                                                 mScope: kAudioObjectPropertyScopeInput,
                                                 mElement: kAudioObjectPropertyElementMain)
        guard AudioObjectGetPropertyData(device, &address, 0, nil, &size, &asbd) == noErr,
              let format = AVAudioFormat(streamDescription: &asbd),
              let converter = AVAudioConverter(from: format, to: Self.outFormat) else {
            throw Self.failure("Formato do microfone \"\(name)\" não suportado")
        }
        self.converter = converter

        lock.lock(); samples.removeAll(keepingCapacity: true); lock.unlock()

        var proc: AudioDeviceIOProcID?
        let created = AudioDeviceCreateIOProcIDWithBlock(&proc, device, queue) { [weak self] _, input, _, _, _ in
            self?.handle(input, format: format)
        }
        guard created == noErr, let proc else { throw Self.failure("Não consegui abrir o microfone \"\(name)\"") }
        procID = proc

        guard AudioDeviceStart(device, proc) == noErr else {
            AudioDeviceDestroyIOProcID(device, proc)
            procID = nil
            throw Self.failure("Não consegui iniciar o microfone \"\(name)\"")
        }
    }

    func stop() -> [Float] {
        if let proc = procID {
            AudioDeviceStop(device, proc)
            AudioDeviceDestroyIOProcID(device, proc)
            procID = nil
        }
        // Let any callback that was already running finish before reading the samples.
        queue.sync {}
        lock.lock(); defer { lock.unlock() }
        return samples
    }

    // MARK: Buffers

    private func handle(_ list: UnsafePointer<AudioBufferList>, format: AVAudioFormat) {
        guard let converter,
              let buffer = AVAudioPCMBuffer(pcmFormat: format, bufferListNoCopy: list, deallocator: nil),
              buffer.frameLength > 0 else { return }

        let out = Self.outFormat
        let ratio = out.sampleRate / format.sampleRate
        let capacity = AVAudioFrameCount(Double(buffer.frameLength) * ratio) + 16
        guard let converted = AVAudioPCMBuffer(pcmFormat: out, frameCapacity: capacity) else { return }

        var consumed = false
        var error: NSError?
        converter.convert(to: converted, error: &error) { _, status in
            if consumed { status.pointee = .noDataNow; return nil }
            consumed = true
            status.pointee = .haveData
            return buffer
        }
        guard error == nil, let channel = converted.floatChannelData?[0], converted.frameLength > 0 else { return }
        let chunk = Array(UnsafeBufferPointer(start: channel, count: Int(converted.frameLength)))

        lock.lock(); samples.append(contentsOf: chunk); lock.unlock()

        let rms = (chunk.reduce(0) { $0 + $1 * $1 } / Float(chunk.count)).squareRoot()
        onLevel?(min(1, rms * 8))
    }

    static func failure(_ message: String) -> NSError {
        NSError(domain: "Coxicho", code: 2, userInfo: [NSLocalizedDescriptionKey: message])
    }
}
