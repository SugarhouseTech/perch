import CoreGraphics
import Foundation

/// A real refusal takes precedence over a stale positive preflight. A fresh
/// grant (off then on) or a new process lets us try again.
nonisolated struct CapturePermission {
    private(set) var refused = false

    mutating func deny() { refused = true }

    mutating func allowsCapture(preflight: Bool) -> Bool {
        if !preflight { refused = false }
        return preflight && !refused
    }
}

/// Keeps the first permission request and later recovery on the same path
/// wherever Perch exposes the permission.
enum PerchPermissionActions {
    static let askedAccessibilityKey = "askedAccessibility"
    static let askedScreenRecordingKey = "askedScreenRecording"
    static let capturedKey = "hasCapturedWindow"
    static let didLoseCapture = Notification.Name("PerchDidLoseCapture")
    private static var permission = CapturePermission()

    static var allowsCapture: Bool {
        permission.allowsCapture(preflight: CGPreflightScreenCaptureAccess())
    }

    static func captureDenied() {
        guard !permission.refused else { return }
        permission.deny()
        UserDefaults.standard.set(true, forKey: askedScreenRecordingKey)
        NotificationCenter.default.post(name: didLoseCapture, object: nil)
    }

    static func recordSuccessfulCapture(in defaults: UserDefaults = .standard) {
        if !defaults.bool(forKey: capturedKey) { defaults.set(true, forKey: capturedKey) }
    }

    static func requestScreenRecording() {
        if claimScreenRecordingPrompt(in: .standard) {
            _ = CGRequestScreenCaptureAccess()
        } else {
            JorvikPermissionWatcher.openSettings(pane: .screenRecording)
        }
    }

    // Record the request before macOS can bring another window forward.
    static func claimScreenRecordingPrompt(in defaults: UserDefaults) -> Bool {
        guard !defaults.bool(forKey: capturedKey), !defaults.bool(forKey: askedScreenRecordingKey) else { return false }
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
