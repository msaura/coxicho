import AppKit
import AVFoundation

final class AppDelegate: NSObject, NSApplicationDelegate {
    private let recorder = AudioRecorder()
    private let hotkey = HotkeyMonitor()
    private let transcriber = Transcriber()
    private let overlay = OverlayController()

    private var statusItem: NSStatusItem!
    private var statusLine: NSMenuItem!
    private var recordingStartedAt = Date()
    private var isRecording = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        buildMenu()
        requestPermissions()

        recorder.onLevel = { [weak self] level in
            DispatchQueue.main.async { self?.overlay.model.level = level }
        }
        hotkey.onPress = { [weak self] in self?.startDictation() }
        hotkey.onRelease = { [weak self] in self?.finishDictation() }

        hotkeyActive = hotkey.start()

        beginSetup()
        watchMenuBarVisibility()
    }

    // MARK: Hidden menu bar icon

    /// On a crowded menu bar (and around the notch) macOS hides status items that do not fit, and an app
    /// without a Dock icon then looks like it "does not open". While the icon is hidden, show a Dock icon.
    private var dockTimer: Timer?
    private var hiddenReads = 0

    private func watchMenuBarVisibility() {
        dockTimer = Timer.scheduledTimer(withTimeInterval: 3, repeats: true) { [weak self] _ in
            self?.updateDockIcon()
        }
    }

    private func updateDockIcon() {
        let visible = statusItem.button?.window?.occlusionState.contains(.visible) ?? false
        hiddenReads = visible ? 0 : hiddenReads + 1
        // Two hidden reads in a row before showing the Dock icon, so a brief flicker does not toggle it.
        let wanted: NSApplication.ActivationPolicy = hiddenReads >= 2 ? .regular : .accessory
        if NSApp.activationPolicy() != wanted { NSApp.setActivationPolicy(wanted) }
    }

    /// Clicking the Dock icon (or opening the app again) shows what the menu would show.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showStatusAlert()
        return false
    }

    private func showStatusAlert() {
        let alert = NSAlert()
        alert.messageText = "Coxicho"
        alert.informativeText = statusLine.title
        alert.addButton(withTitle: "OK")
        alert.addButton(withTitle: "Abrir ajustes de privacidade…")
        alert.addButton(withTitle: "Sair do Coxicho")
        NSApp.activate(ignoringOtherApps: true)
        switch alert.runModal() {
        case .alertSecondButtonReturn: openPrivacySettings()
        case .alertThirdButtonReturn: NSApp.terminate(nil)
        default: break
        }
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

        // Say it on screen once: the menu icon may be hidden, and without the permissions nothing works.
        if !missing.isEmpty && !permissionAlertShown {
            permissionAlertShown = true
            DispatchQueue.main.async { self.showStatusAlert() }
        }
    }

    private var permissionAlertShown = false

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
        overlay.model.state = .transcribing

        Task {
            let raw = (try? await transcriber.transcribe(audio)) ?? ""
            let text = TextCleaner.clean(raw)
            await MainActor.run {
                overlay.hide()
                overlay.model.state = .idle
                guard !text.isEmpty else { return }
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
        menu.addItem(NSMenuItem(title: "Abrir ajustes de privacidade…", action: #selector(openPrivacySettings), keyEquivalent: ""))
        menu.addItem(NSMenuItem(title: "Sair do Coxicho", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
        statusItem.menu = menu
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
