import AppKit
import SwiftUI

enum DictationState { case idle, recording, transcribing }

final class OverlayModel: ObservableObject {
    @Published var state: DictationState = .idle
    @Published var level: Float = 0
}

private struct OverlayView: View {
    @ObservedObject var model: OverlayModel

    var body: some View {
        HStack(spacing: 4) {
            if model.state == .transcribing {
                ProgressView().controlSize(.small).tint(.white)
            } else {
                ForEach(0..<7, id: \.self) { i in
                    Capsule()
                        .fill(.white)
                        .frame(width: 3, height: barHeight(i))
                        .animation(.easeOut(duration: 0.08), value: model.level)
                }
            }
        }
        .frame(width: 84, height: 30)
        .background(Capsule().fill(.black.opacity(0.85)))
    }

    private func barHeight(_ index: Int) -> CGFloat {
        let shape: [CGFloat] = [0.4, 0.7, 0.9, 1, 0.9, 0.7, 0.4]
        return 4 + CGFloat(model.level) * 18 * shape[index]
    }
}

/// Floating, non-activating pill at the bottom of the screen (never steals focus from the target app).
final class OverlayController {
    let model = OverlayModel()
    private let panel: NSPanel

    init() {
        panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 84, height: 30),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.level = .statusBar
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.ignoresMouseEvents = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        panel.contentView = NSHostingView(rootView: OverlayView(model: model))
    }

    func show() {
        if let screen = NSScreen.main {
            let frame = screen.visibleFrame
            panel.setFrameOrigin(NSPoint(x: frame.midX - 42, y: frame.minY + 24))
        }
        panel.orderFrontRegardless()
    }

    func hide() { panel.orderOut(nil) }
}
