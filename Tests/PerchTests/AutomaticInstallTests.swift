import Testing
@testable import Perch

@Suite struct AutomaticInstallTests {
    @Test func lastUnperchReleasesOneInstall() throws {
        let waiting = AutomaticInstall.waitingForUnperch
        #expect(waiting.handoff(hasPerches: true, enabled: true) == nil)
        let install = try #require(waiting.handoff(hasPerches: false, enabled: true))
        #expect(install == .restarting)
        #expect(install.allowsRelaunch(hasPerches: false, enabled: true))
        #expect(!install.allowsRelaunch(hasPerches: true, enabled: true))
        #expect(!install.allowsRelaunch(hasPerches: false, enabled: false))
        #expect(install.handoff(hasPerches: false, enabled: true) == nil)
    }

    @Test(arguments: [true, false])
    func optingOutReturnsStagedUpdateToSparkle(hasPerches: Bool) throws {
        let install = try #require(AutomaticInstall.waitingForUnperch.handoff(hasPerches: hasPerches, enabled: false))
        #expect(install == .returningToSparkle(manualCheck: false))
        #expect(!install.allowsRelaunch(hasPerches: false, enabled: true))
        #expect(install.handoff(hasPerches: false, enabled: true) == nil)
    }

    @Test func manualCheckWhileWaitingHandsStagedUpdateToSparklesWindow() throws {
        let install = try #require(AutomaticInstall.waitingForUnperch.handoff(hasPerches: true, enabled: true, manualCheck: true))
        #expect(install == .returningToSparkle(manualCheck: true))
        #expect(!install.allowsRelaunch(hasPerches: true, enabled: true))
        // A later explicit Install and Relaunch is the user's choice.
        #expect(AutomaticInstall.idle.allowsRelaunch(hasPerches: true, enabled: false))
    }

    @Test func noStagedUpdateDoesNothingOnUnperch() {
        #expect(AutomaticInstall.idle.handoff(hasPerches: false, enabled: true) == nil)
    }
}
