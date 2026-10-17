import AppKit
import AVFoundation

// Headless test mode: `Coxicho --transcribe a.wav b.wav …`
// Joins the 16 kHz mono WAVs with 0.6 s of silence between them and prints the transcript.
if CommandLine.arguments.count > 2, CommandLine.arguments[1] == "--transcribe" {
    Task {
        var audio: [Float] = []
        for path in CommandLine.arguments.dropFirst(2) {
            let file = try AVAudioFile(forReading: URL(fileURLWithPath: path))
            let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length))!
            try file.read(into: buffer)
            if !audio.isEmpty { audio += [Float](repeating: 0, count: 9_600) }
            audio += Array(UnsafeBufferPointer(start: buffer.floatChannelData![0], count: Int(buffer.frameLength)))
        }
        let transcriber = Transcriber()
        try await transcriber.load { _ in }
        let started = Date()
        let raw = try await transcriber.transcribe(audio)
        print("RAW   : \(raw)")
        print("CLEAN : \(TextCleaner.clean(raw))")
        print(String(format: "TIME  : %.2fs for %.1fs of audio", Date().timeIntervalSince(started), Double(audio.count) / 16_000))
        exit(0)
    }
    RunLoop.main.run()
}

// Prints the audio inputs and which one Coxicho would record from. Needs no microphone permission.
if CommandLine.arguments.count > 1, CommandLine.arguments[1] == "--audio-devices" {
    let current = InputDevices.defaultInput()
    for id in InputDevices.all() where InputDevices.inputChannels(id) > 0 {
        let flags = [id == current ? "padrão" : nil, InputDevices.isBluetooth(id) ? "bluetooth" : nil].compactMap { $0 }
        print("entrada: \(InputDevices.name(id)) [\(flags.joined(separator: ", "))]")
    }
    print("usará  : \(InputDevices.preferred().map(InputDevices.name) ?? "padrão do sistema")")
    exit(0)
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
