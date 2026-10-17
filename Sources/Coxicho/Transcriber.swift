import Foundation
import WhisperKit

enum SetupPhase: Sendable {
    case downloading(percent: Int)
    case configuring
}

/// Local speech-to-text on the Neural Engine via WhisperKit. The model stays loaded in memory
/// so each dictation only pays for inference, never for loading.
actor Transcriber {
    static let model = "large-v3-v20240930_turbo_632MB"

    /// Model cache. Deliberately NOT ~/Documents: with iCloud "Desktop & Documents" on, macOS offloads
    /// files from there to the cloud, which silently breaks the model (or makes it download again).
    /// Application Support is never synced.
    static let cacheBase: URL = FileManager.default
        .urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("Coxicho/huggingface", isDirectory: true)

    private var kit: WhisperKit?

    var isReady: Bool { kit != nil }

    func load(onPhase: @escaping @Sendable (SetupPhase) -> Void) async throws {
        let folder = try await modelFolder(onPhase: onPhase)
        onPhase(.configuring)
        let config = WhisperKitConfig(downloadBase: Self.cacheBase, modelFolder: folder.path, verbose: false, prewarm: true, load: true, download: false)
        kit = try await WhisperKit(config)
    }

    /// Reuses the cached model when present (also works offline); otherwise downloads it with progress.
    private func modelFolder(onPhase: @escaping @Sendable (SetupPhase) -> Void) async throws -> URL {
        let cached = Self.cacheBase
            .appendingPathComponent("models/argmaxinc/whisperkit-coreml/openai_whisper-\(Self.model)")
        let fm = FileManager.default
        if fm.fileExists(atPath: cached.appendingPathComponent("AudioEncoder.mlmodelc").path),
           fm.fileExists(atPath: cached.appendingPathComponent("TextDecoder.mlmodelc").path) {
            return cached
        }
        onPhase(.downloading(percent: 0))
        return try await WhisperKit.download(variant: Self.model, downloadBase: Self.cacheBase) { progress in
            onPhase(.downloading(percent: Int(progress.fractionCompleted * 100)))
        }
    }

    // MARK: Transcription

    /// Languages Whisper may pick from. Change without rebuilding:
    /// `defaults write com.marcossaura.coxicho languages -array pt en es`
    private var allowedLanguages: [String] {
        UserDefaults.standard.stringArray(forKey: "languages") ?? ["pt", "en", "es"]
    }

    /// Whisper commits to ONE language per ~30 s window and translates everything else into it.
    /// So the audio is cut at pauses and each piece gets its own language.
    func transcribe(_ audio: [Float]) async throws -> String {
        let pieces = ProcessInfo.processInfo.environment["COXICHO_NOSPLIT"] != nil ? [audio] : Self.splitAtPauses(audio)
        var parts: [String] = []
        for piece in pieces {
            let text = try await transcribePiece(piece)
            if !text.isEmpty { parts.append(text) }
        }
        // A piece Whisper left unpunctuated would run into the next one: close it with a period.
        let closed = parts.enumerated().map { index, text -> String in
            guard index < parts.count - 1, let last = text.last, !".!?…:;,".contains(last) else { return text }
            return text + "."
        }
        return closed.joined(separator: " ")
    }

    private func transcribePiece(_ audio: [Float]) async throws -> String {
        guard let kit else { return "" }

        // Fast path: let Whisper auto-detect, and accept it when it lands on an allowed language.
        let auto = try await kit.transcribe(audioArray: audio, decodeOptions: options(language: nil))
        if let detected = auto.first?.language, allowedLanguages.contains(detected) {
            return join(auto)
        }

        // It guessed something else (e.g. Arabic): pick the likeliest allowed language and redo it.
        let probs = try await kit.detectLangauge(audioArray: audio).langProbs
        let best = allowedLanguages.max { (probs[$0] ?? -.infinity) < (probs[$1] ?? -.infinity) } ?? "pt"
        let forced = try await kit.transcribe(audioArray: audio, decodeOptions: options(language: best))
        return join(forced)
    }

    private func options(language: String?) -> DecodingOptions {
        DecodingOptions(
            task: .transcribe,
            language: language,
            temperature: 0,
            detectLanguage: language == nil,
            skipSpecialTokens: true,
            withoutTimestamps: true
        )
    }

    private func join(_ results: [TranscriptionResult]) -> String {
        results.map(\.text).joined(separator: " ").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Cuts 16 kHz audio at the middle of pauses (≥ ~0.36 s). Pieces shorter than 1.5 s are merged into
    /// a neighbour, because Whisper's language detection is unreliable on very short clips.
    static func splitAtPauses(_ audio: [Float]) -> [[Float]] {
        let frame = 320 // 20 ms
        let frames = audio.count / frame
        guard frames > 0 else { return [audio] }

        var rms = [Float](repeating: 0, count: frames)
        for i in 0..<frames {
            var sum: Float = 0
            for j in (i * frame)..<((i + 1) * frame) { sum += audio[j] * audio[j] }
            rms[i] = (sum / Float(frame)).squareRoot()
        }
        let noiseFloor = rms.sorted()[frames / 10]
        let threshold = max(noiseFloor * 3, 0.006)
        let minPause = 18

        var cuts: [Int] = []
        var i = 0
        while i < frames {
            guard rms[i] < threshold else { i += 1; continue }
            var j = i
            while j < frames && rms[j] < threshold { j += 1 }
            if j - i >= minPause && i > 0 && j < frames { cuts.append(((i + j) / 2) * frame) }
            i = j
        }

        let minLength = 24_000 // 1.5 s
        var pieces: [[Float]] = []
        var start = 0
        for cut in cuts where cut - start >= minLength {
            pieces.append(Array(audio[start..<cut]))
            start = cut
        }
        let tail = Array(audio[start...])
        if tail.count < minLength, let last = pieces.popLast() {
            pieces.append(last + tail)
        } else {
            pieces.append(tail)
        }
        return pieces
    }
}
