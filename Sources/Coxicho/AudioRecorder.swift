import AVFoundation
import CoreAudio

/// Captures one specific microphone and converts it to 16 kHz mono Float32, the format Whisper expects.
///
/// This talks to Core Audio directly instead of using AVAudioEngine on purpose: AVAudioEngine's input node
/// always opens the system *default* input first. With a Bluetooth headset as default, that alone makes
/// macOS flip the headset into 16 kHz "call mode" and the capture stalls mid-switch. Here the device is
/// chosen up front (see `InputDevices.preferred()`), so a headset that is not being recorded is never touched.
final class AudioRecorder {
    private static let outFormat = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: 16_000, channels: 1, interleaved: false)!

    private let queue = DispatchQueue(label: "coxicho.audio", qos: .userInteractive)
    private let lock = NSLock()
    private var samples: [Float] = []

    private var deviceID: AudioDeviceID = 0
    private var procID: AudioDeviceIOProcID?
    private var converter: AVAudioConverter?

    /// Name of the microphone currently (or last) used.
    private(set) var deviceName = ""

    /// Called on the audio thread with a 0...1 loudness value.
    var onLevel: ((Float) -> Void)?

    func start() throws {
        guard let device = InputDevices.preferred() ?? InputDevices.defaultInput() else {
            throw Self.failure("Nenhum microfone disponível")
        }
        deviceID = device
        deviceName = InputDevices.name(device)

        // The device's own stream format; everything is converted from it.
        var asbd = AudioStreamBasicDescription()
        var size = UInt32(MemoryLayout<AudioStreamBasicDescription>.size)
        var address = AudioObjectPropertyAddress(mSelector: kAudioDevicePropertyStreamFormat,
                                                 mScope: kAudioObjectPropertyScopeInput,
                                                 mElement: kAudioObjectPropertyElementMain)
        guard AudioObjectGetPropertyData(device, &address, 0, nil, &size, &asbd) == noErr,
              let format = AVAudioFormat(streamDescription: &asbd),
              let converter = AVAudioConverter(from: format, to: Self.outFormat) else {
            throw Self.failure("Formato do microfone \"\(deviceName)\" não suportado")
        }
        self.converter = converter

        lock.lock(); samples.removeAll(keepingCapacity: true); lock.unlock()

        var proc: AudioDeviceIOProcID?
        let created = AudioDeviceCreateIOProcIDWithBlock(&proc, device, queue) { [weak self] _, input, _, _, _ in
            self?.handle(input, format: format)
        }
        guard created == noErr, let proc else { throw Self.failure("Não consegui abrir o microfone \"\(deviceName)\"") }
        procID = proc

        guard AudioDeviceStart(device, proc) == noErr else {
            AudioDeviceDestroyIOProcID(device, proc)
            procID = nil
            throw Self.failure("Não consegui iniciar o microfone \"\(deviceName)\"")
        }
    }

    func stop() -> [Float] {
        if let proc = procID {
            AudioDeviceStop(deviceID, proc)
            AudioDeviceDestroyIOProcID(deviceID, proc)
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

    private static func failure(_ message: String) -> NSError {
        NSError(domain: "Coxicho", code: 2, userInfo: [NSLocalizedDescriptionKey: message])
    }
}
