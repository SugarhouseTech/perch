import CoreGraphics
import Testing
@testable import Perch

@Suite struct PreviousInsetTests {
    private let side: CGFloat = 22

    @Test func keepsPreviousSpotWhenItsFootprintIsClear() {
        let previous = BadgeSpot(right: 240, top: 14)
        var points: [(CGFloat, CGFloat)] = []
        let found = TitleBarSlot.inset(side: side, width: 700, prefer: .right,
                                       previous: previous, top: 9) { x, y in
            points.append((x, y))
            return .free
        }
        #expect(found == previous.right)
        #expect(!points.isEmpty)
        #expect(Set(points.map { $0.1 }) == [-6, 5, 16])
    }

    @Test func keepsPreviousSpotWhenTheProbeIsInconclusive() {
        let previous = BadgeSpot(right: 240, top: 14)
        let found = TitleBarSlot.inset(side: side, width: 700, prefer: .right,
                                       previous: previous, top: 9) { _, _ in .unknown }
        #expect(found == previous.right)
    }

    @Test func positiveObstructionFallsBackToTheNormalSearch() {
        let previous = BadgeSpot(right: 240, top: 14)
        let found = TitleBarSlot.inset(side: side, width: 700, prefer: .right,
                                       previous: previous, top: 9) { x, y in
            if y == previous.top - 9, (previous.right...previous.right + side).contains(x) { return .taken }
            return .free
        }
        #expect(found != previous.right)
        #expect(found == TitleBarSlot.margin)
    }

    @Test func rejectsPreviousSpotOutsideCurrentBounds() {
        let previous = BadgeSpot(right: 240, top: 14)
        let found = TitleBarSlot.inset(side: side, width: 250, prefer: .right,
                                       previous: previous, top: 9) { _, _ in .free }
        #expect(found == TitleBarSlot.margin)
    }

    @Test func previousValidationRespectsTheProbeLimit() {
        var asked = 0
        let previous = BadgeSpot(right: 1000, top: 9)
        _ = TitleBarSlot.inset(side: side, width: 4000, prefer: .right,
                               previous: previous, top: 9) { _, _ in
            asked += 1
            return .taken
        }
        #expect(asked <= TitleBarSlot.maxProbes)
    }

    @Test func aTimeoutKeepsTheButtonWithoutMoreQueries() {
        var probes = 0
        let spot = BadgeSpot(right: 250, top: 6)
        let result = TitleBarSlot.inset(side: side, width: 700, previous: spot) { _, _ in
            probes += 1
            return .failed
        }
        #expect(probes == 1)
        #expect(result == spot.right)
    }

    @Test func aGrowingTitleCanDisplaceTheButton() {
        let spot = BadgeSpot(right: 578, top: 6)
        let result = TitleBarSlot.inset(side: side, width: 700, prefer: .left,
                                        leftStart: 180, previous: spot) { _, _ in .free }
        #expect(result.map { 700 - $0 - side >= 180 } == true)
    }

    @Test func aPressOnlyDefersWorkThatWasAlreadyNeeded() {
        typealias Finder = TitleBarSlotFinder
        var e = Finder.Entry(size: CGSize(width: 600, height: 400), right: 480, sure: true, tries: 1, at: 0)
        e.holdUntil = 10
        #expect(Finder.nextMeasurement(for: e, now: 9, dragging: false) == nil)
        e.see(e.size, title: "New", at: 5)
        #expect(!Finder.shouldMeasure(e, now: 9, dragging: false))
        #expect(Finder.nextMeasurement(for: e, now: 9, dragging: false) == 10)
        #expect(Finder.shouldMeasure(e, now: 10, dragging: false))
        #expect(!Finder.shouldMeasure(e, now: 10, dragging: true))
    }

    @Test func aCollisionCanChangeHeightWithoutChangingTheInset() {
        let old = BadgeSpot(right: TitleBarSlot.margin, top: 20)
        var retained = false
        let right = TitleBarSlot.inset(side: side, width: 700, previous: old, top: 4,
                                       onRetain: { retained = true }) { _, y in y > 12 ? .taken : .free }
        #expect(right == old.right)
        #expect(!retained)
        // The second search must not resurrect the rejected height when
        // it combines the answer with the previous measurement.
        let earlier = TitleBarSlotFinder.Entry(size: CGSize(width: 700, height: 400), right: old.right,
                                               top: 4, besideTop: old.top, sure: false, tries: 1, retained: true, at: 0)
        #expect(earlier.rememberedNeighbour(at: right, top: 4) == nil)
    }

    @Test func aNeighbourOnlyAppliesToTheSameToolbarLineAndInset() {
        let earlier = TitleBarSlotFinder.Entry(size: CGSize(width: 700, height: 400), right: 80,
                                               top: 5, besideTop: 8, sure: false, tries: 1, at: 0)
        #expect(earlier.rememberedNeighbour(at: 80, top: 5) == 8)
        #expect(earlier.rememberedNeighbour(at: 80, top: 6) == 8)
        #expect(earlier.rememberedNeighbour(at: 80, top: 15) == nil)
        #expect(earlier.rememberedNeighbour(at: 100, top: 5) == nil)
    }

    @Test func aMinuteOfResizingAndStallsOnlyMeasuresOncePerPause() {
        typealias Finder = TitleBarSlotFinder
        var entry = Finder.Entry(size: CGSize(width: 700, height: 400), right: 550, sure: true, tries: 1, at: 0)
        var measures = 0
        for frame in 0..<3600 {
            let now = Double(frame) / 60
            let step = min(frame % 360, 179)
            let width = CGFloat(701 + step + (frame / 360) % 2)
            let size = CGSize(width: width, height: 400)
            entry.see(size, at: now)
            if frame % 360 == 180 { entry.holdUntil = now + Finder.settle }
            guard Finder.shouldMeasure(entry, now: now, dragging: false) else { continue }
            let old = entry.spot(fixed: nil, width: width, side: side)
            let next = Finder.failedLook(size: size, end: .left, badge: side, probing: true,
                                         previous: old, at: now)
            #expect(next.spot(fixed: nil, width: width, side: side) == BadgeSpot(right: width - 150, top: 4))
            entry = next
            measures += 1
        }
        #expect(measures == 10)
        #expect(Finder.nextMeasurement(for: entry, now: 60, dragging: false) == nil)
    }

    @Test func onlyASettledSpotIsKept() {
        typealias Finder = TitleBarSlotFinder
        func entry(sure: Bool = false, grew: Bool = false, topFound: Bool = true, tries: Int,
                   retained: Bool = false) -> Finder.Entry {
            Finder.Entry(size: CGSize(width: 700, height: 400), right: 590, sure: sure, grew: grew,
                         topFound: topFound, tries: tries, retained: retained, at: 0)
        }
        // The first guesses about an app still building its tree are replaced.
        for tries in 1..<Finder.maxTries { #expect(!entry(tries: tries).isWorthKeeping) }
        #expect(!entry(grew: true, tries: Finder.maxTries).isWorthKeeping)
        #expect(entry(tries: Finder.maxTries).isWorthKeeping)
        #expect(entry(sure: true, tries: 1).isWorthKeeping)
        // A height that was only a fallback is never kept.
        #expect(!entry(sure: true, topFound: false, tries: 1).isWorthKeeping)
        // A settled spot carried through a resize stays put during its retries.
        #expect(entry(topFound: false, tries: 1, retained: true).isWorthKeeping)
    }

    @Test func aFailedFirstLookIsNotKeptButAKeptSpotIs() {
        typealias Finder = TitleBarSlotFinder
        let size = CGSize(width: 700, height: 400)
        let first = Finder.failedLook(size: size, end: .left, badge: side, probing: true, previous: nil, at: 0)
        #expect(!first.isWorthKeeping)
        let kept = Finder.failedLook(size: size, end: .left, badge: side, probing: true,
                                     previous: BadgeSpot(right: 500, top: 15), at: 0)
        #expect(kept.isWorthKeeping)
    }

    @Test func aChangingTitleCannotRestartEveryAccessibilityRetry() {
        typealias Finder = TitleBarSlotFinder
        let size = CGSize(width: 800, height: 400)
        var entry: Finder.Entry?
        var measures = 0
        // A perched window in its own app gets a pass every half second.
        // Its title changes on every pass and its app never names a control.
        for tick in 0..<120 {
            let now = Double(tick) / 2
            let title = "Progress \(tick)"
            entry?.see(size, title: title, at: now)
            guard Finder.shouldMeasure(entry, now: now, dragging: false) else { continue }
            let probe = Finder.nextProbe(after: entry, size: size, title: title)
            #expect(probe.earlier == nil)
            entry = Finder.Entry(size: size, right: 600, sure: false, tries: probe.tries, at: now)
            entry?.named(title, at: now)
            measures += 1
        }
        #expect(measures == Finder.maxTries, "Measured \(measures) times in 120 passes")
        // A stable new title still gets a fresh search once it has settled.
        entry?.see(size, title: "Done", at: 60)
        #expect(Finder.shouldMeasure(entry, now: 61, dragging: false))
        #expect(Finder.nextProbe(after: entry, size: size, title: "Done").tries == 1)
    }
}
