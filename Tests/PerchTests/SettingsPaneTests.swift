import Testing
@testable import Perch

@MainActor @Suite struct SettingsPaneTests {
    @Test func theSavedAppsPaneStillOpensTheRules() {
        #expect(SettingsPane(rawValue: "apps")?.title == "Custom App Rules")
        #expect(SettingsPane(rawValue: "general") == .general)
    }

    @Test func eachEditionShowsItsOwnControls() {
        var titles = ["General", "Behavior", "Custom App Rules"]
        if Edition.current == .direct { titles.append("License & Updates") }
        #expect(SettingsPane.allCases.map { $0.title } == titles)
    }
}
