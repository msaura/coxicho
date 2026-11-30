import Foundation

/// Loudness of one recording, computed in memory. Coxicho never writes audio or transcripts to disk.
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

/// Versions up to 0.3.0 kept a local dictation log and the last recording. Remove them if still there.
enum LegacyRecordings {
    static func remove() {
        let dir = FileManager.default
            .urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Coxicho", isDirectory: true)
        for name in ["dictations.log", "last-recording.wav"] {
            try? FileManager.default.removeItem(at: dir.appendingPathComponent(name))
        }
    }
}
