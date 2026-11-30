import AppKit
import AVFoundation

final class AppDelegate: NSObject, NSApplicationDelegate {
    private let recorder = AudioRecorder()
    private let hotkey = HotkeyMonitor()
    private let transcriber = Transcriber()
    private let overlay = OverlayController()
    private let lastDictation = LastDictation()
    private let lastDictationWindow = LastDictationWindow()

    private var statusItem: NSStatusItem!
    private var statusLine: NSMenuItem!
    private var showLastItem: NSMenuItem!
    private var copyLastItem: NSMenuItem!
    private var recordingStartedAt = Date()
    private var isRecording = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        buildMenu()
        buildKeyboardMenu()
        requestPermissions()

        recorder.onLevel = { [weak self] level in
            DispatchQueue.main.async { self?.overlay.model.level = level }
        }
        hotkey.onPress = { [weak self] in self?.startDictation() }
        hotkey.onRelease = { [weak self] in self?.finishDictation() }

        hotkeyActive = hotkey.start()

        beginSetup()
    }

    // MARK: Model setup progress

    private var setupTimer: Timer?
    private var configuringSince: Date?

    private func beginSetup() {
        showProgress(text: "Preparando…", badge: "")
        setupTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            self?.tickConfiguring()
        }

        Task {
            do {
                try await transcriber.load { [weak self] phase in
                    DispatchQueue.main.async { self?.apply(phase) }
                }
                await MainActor.run { self.finishSetup(error: nil) }
            } catch {
                await MainActor.run { self.finishSetup(error: error) }
            }
        }
    }

    private func apply(_ phase: SetupPhase) {
        switch phase {
        case .downloading(let percent):
            showProgress(text: "Baixando assets… \(percent)%", badge: "\(percent)%")
        case .configuring:
            if configuringSince == nil { configuringSince = Date() }
            tickConfiguring()
        }
    }

    private func tickConfiguring() {
        guard let since = configuringSince else { return }
        let s = Int(Date().timeIntervalSince(since))
        let clock = String(format: "%d:%02d", s / 60, s % 60)
        showProgress(text: "Configurando… \(clock) (só na 1ª vez)", badge: clock)
    }

    private func finishSetup(error: Error?) {
        setupTimer?.invalidate()
        setupTimer = nil
        statusItem.button?.title = ""
        if let error {
            statusLine.title = "Erro ao carregar: \(error.localizedDescription)"
            return
        }
        modelReady = true
        refreshStatus()
        // Re-check permissions every 2 s so granting one in System Settings takes effect without relaunching.
        permissionTimer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
            self?.refreshStatus()
        }
    }

    // MARK: Permissions

    private var modelReady = false
    private var hotkeyActive = false
    private var permissionTimer: Timer?

    private func refreshStatus() {
        guard modelReady else { return }
        if !hotkeyActive { hotkeyActive = hotkey.start() }

        var missing: [String] = []
        if AVCaptureDevice.authorizationStatus(for: .audio) != .authorized { missing.append("Microfone") }
        if !AXIsProcessTrusted() { missing.append("Acessibilidade") }
        if !hotkeyActive { missing.append("Monitoramento de Entrada") }

        statusLine.title = missing.isEmpty
            ? "Pronto — segure Fn para falar"
            : "Falta permitir: " + missing.joined(separator: ", ")
    }

    @objc private func openPrivacySettings() {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy")!)
    }

    private func showProgress(text: String, badge: String) {
        statusLine.title = text
        statusItem.button?.title = badge.isEmpty ? "" : " \(badge)"
    }

    // MARK: Dictation flow

    private func startDictation() {
        guard !isRecording else { return }
        Task {
            guard await transcriber.isReady else { return }
            await MainActor.run {
                do {
                    try recorder.start()
                    isRecording = true
                    recordingStartedAt = Date()
                    overlay.model.state = .recording
                    overlay.show()
                } catch {
                    setStatus("Erro no microfone: \(error.localizedDescription)")
                }
            }
        }
    }

    private func finishDictation() {
        guard isRecording else { return }
        isRecording = false
        let audio = recorder.stop()

        // Ignore accidental taps shorter than 0.3 s.
        guard audio.count > 4_800 else { overlay.hide(); return }

        let stats = AudioStats(audio)
        let device = recorder.deviceName
        // No sound at all: do not feed silence to Whisper (it would invent "you").
        guard !stats.isSilent else {
            Diagnostics.record(device: device, audio: audio, stats: stats, outcome: "SILÊNCIO: não enviado ao Whisper")
            overlay.hide()
            return
        }
        overlay.model.state = .transcribing

        Task {
            let raw = (try? await transcriber.transcribe(audio)) ?? ""
            var text = TextCleaner.clean(raw)
            // On very faint audio Whisper invents stock phrases ("you", "thanks for watching"); drop those.
            let invented: Set<String> = ["you", "thank you", "thanks for watching", "thank you for watching", "bye"]
            let bare = raw.lowercased().trimmingCharacters(in: .punctuationCharacters.union(.whitespacesAndNewlines))
            let discarded = stats.peak < 0.03 && invented.contains(bare)
            if discarded { text = "" }
            Diagnostics.record(device: device, audio: audio, stats: stats,
                               outcome: discarded ? "DESCARTADO (frase inventada em áudio fraco): \"\(raw)\"" : "\"\(raw)\"")
            await MainActor.run {
                overlay.hide()
                overlay.model.state = .idle
                guard !text.isEmpty else { return }
                // Kept even if there is no field to paste into: reachable from the menu.
                lastDictation.store(text)
                copyLastItem.action = #selector(copyLastDictation)
                TextInserter.insert(text)
            }
        }
    }

    // MARK: UI

    private func buildMenu() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        statusItem.button?.image = Self.menuBarIcon()
        statusItem.button?.imagePosition = .imageLeft

        let menu = NSMenu()
        statusLine = NSMenuItem(title: "Iniciando…", action: nil, keyEquivalent: "")
        menu.addItem(statusLine)
        menu.addItem(.separator())
        showLastItem = NSMenuItem(title: "Último ditado…", action: #selector(showLastDictation), keyEquivalent: "u")
        menu.addItem(showLastItem)
        // No action (so it shows disabled) until there is something to copy.
        copyLastItem = NSMenuItem(title: "Copiar último ditado", action: nil, keyEquivalent: "c")
        menu.addItem(copyLastItem)
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Abrir ajustes de privacidade…", action: #selector(openPrivacySettings), keyEquivalent: ""))
        menu.addItem(NSMenuItem(title: "Sair do Coxicho", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
        statusItem.menu = menu
    }

    // MARK: Last dictation

    @objc private func showLastDictation() {
        lastDictationWindow.show(lastDictation)
    }

    @objc private func copyLastDictation() {
        lastDictation.copy()
    }

    /// Opening the app again (Applications, Spotlight) shows the box too: useful when the menu icon is hidden.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showLastDictation()
        return false
    }

    /// An app without a Dock icon has no menu bar of its own; this gives text selection its ⌘C / ⌘A / ⌘W.
    private func buildKeyboardMenu() {
        let edit = NSMenu(title: "Editar")
        edit.addItem(NSMenuItem(title: "Copiar", action: #selector(NSText.copy(_:)), keyEquivalent: "c"))
        edit.addItem(NSMenuItem(title: "Selecionar tudo", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a"))
        edit.addItem(NSMenuItem(title: "Fechar janela", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w"))
        let item = NSMenuItem()
        item.submenu = edit
        let main = NSMenu()
        main.addItem(item)
        NSApp.mainMenu = main
    }

    /// Sound-bar glyph as a template image: macOS tints it for light/dark menu bars.
    private static func menuBarIcon() -> NSImage {
        let heights: [CGFloat] = [0.30, 0.55, 0.85, 1.0, 0.70, 0.45, 0.25]
        let image = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { rect in
            let barWidth: CGFloat = 1.6, gap: CGFloat = 0.9
            let total = CGFloat(heights.count) * barWidth + CGFloat(heights.count - 1) * gap
            var x = rect.midX - total / 2
            NSColor.black.setFill()
            for h in heights {
                let height = 14 * h
                let bar = NSRect(x: x, y: rect.midY - height / 2, width: barWidth, height: height)
                NSBezierPath(roundedRect: bar, xRadius: barWidth / 2, yRadius: barWidth / 2).fill()
                x += barWidth + gap
            }
            return true
        }
        image.isTemplate = true
        return image
    }

    private func setStatus(_ text: String) {
        DispatchQueue.main.async { self.statusLine.title = text }
    }

    private func requestPermissions() {
        AVCaptureDevice.requestAccess(for: .audio) { _ in }
        _ = TextInserter.ensureAccessibility()
    }
}
