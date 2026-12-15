import CoreGraphics
import Foundation

/// Keeps the first permission request and later recovery on the same path
/// wherever Perch exposes the permission.
enum PerchPermissionActions {
    static let askedAccessibilityKey = "askedAccessibility"

    static let askedScreenRecordingKey = "askedScreenRecording"

    static func requestScreenRecording() {
        if claimScreenRecordingPrompt(in: .standard) {
            _ = CGRequestScreenCaptureAccess()
        } else {
            JorvikPermissionWatcher.openSettings(pane: .screenRecording)
        }
    }

    // Record the request before macOS can bring another window forward.
    static func claimScreenRecordingPrompt(in defaults: UserDefaults) -> Bool {
        guard !defaults.bool(forKey: askedScreenRecordingKey) else { return false }
        defaults.set(true, forKey: askedScreenRecordingKey)
        return true
    }

    static func buttonTitle(hasAsked: Bool) -> String {
        hasAsked ? "Open System Settings" : "Allow…"
    }

    static func requestAccessibility() {
        let defaults = UserDefaults.standard
        guard defaults.bool(forKey: askedAccessibilityKey) else {
            defaults.set(true, forKey: askedAccessibilityKey)
            JorvikPermissionWatcher.promptForAccessibility()
            return
        }
        JorvikPermissionWatcher.openSettings(pane: .accessibility)
    }
}
