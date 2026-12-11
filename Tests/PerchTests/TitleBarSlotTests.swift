import XCTest
import Testing
@testable import Perch

final class TitleBarSlotTests: XCTestCase {

    /// A title bar with controls over the given ranges, in points from the right edge.
    private func bar(_ taken: ClosedRange<CGFloat>...) -> (CGFloat, CGFloat) -> TitleBarSlot.Probe {
        { x, _ in taken.contains { $0.contains(x) } ? .taken : .free }
    }

    func testEmptyTitleBarKeepsTheCorner() {
        XCTAssertEqual(TitleBarSlot.inset(side: 22, width: 800, probe: bar()), TitleBarSlot.margin)
    }

    func testBadgeMovesLeftOfAButtonInTheCorner() {
        // A 28pt button from 10pt to 38pt in from the edge, and the gap after it.
        let inset = TitleBarSlot.inset(side: 22, width: 800, probe: bar(10...38))
        XCTAssertEqual(inset, 52)
    }

    func testBadgeFitsInAGapBetweenButtons() {
        // Buttons at 8–30 and 70–90: the gap 30–70 holds a 22pt badge and
        // its space beside the first button.
        let inset = TitleBarSlot.inset(side: 22, width: 800, probe: bar(8...30, 70...90))
        XCTAssertEqual(inset, 44)
    }

    func testGapTooNarrowIsSkipped() {
        // A 14pt gap between 30 and 44 is too small.
        let inset = TitleBarSlot.inset(side: 22, width: 800, probe: bar(8...30, 44...70))
        XCTAssertEqual(inset, 84)
    }

    func testAToolbarFullOfButtonsReturnsNoSlot() {
        XCTAssertNil(TitleBarSlot.inset(side: 22, width: 300, probe: bar(0...300)))
    }

    func testBadgeBesideTheTrafficLightsKeepsClearOfThem() {
        // Finder: the right half is all toolbar, and the traffic lights reach
        // 80pt in from the left of a 920pt window, 840pt from the right.
        let inset = TitleBarSlot.inset(side: 22, width: 920, probe: bar(0...400, 840...920))
        let gap = 840 - (inset! + 22)
        XCTAssertGreaterThanOrEqual(gap, TitleBarSlot.controlGap)
        XCTAssertLessThan(gap, TitleBarSlot.controlGap + TitleBarSlot.step)
    }

    func testPreferringTheLeftStartsBesideTheTrafficLights() {
        // Nothing in the way: as far left as the traffic lights allow.
        let inset = TitleBarSlot.inset(side: 22, width: 800, prefer: .left, probe: bar())
        XCTAssertEqual(800 - inset! - 22, TitleBarSlot.leftExclusion, accuracy: TitleBarSlot.step)
        // Finder: the same spot either way, beside its traffic lights.
        let finder = bar(0...400, 840...920)
        XCTAssertEqual(TitleBarSlot.inset(side: 22, width: 920, prefer: .left, probe: finder),
                       TitleBarSlot.inset(side: 22, width: 920, probe: finder))
    }

    func testFromTheLeftAControlReachingPastWhereItWasHitIsStillClearedByTheGap() {
        // A control from 80 to 118 in from the left of a 600pt bar: the search
        // meets it at a sampled point short of its end, and must not stop
        // just past that point.
        let width: CGFloat = 600
        let inset = TitleBarSlot.inset(side: 22, width: width, prefer: .left, leftClear: 72) { x, _ in
            (80..<118).contains(width - x) ? .taken : .free
        }
        let fromLeft = inset.map { width - $0 - 22 }
        XCTAssertGreaterThanOrEqual(fromLeft ?? 0, 118 + TitleBarSlot.controlGap)
        XCTAssertLessThan(fromLeft ?? .infinity, 118 + TitleBarSlot.controlGap + TitleBarSlot.step)
    }

    func testLeftClearanceFollowsTheZoomButton() {
        // Setapp's Settings: traffic lights ending 66pt in.
        XCTAssertEqual(TitleBarSlot.leftClear(zoomRight: 66), 66 + TitleBarSlot.controlGap)
        // Lights ending early still keep the old minimum; odd answers are ignored.
        XCTAssertEqual(TitleBarSlot.leftClear(zoomRight: 50), TitleBarSlot.leftExclusion)
        XCTAssertEqual(TitleBarSlot.leftClear(zoomRight: nil), TitleBarSlot.leftExclusion)
        XCTAssertEqual(TitleBarSlot.leftClear(zoomRight: 900), TitleBarSlot.leftExclusion)
        // The badge starts there when preferring the left.
        let inset = TitleBarSlot.inset(side: 22, width: 560, prefer: .left, leftClear: 78, probe: bar())
        XCTAssertEqual(560 - inset! - 22, 78, accuracy: TitleBarSlot.step)
        XCTAssertGreaterThanOrEqual(560 - inset! - 22, 78)
    }

    func testPreferringTheLeftFallsBackToTheRight() {
        // The left half full of buttons, the right free.
        let inset = TitleBarSlot.inset(side: 22, width: 800, prefer: .left, probe: bar(400...800))
        XCTAssertEqual(inset, TitleBarSlot.margin)
    }

    func testPreferringTheLeftNeverAsksTooManyTimes() {
        var asked = 0
        _ = TitleBarSlot.inset(side: 22, width: 4000, prefer: .left) { _, _ in asked += 1; return .taken }
        XCTAssertLessThanOrEqual(asked, TitleBarSlot.maxProbes)
    }

    func testAnAppThatDoesNotAnswerReturnsNoSlot() {
        XCTAssertNil(TitleBarSlot.inset(side: 22, width: 800) { _, _ in .failed })
    }

    func testNeverAsksTooManyTimes() {
        var asked = 0
        _ = TitleBarSlot.inset(side: 22, width: 4000) { _, _ in asked += 1; return .taken }
        XCTAssertLessThanOrEqual(asked, TitleBarSlot.maxProbes)
    }

    func testEachPointIsAskedOnce() {
        var asked: [String] = []
        _ = TitleBarSlot.inset(side: 22, width: 800) { x, y in
            asked.append("\(x),\(y)")
            return (40...44).contains(x) ? .taken : .free
        }
        XCTAssertEqual(asked.count, Set(asked).count)
    }
}

final class BadgeSpotTests: XCTestCase {

    func testBadgeIsCentredOnTheCloseButton() {
        // A plain title bar: close button middle 14pt down.
        XCTAssertEqual(BadgeSpot.top(centredOn: 14, side: 22), 3)
        // A tall unified toolbar: middle 26pt down.
        XCTAssertEqual(BadgeSpot.top(centredOn: 26, side: 22), 15)
    }

    func testCloseButtonInAnOddPlaceTakesTheFallbackHeight() {
        XCTAssertEqual(BadgeSpot.top(centredOn: 300, side: 22), BadgeSpot.fallbackTop)
        XCTAssertEqual(BadgeSpot.top(centredOn: -5, side: 22), BadgeSpot.fallbackTop)
        XCTAssertEqual(BadgeSpot.top(centredOn: .nan, side: 22), BadgeSpot.fallbackTop)
    }

    func testBadgeLinesUpWithTheControlBesideIt() {
        // A 36pt pill 9pt down, below a traffic-light line 16pt down.
        XCTAssertEqual(BadgeSpot.top(beside: 9, height: 36, side: 22), 16)
        // Something too tall or too far down is not a toolbar button.
        XCTAssertNil(BadgeSpot.top(beside: 0, height: 300, side: 22))
        XCTAssertNil(BadgeSpot.top(beside: 60, height: 20, side: 22))
        XCTAssertNil(BadgeSpot.top(beside: 4, height: 6, side: 22))
        // Finder's 52pt unified toolbar: too tall for a button, fine as a band.
        XCTAssertNil(BadgeSpot.top(beside: 0, height: 52, side: 22))
        XCTAssertEqual(BadgeSpot.top(beside: 0, height: 52, side: 22, maxHeight: 64), 15)
    }

}

/// When a remembered title-bar answer is asked again.
final class TitleBarRecheckTests: XCTestCase {

    typealias Finder = TitleBarSlotFinder
    private let size = CGSize(width: 800, height: 600)

    private func entry(sure: Bool, tries: Int = 1, at: TimeInterval = 100) -> Finder.Entry {
        Finder.Entry(size: size, right: TitleBarSlot.margin, sure: sure, tries: tries, at: at)
    }

    func testANewWindowIsMeasured() {
        XCTAssertTrue(Finder.shouldMeasure(nil, now: 0, dragging: false))
    }

    func testASureAnswerIsKeptAtTheSameSize() {
        var e = entry(sure: true)
        e.see(size, at: 1000)
        XCTAssertFalse(Finder.shouldMeasure(e, now: 1000, dragging: false))
        XCTAssertNil(Finder.nextMeasurement(for: e, now: 1000, dragging: false))
    }

    func testANewSizeIsMeasuredOnceItHoldsStill() {
        var e = entry(sure: true)
        e.see(CGSize(width: 900, height: 600), at: 200)
        XCTAssertFalse(Finder.shouldMeasure(e, now: 200.05, dragging: false))
        XCTAssertNotNil(Finder.nextMeasurement(for: e, now: 200.05, dragging: false))
        XCTAssertTrue(Finder.shouldMeasure(e, now: 200.25, dragging: false))
        XCTAssertFalse(Finder.shouldMeasure(e, now: 200.25, dragging: true))
    }

    func testResizingBackToTheMeasuredSizeNeedsNoMeasurement() {
        var e = entry(sure: true)
        e.see(CGSize(width: 900, height: 600), at: 200)
        e.see(size, at: 200.1)
        XCTAssertFalse(Finder.shouldMeasure(e, now: 300, dragging: false))
        XCTAssertNil(Finder.nextMeasurement(for: e, now: 300, dragging: false))
    }

    func testAWindowThatNeverStopsResizingIsLeftAlone() {
        var e = entry(sure: true, at: 100)
        var t: TimeInterval = 100
        while t < 110 {
            t += 1.0 / 60
            e.see(CGSize(width: 800 + (t * 60).truncatingRemainder(dividingBy: 50), height: 600), at: t)
            XCTAssertFalse(Finder.shouldMeasure(e, now: t, dragging: false))
        }
        XCTAssertNil(Finder.nextMeasurement(for: e, now: t, dragging: false), "watching should stop after a few seconds")
    }

    func testAnAnswerThatSawNoControlIsAskedAgainAfterAWait() {
        // Electron's tree is empty on the first question and filled in a moment later.
        let first = entry(sure: false, tries: 1, at: 100)
        XCTAssertFalse(Finder.shouldMeasure(first, now: 100.1, dragging: false))
        XCTAssertTrue(Finder.shouldMeasure(first, now: 100.35, dragging: false))
        XCTAssertNotNil(Finder.nextMeasurement(for: first, now: 100.1, dragging: false))
    }

    func testTheWaitGrowsAndThenGivesUp() {
        XCTAssertLessThan(Finder.recheckDelay(afterTries: 1), Finder.recheckDelay(afterTries: 2))
        let last = entry(sure: false, tries: Finder.maxTries, at: 100)
        XCTAssertFalse(Finder.shouldMeasure(last, now: 10_000, dragging: false))
        XCTAssertNil(Finder.nextMeasurement(for: last, now: 100, dragging: false))
    }

    func testAnAppWithItsTreeBuiltIsBelievedAtOnce() {
        XCTAssertTrue(Finder.merge(found: [20, 40], failed: false, earlier: nil).sure)
        XCTAssertFalse(Finder.merge(found: [], failed: false, earlier: nil).sure)
        XCTAssertFalse(Finder.merge(found: [20], failed: true, earlier: nil).sure)
    }

    func testAHalfBuiltFlickeringTreeIsNeverForgotten() {
        // A freshly started Discord: nothing, only the help button, nothing
        // again, then help and inbox.
        var known: Set<Int> = []
        for found: Set<Int> in [[20, 40], [], [20, 40, 56, 76]] {
            let m = Finder.merge(found: found, failed: false, earlier: known)
            XCTAssertFalse(m.sure, "a late app is asked until its tries run out")
            XCTAssertEqual(m.grew, !found.isSubset(of: known))
            known = m.known
        }
        XCTAssertEqual(known, [20, 40, 56, 76])
        XCTAssertFalse(Finder.merge(found: [20, 40], failed: false, earlier: known).grew,
                       "a partial answer takes nothing away")
    }

    func testATreeStillGrowingGetsMoreTries() {
        let growing = Finder.Entry(size: size, right: TitleBarSlot.margin, sure: false, grew: true,
                                   tries: Finder.maxTries, at: 100)
        XCTAssertTrue(Finder.shouldMeasure(growing, now: 110, dragging: false))
        let done = Finder.Entry(size: size, right: TitleBarSlot.margin, sure: false, grew: true,
                                tries: Finder.maxTriesWhileGrowing, at: 100)
        XCTAssertFalse(Finder.shouldMeasure(done, now: 10_000, dragging: false))
        XCTAssertNil(Finder.nextMeasurement(for: done, now: 100, dragging: false))
    }

    func testControlsFromEveryAnswerAreKeptClearOf() {
        // The scan, given what earlier answers found, skips past all of it.
        let known: Set<Int> = [20, 40, 56, 76]
        let inset = TitleBarSlot.inset(side: 22, width: 1327) { x, _ in known.contains(Int(x)) ? .taken : .free }
        XCTAssertEqual(inset, 92)
    }

    /// Model check: drive the policy with random sizes, timings and answers,
    /// as the controller would, and bound how often an app is asked.
    func testRandomScheduleNeverAsksOftenOrForever() {
        var rng = SeededGenerator(seed: 406)
        for _ in 0..<300 {
            var e: Finder.Entry?
            var t: TimeInterval = 0
            var measures: [TimeInterval] = []
            var lastSize = CGSize(width: 800, height: 600)
            var recheckUntil: TimeInterval = 0
            while t < 60 {
                // Ticks: 10 Hz while following, otherwise sparse events.
                t += t < recheckUntil ? 0.1 : Double.random(in: 0.01...5, using: &rng)
                if Int.random(in: 0..<10, using: &rng) == 0 {
                    lastSize = CGSize(width: CGFloat(Int.random(in: 400...1600, using: &rng)), height: 600)
                }
                let dragging = Int.random(in: 0..<8, using: &rng) == 0
                e?.see(lastSize, at: t)
                if Finder.shouldMeasure(e, now: t, dragging: dragging) {
                    let tries = e.map { $0.size == lastSize ? $0.tries + 1 : 1 } ?? 1
                    let sure = Int.random(in: 0..<3, using: &rng) == 0
                    let grew = Bool.random(using: &rng)
                    e = Finder.Entry(size: lastSize, right: TitleBarSlot.margin, sure: sure, grew: grew, tries: tries, at: t)
                    measures.append(t)
                    XCTAssertLessThanOrEqual(tries, Finder.maxTriesWhileGrowing)
                }
                if let e, Finder.nextMeasurement(for: e, now: t, dragging: false) != nil { recheckUntil = t + 0.5 }
            }
            // Never two measurements closer than the settle time or first recheck delay.
            for (a, b) in zip(measures, measures.dropFirst()) {
                XCTAssertGreaterThanOrEqual(b - a, min(Finder.settle, Finder.recheckDelay(afterTries: 1)) - 1e-9)
            }
        }
    }
}

@Suite struct BadgeSideTests {
    /// The right in the full build; the left in the store build, which cannot
    /// see a toolbar's buttons to keep clear of them.
    @Test func readsWhatSettingsStoresAndFallsBackToTheDefault() throws {
        let name = "BadgeSideTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let fallback: BadgeSide = .left
        #expect(BadgeSide.default == fallback)
        #expect(BadgeSide.stored(in: defaults) == fallback)
        defaults.set("left", forKey: BadgeSide.key)
        #expect(BadgeSide.stored(in: defaults) == .left)
        defaults.set("right", forKey: BadgeSide.key)
        #expect(BadgeSide.stored(in: defaults) == .right)
        defaults.set("middle", forKey: BadgeSide.key)
        #expect(BadgeSide.stored(in: defaults) == fallback)
    }
}

@Suite struct IconButtonTests {
    @Test(arguments: [
        // Superwhisper's search: a tappable image labelled "Search", in a
        // group with the same label, neither offering a press action.
        ("AXImage", "Search", CGSize(width: 28, height: 28), true),
        ("AXGroup", "Search", CGSize(width: 28, height: 28), true),
        // Unlabelled decoration, a big picture, a whole labelled pane.
        ("AXImage", "", CGSize(width: 28, height: 28), false),
        ("AXImage", "Cover art", CGSize(width: 300, height: 300), false),
        ("AXGroup", "Sidebar", CGSize(width: 200, height: 700), false),
        // Other roles are judged elsewhere.
        ("AXStaticText", "Dictations", CGSize(width: 80, height: 18), false),
    ])
    func labelledIconsCountAsButtons(role: String, label: String, size: CGSize, expected: Bool) {
        #expect(TitleBarSlot.looksLikeIconButton(role: role, label: label, size: size) == expected)
    }
}

@Suite struct NeighbourTests {
    @Test(arguments: [
        // Badge 200–222 from the right edge, a pill ending at 196: beside it.
        ([30, 54, 196], 196 as Int?),
        // Next to the traffic lights, on the left of the badge.
        ([226, 300], 226),
        // The nearer of controls on both sides.
        ([190, 224], 224),
        // Nothing within the gap: stays on the close button's line.
        ([30, 150], nil),
        ([], nil),
    ])
    func picksTheNearestControl(controls: [Int], expected: Int?) {
        #expect(TitleBarSlot.neighbour(of: 200, side: 22, controls: controls) == expected)
    }

    @Test func busyAppIsAskedAgainForTheCloseButton() {
        typealias F = TitleBarSlotFinder
        #expect(F.settled(sure: true, firstTry: true, toolbarGap: false, topFound: true))
        #expect(!F.settled(sure: true, firstTry: true, toolbarGap: false, topFound: false))
        #expect(!F.settled(sure: false, firstTry: true, toolbarGap: true, topFound: false))
        #expect(F.settled(sure: false, firstTry: true, toolbarGap: true, topFound: true))
    }

    @Test func aHeightThatMovedIsAskedAgainButNotForever() {
        typealias F = TitleBarSlotFinder
        let first = F.Entry(size: CGSize(width: 1200, height: 800), right: 8, top: 5, sure: false, tries: 1, at: 0)
        #expect(F.topMoved(earlier: first, top: 15, topFound: true))
        #expect(!F.topMoved(earlier: first, top: 5, topFound: true))
        #expect(!F.topMoved(earlier: nil, top: 15, topFound: true), "a first try has nothing to differ from")
        #expect(!F.topMoved(earlier: first, top: 9, topFound: false), "no close button found is not a move")
        // However often it moves, the tries run out and the window is left alone.
        let last = F.Entry(size: CGSize(width: 1200, height: 800), right: 8, top: 15, sure: false,
                           tries: F.maxTries, at: 0)
        #expect(!F.shouldMeasure(last, now: 1_000, dragging: false))
        #expect(F.nextMeasurement(for: last, now: 1_000, dragging: false) == nil)
    }

    @Test func barLineIsTheOneMostControlsShare() {
        // An app with a 40pt bar and its buttons centred 20pt down, a small
        // chevron half a point lower, the traffic lights at 16.
        let bar = [CGRect(x: 88, y: 7, width: 22, height: 26), CGRect(x: 120, y: 7, width: 91, height: 26),
                   CGRect(x: 674, y: 14, width: 7, height: 12), CGRect(x: 3288, y: 14, width: 13, height: 13)]
        #expect(TitleBarSlot.barTop(controls: bar, side: 22) == 9)
        // A tie goes to the higher line; a web view is no control's line.
        #expect(TitleBarSlot.barTop(controls: [CGRect(x: 0, y: 4, width: 20, height: 20),
                                               CGRect(x: 40, y: 8, width: 20, height: 20)], side: 22) == 3)
        #expect(TitleBarSlot.barTop(controls: [CGRect(x: 0, y: 0, width: 800, height: 600)], side: 22) == nil)
        #expect(TitleBarSlot.barTop(controls: [], side: 22) == nil)
        // The same app with a toolbar: hits land on the 40pt toolbar, not its buttons.
        let toolbar = CGRect(x: 0, y: 0, width: 3440, height: 40)
        #expect(TitleBarSlot.barTop(controls: [], toolbar: toolbar, side: 22) == 9)
        #expect(TitleBarSlot.barTop(controls: [CGRect(x: 0, y: 4, width: 20, height: 20)], toolbar: toolbar,
                                    side: 22) == 3, "a control found outranks the toolbar")
    }

    @Test(arguments: [3440, 400, 120, 60] as [CGFloat])
    func barIsAskedAboutAFewPointsPastTheTrafficLights(width: CGFloat) {
        let points = TitleBarSlot.barSamplePoints(width: width, leftClear: 80)
        #expect(points.count <= TitleBarSlot.barSamples)
        #expect(points.allSatisfy { $0 > 80 && $0 < width - TitleBarSlot.margin })
        #expect(points.isEmpty == (width - TitleBarSlot.margin <= 80))
    }

    @Test func besideTopAppliesOnlyToAutomaticPlacement() {
        let entry = TitleBarSlotFinder.Entry(size: CGSize(width: 1200, height: 600), right: 200,
                                             top: 5, besideTop: 16, sure: true, tries: 1, at: 0)
        #expect(entry.spot(fixed: nil, width: 1200, side: 22) == BadgeSpot(right: 200, top: 16))
        #expect(entry.spot(fixed: BadgePosition(anchor: .right, distance: 90), width: 1200, side: 22) == BadgeSpot(right: 90, top: 5))
    }
}

@Suite struct CachedToolbarPlacementTests {
    @Test func crowdedToolbarStaysClearUntilResize() {
        var entry = TitleBarSlotFinder.Entry(size: CGSize(width: 920, height: 600),
                                             right: nil, top: 15, sure: true, tries: 1, at: 10)
        #expect(entry.spot(fixed: nil, width: 920, side: 22) == nil)
        #expect(TitleBarSlotFinder.nextMeasurement(for: entry, now: 60, dragging: false) == nil)
        entry.see(CGSize(width: 1000, height: 600), at: 60)
        #expect(TitleBarSlotFinder.nextMeasurement(for: entry, now: 60, dragging: true) == nil)
        #expect(TitleBarSlotFinder.nextMeasurement(for: entry, now: 60, dragging: false)
                == 60 + TitleBarSlotFinder.settle)
    }

    @Test func discordShipsWithItsFixedDistance() {
        let suite = UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let distance = BadgeOffsets.all(in: defaults)["com.hnc.Discord"]
        #expect(distance == BadgePosition(anchor: .right, distance: 90))
        let entry = TitleBarSlotFinder.Entry(size: CGSize(width: 900, height: 600),
                                             right: nil, top: 5, sure: true, probed: false, tries: 1, at: 10)
        #expect(entry.spot(fixed: distance, width: 900, side: 22) == BadgeSpot(right: 90, top: 5))
        #expect(TitleBarSlotFinder.nextMeasurement(for: entry, now: 60, dragging: false) == nil)
    }
}

/// macOS 27 draws a window's title at the left, right after the traffic
/// lights, where the button would otherwise cover its first letters.
@Suite struct TitleBesideTrafficLightsTests {
    private let side: CGFloat = 22

    /// A title bar with controls over the given ranges, in points from the left edge.
    private func bar(width: CGFloat, _ taken: ClosedRange<CGFloat>...) -> (CGFloat, CGFloat) -> TitleBarSlot.Probe {
        { x, _ in taken.contains { $0.contains(width - x) } ? .taken : .free }
    }

    /// TextEdit's measurements: lights clear at 82, "Untitled" from 82 to 138.
    @Test func aTitleBesideTheLightsIsSteppedPast() {
        let start = TitleBarSlot.leftStart(leftClear: 82, title: CGRect(x: 82, y: 8, width: 56, height: 16))
        #expect(start == 138 + TitleBarSlot.controlGap)
    }

    /// A saved document: its file icon from 81 to 99, then the title text.
    @Test func aTitleAfterTheDocumentsIconIsSteppedPastToo() {
        let start = TitleBarSlot.leftStart(leftClear: 82, title: CGRect(x: 100, y: 8, width: 252, height: 16))
        #expect(start == 352 + TitleBarSlot.controlGap)
    }

    @Test(arguments: [
        CGRect(x: 244, y: 0, width: 286, height: 52),  // Finder: after the sidebar, a whole toolbar tall
        CGRect(x: 400, y: 8, width: 80, height: 16),   // centred, as before macOS 27
        CGRect(x: 82, y: 0, width: 300, height: 52),   // beside the lights but a toolbar's height
    ])
    func aTitleElsewhereChangesNothing(title: CGRect) {
        #expect(TitleBarSlot.leftStart(leftClear: 82, title: title) == 82)
    }

    @Test func noTitleChangesNothing() {
        #expect(TitleBarSlot.leftStart(leftClear: 82, title: nil) == 82)
    }

    @Test func theButtonFollowsTheTitle() {
        let inset = TitleBarSlot.inset(side: side, width: 600, prefer: .left, leftClear: 82, leftStart: 146,
                                       probe: bar(width: 600))
        let fromLeft = inset.map { 600 - $0 - side }
        #expect(fromLeft.map { $0 >= 146 && $0 < 146 + TitleBarSlot.step } == true)
    }

    @Test func andClearsTheMenuButtonAfterIt() {
        // TextEdit's document menu, a chevron from 137 to 149 (its right edge is outside it), on its 603pt window.
        let start = TitleBarSlot.leftStart(leftClear: 82, title: CGRect(x: 82, y: 8, width: 56, height: 16))
        let inset = TitleBarSlot.inset(side: side, width: 603, prefer: .left, leftClear: 82, leftStart: start,
                                       probe: bar(width: 603, 137...148.5))
        let fromLeft = inset.map { 603 - $0 - side }
        #expect(fromLeft.map { $0 >= 149 + TitleBarSlot.controlGap } == true)
    }

    @Test func aTitleReachingPastTheMiddleStillHasTheButtonAfterIt() {
        // Rather than sending it to the far end when the title grows.
        let inset = TitleBarSlot.inset(side: side, width: 600, prefer: .left, leftClear: 82, leftStart: 420,
                                       probe: bar(width: 600))
        #expect(inset.map { 600 - $0 - side >= 420 && 600 - $0 - side < 420 + TitleBarSlot.step } == true)
    }

    @Test func butAControlRightAfterALongTitleSendsTheButtonToTheRight() {
        let inset = TitleBarSlot.inset(side: side, width: 600, prefer: .left, leftClear: 82, leftStart: 420,
                                       probe: bar(width: 600, 418...470))
        #expect(inset == TitleBarSlot.margin)
    }
}

/// Coming in from the left, the button may step past a sidebar toggle, but a
/// row of controls means the left end is toolbar, not title: a gap after the
/// row sits among controls, or on one Accessibility does not see.
@Suite struct ToolbarRowOnTheLeftTests {
    private let side: CGFloat = 22
    private let width: CGFloat = 1512

    /// A title bar with controls over the given ranges, in points from the left edge.
    private func bar(_ taken: ClosedRange<CGFloat>...) -> (CGFloat, CGFloat) -> TitleBarSlot.Probe {
        { x, _ in taken.contains { $0.contains(self.width - x) } ? .taken : .free }
    }

    private func fromLeft(_ inset: CGFloat?) -> CGFloat? { inset.map { width - $0 - side } }

    @Test func theButtonStepsPastASidebarToggle() {
        // A sidebar toggle from 88 to 103, just past the lights' clearance.
        let inset = TitleBarSlot.inset(side: side, width: width, prefer: .left, leftClear: 85, probe: bar(88...103))
        #expect(fromLeft(inset).map { $0 >= 103 + TitleBarSlot.controlGap && $0 < 103 + TitleBarSlot.controlGap + 4 } == true)
    }

    @Test func aRowOfControlsSendsTheButtonToTheRightEnd() {
        // A row of navigation buttons that Accessibility reports as one element, 85 to 250.
        let inset = TitleBarSlot.inset(side: side, width: width, prefer: .left, leftClear: 85, probe: bar(85...250))
        #expect(inset == TitleBarSlot.margin)
    }

    @Test func andWithTheRightEndFullTooTheToolbarIsLeftClear() {
        // Free between the row and the right end's controls: still no button
        // straight after the row.
        let inset = TitleBarSlot.inset(side: side, width: width, prefer: .left, leftClear: 85,
                                       probe: bar(85...250, 1050...1512))
        #expect(inset == nil)
    }
}

/// While a window is being resized it is not measured again, so the last
/// answer has to hold up at the new width.
@Suite struct AutomaticSpotDuringResizeTests {
    private let side: CGFloat = 22
    private let size = CGSize(width: 1000, height: 600)

    private func entry(fromLeft: CGFloat) -> TitleBarSlotFinder.Entry {
        TitleBarSlotFinder.Entry(size: size, right: size.width - fromLeft - side, top: 5, leftClear: 82,
                                 sure: true, tries: 1, at: 0)
    }

    @Test func aButtonBesideTheTrafficLightsStaysBesideThem() {
        let found = entry(fromLeft: 82).spot(fixed: nil, width: 700, side: side)
        #expect(found.map { 700 - $0.right - side } == 82)
    }

    @Test func aButtonNearTheRightEdgeKeepsToIt() {
        let corner = TitleBarSlotFinder.Entry(size: size, right: 40, top: 5, sure: true, tries: 1, at: 0)
        #expect(corner.spot(fixed: nil, width: 700, side: side)?.right == 40)
    }

    @Test func aWindowNarrowedPastTheButtonHidesItUntilMeasured() {
        #expect(entry(fromLeft: 300).spot(fixed: nil, width: 310, side: side) == nil)
    }

    @Test func whereTheButtonIsReadsAsAPosition() {
        #expect(entry(fromLeft: 82).automatic(side: side) == BadgePosition(anchor: .left, distance: 82))
        let corner = TitleBarSlotFinder.Entry(size: size, right: 40, top: 5, sure: true, tries: 1, at: 0)
        #expect(corner.automatic(side: side) == BadgePosition(anchor: .right, distance: 40))
    }
}

/// The store build places the badge without asking the app about its title bar.
@Suite struct UnmeasuredSlotTests {
    private let side: CGFloat = 22

    private func spot(width: CGFloat, end: BadgeSide, fixed: BadgePosition? = nil) -> BadgeSpot? {
        TitleBarSlotFinder.unmeasuredEntry(size: CGSize(width: width, height: 400), end: end, badge: side, at: 0)
            .spot(fixed: fixed, width: width, side: side)
    }

    @Test func rightEndSitsInTheCorner() {
        #expect(spot(width: 600, end: .right) == BadgeSpot(right: TitleBarSlot.margin, top: BadgeSpot.fallbackTop))
    }

    @Test func leftEndSitsJustPastTheTrafficLights() {
        let found = spot(width: 600, end: .left)
        #expect(found.map { 600 - $0.right - side } == TitleBarSlot.leftExclusion)
        #expect(found?.top == BadgeSpot.fallbackTop)
    }

    @Test func aWindowTooNarrowForTheLeftEndGetsNoBadge() {
        #expect(spot(width: TitleBarSlot.leftExclusion + side - 1, end: .left) == nil)
    }

    @Test func isFinalSoNothingAsksAgain() {
        let entry = TitleBarSlotFinder.unmeasuredEntry(size: CGSize(width: 600, height: 400), end: .right,
                                                       badge: side, at: 5)
        #expect(TitleBarSlotFinder.nextMeasurement(for: entry, now: 5, dragging: false) == nil)
        #expect(!TitleBarSlotFinder.shouldMeasure(entry, now: 60, dragging: false))
    }
}

/// Whatever is along a title bar, the search finishes and never puts the
/// button over anything it was told about.
@Suite struct TitleBarSearchModelTests {
    @Test(arguments: 0..<200)
    func neverCoversAControlAndAlwaysEnds(seed: Int) {
        var random = SeededGenerator(seed: UInt64(seed))
        let side: CGFloat = 22
        let width = CGFloat(Int.random(in: 120...2000, using: &random))
        let leftClear: CGFloat = [72, 82, 92].randomElement(using: &random)!
        let prefer: BadgeSide = Bool.random(using: &random) ? .left : .right
        // Controls at least a sample apart wide, in points from the left edge.
        let controls = (0..<Int.random(in: 0...8, using: &random)).map { _ -> Range<CGFloat> in
            let start = CGFloat(Int.random(in: 0...Int(width), using: &random))
            return start..<start + CGFloat(Int.random(in: 4...120, using: &random))
        }
        let leftStart = Bool.random(using: &random) ? leftClear + CGFloat(Int.random(in: 0...300, using: &random)) : nil
        var asked = 0
        let inset = TitleBarSlot.inset(side: side, width: width, prefer: prefer, leftClear: leftClear,
                                       leftStart: leftStart) { x, _ in
            asked += 1
            return controls.contains { $0.contains(width - x) } ? .taken : .free
        }
        #expect(asked <= TitleBarSlot.maxProbes)
        guard let inset else { return }
        let button = (width - inset - side)...(width - inset)
        #expect(button.lowerBound >= leftClear)
        #expect(inset >= TitleBarSlot.margin)
        #expect(!controls.contains { $0.overlaps(button.lowerBound..<button.upperBound) })
    }
}

/// A window keeps its size when its title changes, as when TextEdit shows
/// another document in the same window, and a button placed after the old
/// title would cover the new one.
@Suite struct TitleChangeTests {
    typealias F = TitleBarSlotFinder
    private let size = CGSize(width: 800, height: 600)

    /// Measured at time 0 with the title "Untitled", the button at `right`.
    private func entry(right: CGFloat?) -> F.Entry {
        var e = F.Entry(size: size, right: right, sure: true, tries: 1, at: 0)
        e.named("Untitled", at: 0)
        return e
    }

    private let onLeft: CGFloat = 800 - 161 - 22
    private let atRight: CGFloat = 8

    @Test func aNewTitleThatHoldsIsMeasuredAgain() {
        var e = entry(right: onLeft)
        e.see(size, title: "November 7th Week — Suggested", at: 20)
        #expect(!F.shouldMeasure(e, now: 20.5, dragging: false), "not until it has held a moment")
        #expect(F.shouldMeasure(e, now: 20 + F.titleSettle, dragging: false))
        #expect(F.nextMeasurement(for: e, now: 20, dragging: false) == 20 + F.titleSettle)
    }

    @Test func aButtonAtTheRightIgnoresTitles() {
        var e = entry(right: atRight)
        e.see(size, title: "Something else", at: 20)
        #expect(!F.shouldMeasure(e, now: 60, dragging: false))
        #expect(F.nextMeasurement(for: e, now: 20, dragging: false) == nil)
    }

    @Test func notWhileTheButtonIsHeld() {
        var e = entry(right: onLeft)
        e.see(size, title: "Other", at: 20)
        #expect(!F.shouldMeasure(e, now: 60, dragging: true))
    }

    @Test func aTitleThatKeepsChangingIsMeasuredAtMostSoOften() {
        // Measured at 0; a new title every half second from then on.
        var e = entry(right: onLeft)
        var measured: [TimeInterval] = []
        var t: TimeInterval = 0
        while t < 120 {
            t += 0.5
            e.see(size, title: "Build \(Int(t * 2))", at: t)
            if F.shouldMeasure(e, now: t, dragging: false) {
                measured.append(t)
                e = F.Entry(size: size, right: onLeft, sure: true, tries: 1, at: t)
                e.named("Build \(Int(t * 2))", at: t)
            }
        }
        // It never holds for long enough.
        #expect(measured.isEmpty)
    }

    @Test func aTitleChangingNowAndThenIsMeasuredNoMoreThanEveryInterval() {
        var e = entry(right: onLeft)
        var measured: [TimeInterval] = []
        var t: TimeInterval = 0
        var title = 0
        while t < 120 {
            t += 0.25
            // A new title every 2 seconds, held in between.
            if Int(t * 4) % 8 == 0 { title += 1 }
            e.see(size, title: "Step \(title)", at: t)
            if F.shouldMeasure(e, now: t, dragging: false) {
                measured.append(t)
                e = F.Entry(size: size, right: onLeft, sure: true, tries: 1, at: t)
                e.named("Step \(title)", at: t)
            }
        }
        #expect(!measured.isEmpty)
        #expect(zip(measured, measured.dropFirst()).allSatisfy { $1 - $0 >= F.titleInterval })
    }

    @Test func theSameTitleChangesNothing() {
        var e = entry(right: onLeft)
        e.see(size, title: "Untitled", at: 20)
        #expect(!F.shouldMeasure(e, now: 60, dragging: false))
        #expect(F.nextMeasurement(for: e, now: 20, dragging: false) == nil)
    }
}

/// Some apps' hit test stops at a group even over one of its buttons, so the
/// group's children are searched for the one under the point.
@Suite struct ChildUnderPointTests {
    // A navigation row's buttons, in screen points.
    private let buttons = [
        CGRect(x: 120, y: 41, width: 90, height: 26),
        CGRect(x: 216, y: 41, width: 86, height: 26),
    ]

    @Test func findsTheButtonUnderThePoint() {
        #expect(TitleBarSlot.innermost(containing: CGPoint(x: 130, y: 55), in: buttons) == 0)
        #expect(TitleBarSlot.innermost(containing: CGPoint(x: 300, y: 50), in: buttons) == 1)
    }

    @Test func aPointBetweenButtonsIsOverNone() {
        #expect(TitleBarSlot.innermost(containing: CGPoint(x: 213, y: 55), in: buttons) == nil)
        #expect(TitleBarSlot.innermost(containing: CGPoint(x: 130, y: 70), in: buttons) == nil)
    }

    @Test func overlappingChildrenGiveTheSmallest() {
        // A backdrop spanning the row, listed before the button on it.
        let frames = [CGRect(x: 100, y: 36, width: 600, height: 36)] + buttons
        #expect(TitleBarSlot.innermost(containing: CGPoint(x: 130, y: 55), in: frames) == 1)
        #expect(TitleBarSlot.innermost(containing: CGPoint(x: 400, y: 55), in: frames) == 0)
    }
}
