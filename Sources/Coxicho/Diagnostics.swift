import AVFoundation

/// What came out of one recording, and the safety checks that depend on it.
struct AudioStats {
    let seconds: Double
    let peak: Float
    let rms: Float

    init(_ audio: [Float]) {
        seconds = Double(audio.count) / 16_000
        peak = audio.reduce(0) { max($0, abs($1)) }
        rms = audio.isEmpty ? 0 : (audio.reduce(0) { $0 + $1 * $1 } / Float(audio.count)).squareRoot()
    }

    /// Effectively no sound reached the app (muted or wrong input, headset still switching modes…).
    /// Sending that to Whisper makes it invent text, typically "you".
    var isSilent: Bool { peak < 0.004 }
}

/// Keeps a small local record of each dictation so "it types the wrong thing" can be diagnosed:
/// `~/Library/Application Support/Coxicho/dictations.log` (one line each) and `last-recording.wav`
/// (only the most recent audio, overwritten every time). Nothing leaves the Mac.
/// Turn off: `defaults write com.marcossaura.coxicho debugAudio -bool false`
enum Diagnostics {
    private static let dir = FileManager.default
        .urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("Coxicho", isDirectory: true)

    private static var enabled: Bool { UserDefaults.standard.object(forKey: "debugAudio") as? Bool ?? true }

    static func record(device: String, audio: [Float], stats: AudioStats, outcome: String) {
        guard enabled else { return }
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)

        let line = String(format: "%@ | %@ | %.1fs peak=%.4f rms=%.4f | %@\n",
                          ISO8601DateFormatter().string(from: Date()), device, stats.seconds, stats.peak, stats.rms, outcome)
        let log = dir.appendingPathComponent("dictations.log")
        if let handle = try? FileHandle(forWritingTo: log) {
            handle.seekToEndOfFile(); handle.write(Data(line.utf8)); try? handle.close()
        } else {
            try? line.write(to: log, atomically: true, encoding: .utf8)
        }

        guard !audio.isEmpty,
              let format = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: 16_000, channels: 1, interleaved: false),
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(audio.count)) else { return }
        buffer.frameLength = AVAudioFrameCount(audio.count)
        audio.withUnsafeBufferPointer { buffer.floatChannelData![0].update(from: $0.baseAddress!, count: audio.count) }
        let url = dir.appendingPathComponent("last-recording.wav")
        try? FileManager.default.removeItem(at: url)
        if let file = try? AVAudioFile(forWriting: url, settings: format.settings) { try? file.write(from: buffer) }
    }
}
