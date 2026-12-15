import Foundation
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
}
