import Foundation
import ScreenCaptureKit
import Testing
@testable import Perch

@Suite @MainActor struct PermissionActionsTests {
    @Test func setupAndSettingsShareOneScreenRecordingPrompt() throws {
        let name = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        #expect(PerchPermissionActions.claimScreenRecordingPrompt(in: defaults))
        #expect(defaults.bool(forKey: "askedScreenRecording"))
        #expect(!PerchPermissionActions.claimScreenRecordingPrompt(in: defaults))
    }

    @Test func returningUsersGoToSettingsEvenIfTheyNeverUsedTheAllowButton() throws {
        let name = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        PerchPermissionActions.recordSuccessfulCapture(in: defaults)
        #expect(defaults.bool(forKey: PerchPermissionActions.capturedKey))
        #expect(!PerchPermissionActions.claimScreenRecordingPrompt(in: defaults))
    }

    @Test func onlyACaptureRefusalStartsPermissionRecovery() {
        let code = SCStreamError.Code.userDeclined.rawValue
        #expect(isScreenCaptureUserDeclined(NSError(domain: SCStreamErrorDomain, code: code)))
        #expect(!isScreenCaptureUserDeclined(NSError(domain: NSCocoaErrorDomain, code: code)))
        #expect(!isScreenCaptureUserDeclined(NSError(domain: SCStreamErrorDomain, code: 0)))
    }

    @Test func refusalStopsAutomaticCaptureUntilANewGrant() {
        var permission = CapturePermission()
        let before = permission.allowsCapture(preflight: false)
        let after = permission.allowsCapture(preflight: true)
        #expect(!before)
        #expect(after)
        permission.deny()
        for _ in 0..<100 {
            let allowed = permission.allowsCapture(preflight: true)
            #expect(!allowed)
        }
        let revoked = permission.allowsCapture(preflight: false)
        let restored = permission.allowsCapture(preflight: true)
        #expect(!revoked)
        #expect(restored)
    }
}
