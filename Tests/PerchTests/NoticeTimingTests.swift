import Testing
@testable import Perch

@Suite struct NoticeTimingTests {
    @Test(arguments: [(PinFeedbackHUD.perched, 1.5), (PinFeedbackHUD.unperched, 1.5), ("Perch ignores", 1.0),
                      ("Unperched: allow Screen Recording", 2.5), ("Perch ignores Visual Studio Code", 2.5)])
    func longerNoticesStayLongerToRead(text: String, seconds: Double) {
        #expect(PinFeedbackHUD.onScreenSeconds(for: text) == seconds)
    }
}
