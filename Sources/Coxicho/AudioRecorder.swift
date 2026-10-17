import AVFoundation

/// Captures the microphone and converts it to 16 kHz mono Float32, the format Whisper expects.
///
/// The input device can change at any time (Bluetooth headsets switch to 16 kHz mono "call mode" the
/// moment the mic opens, USB mics come and go). So nothing about the hardware format is assumed:
/// a fresh engine is built for every recording, conversion follows each buffer's real format, and if
/// macOS reconfigures the audio route mid-recording the capture restarts without losing what it has.
final class AudioRecorder {
    private static let outFormat = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: 16_000, channels: 1, interleaved: false)!

    private var engine: AVAudioEngine?
    private var configObserver: NSObjectProtocol?
    private var recording = false
    private let lock = NSLock()
    private var samples: [Float] = []

    // Only touched on the audio thread.
    private var converter: AVAudioConverter?
    private var converterInput: AVAudioFormat?

    /// Called on the audio thread with a 0...1 loudness value.
    var onLevel: ((Float) -> Void)?

    func start() throws {
        lock.lock(); samples.removeAll(keepingCapacity: true); lock.unlock()
        recording = true
        do { try launchEngine() } catch { recording = false; throw error }
    }

    func stop() -> [Float] {
        recording = false
        teardownEngine()
        lock.lock(); defer { lock.unlock() }
        return samples
    }

    // MARK: Engine

    private func launchEngine() throws {
        converter = nil
        converterInput = nil

        let engine = AVAudioEngine()
        // Must be set before the input node's format is read: avoids Bluetooth headset mics by default.
        if let device = InputDevices.preferred() {
            try? engine.inputNode.auAudioUnit.setDeviceID(device)
        }
        // format: nil = use whatever the input node delivers right now.
        engine.inputNode.installTap(onBus: 0, bufferSize: 1024, format: nil) { [weak self] buffer, _ in
            self?.handle(buffer)
        }
        configObserver = NotificationCenter.default.addObserver(
            forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main
        ) { [weak self] _ in self?.routeChanged() }

        self.engine = engine
        engine.prepare()
        try engine.start()
    }

    private func teardownEngine() {
        if let configObserver { NotificationCenter.default.removeObserver(configObserver) }
        configObserver = nil
        engine?.inputNode.removeTap(onBus: 0)
        engine?.stop()
        engine = nil
    }

    /// macOS changed the audio route under us (headset connected, profile switched…): rebuild and go on.
    private func routeChanged() {
        guard recording else { return }
        teardownEngine()
        try? launchEngine()
    }

    // MARK: Buffers

    private func handle(_ buffer: AVAudioPCMBuffer) {
        let out = Self.outFormat
        if converter == nil || converterInput != buffer.format {
            converter = AVAudioConverter(from: buffer.format, to: out)
            converterInput = buffer.format
        }
        guard let converter else { return }

        let ratio = out.sampleRate / buffer.format.sampleRate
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
}
