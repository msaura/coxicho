import AppKit
import SwiftUI

/// The most recent transcript, so it is not lost when there was no text field to paste it into.
/// Kept in memory only: each new dictation replaces it and quitting the app clears it.
final class LastDictation: ObservableObject {
    @Published private(set) var text = ""
    @Published private(set) var date: Date?

    func store(_ newText: String) {
        text = newText
        date = Date()
    }

    func copy() {
        guard !text.isEmpty else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }
}

private struct LastDictationView: View {
    @ObservedObject var model: LastDictation
    let onCopy: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if model.text.isEmpty {
                Text("Nenhum ditado ainda. Segure Fn e fale.")
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    Text(model.text)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(10)
                }
                .background(RoundedRectangle(cornerRadius: 8).fill(Color(nsColor: .textBackgroundColor)))
            }
            HStack {
                if let date = model.date {
                    Text(date, style: .time).foregroundStyle(.secondary)
                }
                Spacer()
                Button("Copiar", action: onCopy)
                    .keyboardShortcut(.defaultAction)
                    .disabled(model.text.isEmpty)
            }
        }
        .padding(14)
        .frame(minWidth: 380, minHeight: 200)
    }
}

/// Small window showing the last dictation. "Copiar" copies it, closes the window and gives the focus back.
final class LastDictationWindow {
    private var window: NSWindow?

    func show(_ model: LastDictation) {
        if window == nil {
            let view = LastDictationView(model: model) { [weak self] in
                model.copy()
                self?.window?.close()
                NSApp.hide(nil)
            }
            let new = NSWindow(contentViewController: NSHostingController(rootView: view))
            new.title = "Último ditado"
            new.styleMask = [.titled, .closable, .resizable]
            new.setContentSize(NSSize(width: 440, height: 240))
            new.level = .floating
            new.isReleasedWhenClosed = false
            new.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
            window = new
        }
        window?.center()
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }
}
