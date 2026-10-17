import AppKit
import ApplicationServices

/// Where a dictation started: the app, its window and the focused field.
/// When the transcript is ready the user may be somewhere else; this takes the text back to that spot.
///
/// Settings (no rebuild needed):
/// - `defaults write com.marcossaura.coxicho restoreFocus -bool false`  paste wherever focus is now
/// - `defaults write com.marcossaura.coxicho returnFocus -bool false`   stay in the target app after pasting
struct FocusTarget: @unchecked Sendable {
    let app: NSRunningApplication
    let window: AXUIElement?
    let element: AXUIElement?

    private static var restoreEnabled: Bool { UserDefaults.standard.object(forKey: "restoreFocus") as? Bool ?? true }
    private static var returnEnabled: Bool { UserDefaults.standard.object(forKey: "returnFocus") as? Bool ?? true }

    // MARK: Capture

    static func capture() -> FocusTarget? {
        guard restoreEnabled,
              let app = NSWorkspace.shared.frontmostApplication,
              app.processIdentifier != ProcessInfo.processInfo.processIdentifier else { return nil }

        let axApp = AXUIElementCreateApplication(app.processIdentifier)
        // Electron and Chromium apps only expose their UI tree when an assistive client asks for it.
        AXUIElementSetAttributeValue(axApp, "AXManualAccessibility" as CFString, kCFBooleanTrue)

        return FocusTarget(
            app: app,
            window: element(of: axApp, kAXFocusedWindowAttribute),
            element: element(of: axApp, kAXFocusedUIElementAttribute)
        )
    }

    private static func element(of parent: AXUIElement, _ attribute: String) -> AXUIElement? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(parent, attribute as CFString, &value) == .success,
              let value, CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
        return (value as! AXUIElement)
    }

    // MARK: Paste

    /// Pastes `text` into the captured field, going back there first if the user has moved on.
    func paste(_ text: String) async {
        guard !app.isTerminated else { TextInserter.insert(text); return }

        let previous = NSWorkspace.shared.frontmostApplication
        guard !isStillFocused() else { TextInserter.insert(text); return }

        await bringToFront()
        TextInserter.insert(text)

        // Let the target read the clipboard, then hand the user back to where they were.
        guard Self.returnEnabled, let previous, previous.processIdentifier != app.processIdentifier,
              !previous.isTerminated else { return }
        try? await Task.sleep(nanoseconds: 350_000_000)
        Self.setFrontmost(previous)
    }

    private func isStillFocused() -> Bool {
        guard NSWorkspace.shared.frontmostApplication?.processIdentifier == app.processIdentifier else { return false }
        guard let window else { return true }
        let axApp = AXUIElementCreateApplication(app.processIdentifier)
        guard let current = Self.element(of: axApp, kAXFocusedWindowAttribute) else { return false }
        return CFEqual(current, window)
    }

    private func bringToFront() async {
        Self.setFrontmost(app)
        // Wait (up to ~1 s) until macOS has actually switched.
        for _ in 0..<20 {
            if NSWorkspace.shared.frontmostApplication?.processIdentifier == app.processIdentifier { break }
            try? await Task.sleep(nanoseconds: 50_000_000)
        }
        if let window { AXUIElementPerformAction(window, kAXRaiseAction as CFString) }
        if let element { AXUIElementSetAttributeValue(element, kAXFocusedAttribute as CFString, kCFBooleanTrue) }
        try? await Task.sleep(nanoseconds: 150_000_000)
    }

    private static func setFrontmost(_ app: NSRunningApplication) {
        let axApp = AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetAttributeValue(axApp, kAXFrontmostAttribute as CFString, kCFBooleanTrue)
    }
}
