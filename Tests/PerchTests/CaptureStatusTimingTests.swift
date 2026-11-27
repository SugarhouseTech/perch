import Testing
@testable import Perch

@Suite struct CaptureStatusTimingTests {
    @Test func briefPendingPeriodStaysHidden() {
        var timing = CaptureStatusTiming()
        #expect(timing.update(isPending: true, isVisible: true, now: 10) == .wait(0.35))
        #expect(timing.update(isPending: true, isVisible: true, now: 10.2)
                == .wait(CaptureStatusTiming.noticeDelay - (10.2 - 10)))
        #expect(timing.update(isPending: false, isVisible: true, now: 10.25) == .hidden)
        #expect(timing.update(isPending: true, isVisible: true, now: 10.3) == .wait(0.35))
    }

    @Test func continuousPendingBecomesVisibleAndStaysVisible() {
        var timing = CaptureStatusTiming()
        #expect(timing.update(isPending: true, isVisible: true, now: 2) == .wait(0.35))
        #expect(timing.update(isPending: true, isVisible: true, now: 2.35) == .show)
        #expect(timing.update(isPending: true, isVisible: true, now: 3) == .show)
    }

    @Test func hiddenPeriodResetsPendingAndVisibleNotice() {
        var timing = CaptureStatusTiming()
        _ = timing.update(isPending: true, isVisible: true, now: 4)
        #expect(timing.update(isPending: true, isVisible: false, now: 4.3) == .hidden)
        #expect(timing.update(isPending: true, isVisible: true, now: 4.31) == .wait(0.35))
        _ = timing.update(isPending: true, isVisible: true, now: 4.66)
        #expect(timing.update(isPending: true, isVisible: false, now: 5) == .hidden)
        #expect(timing.update(isPending: true, isVisible: true, now: 5.01) == .wait(0.35))
    }
}
