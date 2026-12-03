import Testing
@testable import Perch

@Suite struct NoticeTimingTests {
    @Test(arguments: [(PinFeedbackHUD.perched, 1.5), (PinFeedbackHUD.unperched, 1.5), ("Perch ignores", 1.0),
                      ("Unperched: allow Screen Recording", 2.5), ("Perch ignores Visual Studio Code", 2.5)])
    func longerNoticesStayLongerToRead(text: String, seconds: Double) {
        #expect(PinFeedbackHUD.onScreenSeconds(for: text) == seconds)
    }
}

@Suite struct SettingsHeaderTests {
    @Test(arguments: [
        ("buyer@example.com" as String?, "Licensed to buyer@example.com. Thank you for supporting Perch!"),
        (nil, "Licensed. Thank you for supporting Perch!"),
        ("", "Licensed. Thank you for supporting Perch!"),
    ])
    func thanksWhoeverTheLicenceBelongsTo(email: String?, text: String) {
        #expect(SettingsHeader.thanks(email: email) == text)
    }
}
