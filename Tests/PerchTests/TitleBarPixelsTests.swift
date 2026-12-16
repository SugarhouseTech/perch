import CoreGraphics
import Testing
@testable import Perch

/// A title bar drawn for the tests, one pixel to a point, as the store build
/// captures it: the traffic lights, then whatever else is asked for.
private struct DrawnBar {
    var width = 600
    var background: (CGFloat, CGFloat, CGFloat) = (0.96, 0.96, 0.96)
    /// The traffic lights' middle line, below the window's top edge.
    var lightsMidY: CGFloat? = 16
    /// Where the first light starts, from the left edge.
    var lightsX: CGFloat = 8
    /// Dark blocks, standing in for text and controls: x, y from the top, width, height.
    var blocks: [CGRect] = []
    /// Pixels left transparent at the top-left corner, as a rounded window's are.
    var roundedCorner = true

    var pixels: TitleBarPixels {
        let height = Int(TitleBarPixels.height)
        let ctx = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                            space: CGColorSpaceCreateDeviceRGB(),
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        // Drawing from the top, as the capture's rows run.
        ctx.translateBy(x: 0, y: CGFloat(height))
        ctx.scaleBy(x: 1, y: -1)
        ctx.setFillColor(red: background.0, green: background.1, blue: background.2, alpha: 1)
        if roundedCorner {
            ctx.addPath(CGPath(roundedRect: CGRect(x: 0, y: 0, width: width, height: height + 20),
                               cornerWidth: 12, cornerHeight: 12, transform: nil))
            ctx.fillPath()
        } else {
            ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
        }
        if let mid = lightsMidY {
            for (i, colour) in [(1.0, 0.37, 0.34), (1.0, 0.74, 0.18), (0.16, 0.78, 0.25)].enumerated() {
                ctx.setFillColor(red: colour.0, green: colour.1, blue: colour.2, alpha: 1)
                ctx.fillEllipse(in: CGRect(x: lightsX + CGFloat(i) * 20, y: mid - 6, width: 12, height: 12))
            }
        }
        ctx.setFillColor(gray: 0.25, alpha: 1)
        blocks.forEach { ctx.fill($0) }
        let data = ctx.data!.assumingMemoryBound(to: UInt8.self)
        return TitleBarPixels(width: width, height: height,
                              rgba: Array(UnsafeBufferPointer(start: data, count: width * height * 4)))
    }
}

@Suite struct TitleBarPixelsTests {
    private let side: CGFloat = 22

    @Test(arguments: [CGFloat(16), 26])
    func findsTheTrafficLightsLine(mid: CGFloat) {
        let lights = DrawnBar(lightsMidY: mid).pixels.trafficLights
        #expect(lights.map { abs($0.midY - mid) <= 1 } == true)
        // Three 12pt lights 20pt apart from 8pt in: the last ends at 60.
        #expect(lights.map { abs($0.maxX - 60) <= 1 } == true)
    }

    @Test func aWindowWithoutLightsHasNone() {
        #expect(DrawnBar(lightsMidY: nil).pixels.trafficLights == nil)
    }

    @Test func somethingFarFromTheCornerIsNotTheLights() {
        let bar = DrawnBar(lightsMidY: nil, blocks: [CGRect(x: 200, y: 10, width: 40, height: 12)])
        #expect(bar.pixels.trafficLights == nil)
    }

    @Test func theRoundedCornerIsNotSomethingThere() {
        let busy = DrawnBar(lightsMidY: nil).pixels.busyColumns(top: 0, side: side)
        #expect(!busy.contains(true))
    }

    @Test func aBlockMakesItsColumnsBusyWithAMargin() {
        let bar = DrawnBar(lightsMidY: nil, blocks: [CGRect(x: 100, y: 10, width: 30, height: 12)])
        let busy = bar.pixels.busyColumns(top: 5, side: side)
        #expect(busy[100] && busy[129])
        #expect(busy[98] && busy[131], "a margin, so points sampled 4pt apart cannot step over a thin stroke")
        #expect(!busy[90] && !busy[140])
    }

    @Test func somethingAboveOrBelowTheButtonIsNotInTheWay() {
        // A toolbar row under the title bar, like TextEdit's formatting bar.
        let bar = DrawnBar(lightsMidY: nil, blocks: [CGRect(x: 100, y: 42, width: 300, height: 12)])
        #expect(!bar.pixels.busyColumns(top: 5, side: side).contains(true))
    }

    @Test func aFlatPanelOfAnotherColourIsNotInTheWay() {
        // A sidebar reaching the top of the window: only its edge is a line.
        var bar = DrawnBar(lightsMidY: nil)
        bar.blocks = []
        let pixels = bar.pixels
        var rgba = pixels.rgba
        for y in 0..<pixels.height {
            for x in 0..<200 where rgba[(y * pixels.width + x) * 4 + 3] == 255 {
                rgba[(y * pixels.width + x) * 4] = 220
                rgba[(y * pixels.width + x) * 4 + 1] = 225
                rgba[(y * pixels.width + x) * 4 + 2] = 230
            }
        }
        let busy = TitleBarPixels(width: pixels.width, height: pixels.height, rgba: rgba).busyColumns(top: 5, side: side)
        #expect(busy[200])
        #expect(!busy[100] && !busy[300])
    }

    @Test func checkingOneButtonAgreesWithSearchingTheWholeBar() {
        let pixels = DrawnBar(width: 220, blocks: [
            CGRect(x: 88, y: 4, width: 1, height: 13),
            CGRect(x: 170, y: 32, width: 50, height: 16)
        ]).pixels
        for top: CGFloat in [0, 5.5, 17, 32] {
            let busy = pixels.busyColumns(top: top, side: side)
            for x in stride(from: CGFloat(-24), through: 224, by: 0.5) {
                let expected = TitleBarSlotFinder.covers(busy, at: x, side: side)
                #expect(pixels.coversEdge(at: x, top: top, side: side) == expected)
            }
        }
    }

    @Test func aShortBufferReadsAsNothing() {
        #expect(TitleBarPixels(width: 600, height: 56, rgba: [1, 2, 3]).trafficLights == nil)
    }
}

/// The whole placement from a captured title bar, as the store build does it.
@Suite struct LookedSlotTests {
    private let side: CGFloat = 22

    private func entry(_ bar: DrawnBar, prefer: BadgeSide = .left) -> TitleBarSlotFinder.Entry {
        TitleBarSlotFinder.lookedEntry(bar.pixels, size: CGSize(width: bar.width, height: 400), prefer: prefer,
                                       badge: side, at: 0)
    }

    private func fromLeft(_ e: TitleBarSlotFinder.Entry, width: Int = 600) -> CGFloat? {
        e.spot(fixed: nil, width: CGFloat(width), side: side).map { CGFloat(width) - $0.right - side }
    }

    @Test func linesUpWithTheLightsAndKeepsTheirGap() {
        let e = entry(DrawnBar(lightsMidY: 26))
        #expect(e.top == 26 - side / 2)
        // Lights end at 60: their own gap past that, but never nearer than the usual clearance.
        #expect(e.leftClear == TitleBarSlot.leftClear(zoomRight: 60))
        #expect(fromLeft(e).map { $0 >= e.leftClear && $0 < e.leftClear + TitleBarSlot.step } == true)
    }

    @Test func stepsPastATitleBesideTheLights() {
        // A title from 82 to 140, as macOS 27 draws one.
        let e = entry(DrawnBar(blocks: [CGRect(x: 82, y: 10, width: 58, height: 12)]))
        #expect(fromLeft(e).map { $0 >= 140 + TitleBarSlot.controlGap } == true)
    }

    @Test func followsALongTitleBesideTheLightsPastTheMiddle() {
        // A title from 82 to 330 on a 600pt window: words a space apart.
        let words = stride(from: CGFloat(82), to: 330, by: 50).map { CGRect(x: $0, y: 10, width: 46, height: 12) }
        let left = fromLeft(entry(DrawnBar(blocks: words)))
        #expect(left.map { $0 >= 328 + TitleBarSlot.controlGap && $0 < 328 + TitleBarSlot.controlGap + 2 * TitleBarSlot.step } == true)
    }

    @Test func fitsBetweenControls() {
        let bar = DrawnBar(blocks: [CGRect(x: 80, y: 6, width: 24, height: 20), CGRect(x: 160, y: 6, width: 24, height: 20)])
        let left = fromLeft(entry(bar))
        #expect(left.map { $0 >= 104 + TitleBarSlot.controlGap && $0 + side <= 160 } == true)
    }

    @Test func atTheRightAvoidsTheCornerButtons() {
        let bar = DrawnBar(blocks: [CGRect(x: 560, y: 6, width: 30, height: 20)])
        let spot = entry(bar, prefer: .right).spot(fixed: nil, width: 600, side: side)
        #expect(spot.map { 600 - $0.right <= 560 } == true)
    }

    @Test func noLightsKeepsTheUsualHeightAndClearance() {
        let e = entry(DrawnBar(lightsMidY: nil))
        #expect(e.top == BadgeSpot.fallbackTop)
        #expect(e.leftClear == TitleBarSlot.leftExclusion)
    }

    /// An app with a position of its own needs only the height. Recorded as
    /// such, or the finder would take it for a search still to be done and
    /// look again on every pass.
    @Test func anAppWithItsOwnPositionGetsOnlyTheHeight() {
        let looked = TitleBarSlotFinder.lookedEntry(DrawnBar(lightsMidY: 26).pixels, size: CGSize(width: 600, height: 400),
                                                    prefer: .left, badge: side, probing: false, at: 0)
        #expect(!looked.probed && looked.right == nil && looked.top == 26 - side / 2)
        let guessed = TitleBarSlotFinder.unmeasuredEntry(size: CGSize(width: 600, height: 400), end: .left, badge: side,
                                                         probing: false, at: 0)
        #expect(!guessed.probed && guessed.right == nil)
        let own = BadgePosition(anchor: .left, distance: 200)
        #expect(looked.spot(fixed: own, width: 600, side: side) == BadgeSpot(right: 378, top: 15))
    }

    @Test func focusAndPerchingKeepTheSameSpotWhenControlsHide() throws {
        let bar = DrawnBar(lightsMidY: 26, blocks: [CGRect(x: 82, y: 10, width: 70, height: 20)])
        let original = try #require(entry(bar).spot(fixed: nil, width: 600, side: side))
        let hidden = DrawnBar(lightsMidY: nil).pixels
        var previous = original
        for i in 1...8 {
            let next = TitleBarSlotFinder.lookedEntry(i.isMultiple(of: 2) ? bar.pixels : hidden,
                size: CGSize(width: 600, height: 400), prefer: .left, badge: side, previous: previous, at: Double(i))
            let spot = try #require(next.spot(fixed: nil, width: 600, side: side))
            previous = BadgePlacement.scaledSpot(spot, windowWidth: 600, overlayWidth: 600, side: side)
            #expect(previous == original)
        }
    }

    @Test func aVisibleControlAtTheOldHeightDisplacesTheRobin() {
        let old = BadgeSpot(right: 420, top: 24)
        let blocked = DrawnBar(blocks: [CGRect(x: 165, y: 34, width: 10, height: 10)])
        let next = TitleBarSlotFinder.lookedEntry(blocked.pixels, size: CGSize(width: 600, height: 400),
                                                  prefer: .left, badge: side, previous: old, at: 1)
        #expect(next.spot(fixed: nil, width: 600, side: side) != old)
    }

    @Test func resizeKeepsTheNearEdgeAndTimeoutKeepsTheResult() throws {
        let old = entry(DrawnBar(blocks: [CGRect(x: 82, y: 10, width: 70, height: 12)]))
        let wide = CGSize(width: 850, height: 400)
        let resized = try #require(old.spot(fixed: nil, width: wide.width, side: side))
        #expect(wide.width - resized.right - side == fromLeft(old))
        let next = TitleBarSlotFinder.failedLook(size: wide, end: .left, badge: side, probing: true,
                                                 previous: resized, at: 2)
        #expect(next.spot(fixed: nil, width: wide.width, side: side) == resized)
        #expect(TitleBarSlotFinder.nextMeasurement(for: next, now: 20, dragging: false) == nil)
        let manual = BadgePosition(anchor: .right, distance: 40, top: 3)
        #expect(next.spot(fixed: manual, width: wide.width, side: side) == BadgeSpot(right: 40, top: 3))
    }

    @Test func aWindowCaughtHalfDrawnIsLookedAtAgainAndCorrected() throws {
        typealias Finder = TitleBarSlotFinder
        let size = CGSize(width: 600, height: 400)
        func look(_ bar: DrawnBar, after old: Finder.Entry?, at now: Double) -> Finder.Entry {
            let keep = old?.isWorthKeeping ?? false
            return Finder.lookedEntry(bar.pixels, size: size, prefer: .left, badge: side,
                                      previous: keep ? old?.spot(fixed: nil, width: 600, side: side) : nil,
                                      line: old?.lineForNextLook,
                                      looks: Finder.looks(after: old), at: now)
        }
        // At first a placeholder title and the lights in a plain title bar's
        // place; then the real toolbar.
        let early = DrawnBar(blocks: [CGRect(x: 82, y: 10, width: 90, height: 12)])
        let drawn = DrawnBar(lightsMidY: 26)
        var e = look(early, after: nil, at: 0)
        var looks = 1, now = 0.0
        while let due = Finder.nextMeasurement(for: e, now: now, dragging: false) {
            now = due
            e = look(drawn, after: e, at: now)
            looks += 1
        }
        #expect(looks == Finder.maxLooks)
        #expect(now < 1.5)
        #expect(e.isWorthKeeping)
        #expect(e.spot(fixed: nil, width: 600, side: side) == entry(drawn).spot(fixed: nil, width: 600, side: side))
    }

    @Test func aTitleThatKeepsChangingDoesNotAddLooks() {
        typealias Finder = TitleBarSlotFinder
        let size = CGSize(width: 600, height: 400), pixels = DrawnBar().pixels
        var e: Finder.Entry?
        var looks = 0
        // A minute of a title changing ten times a second.
        for tick in 0..<600 {
            let now = Double(tick) / 10
            e?.see(size, title: "\(tick)", at: now)
            guard Finder.shouldMeasure(e, now: now, dragging: false) else { continue }
            var next = Finder.lookedEntry(pixels, size: size, prefer: .left, badge: side,
                                          looks: Finder.looks(after: e), at: now)
            next.named("\(tick)", at: now)
            e = next
            looks += 1
        }
        #expect(looks == Finder.maxLooks)
    }

    @Test func aTitleChangeDuringCaptureDoesNotLaunchAnotherCaptureAtEveryCompletion() {
        typealias Finder = TitleBarSlotFinder
        let size = CGSize(width: 600, height: 400)
        var e = Finder.Entry(size: size, right: 500, sure: false, tries: 1, at: 0)
        e.named("Starting", at: 0)
        var requests = 0
        // A slow capture spans the next update of a perched progress window.
        for tick in 1...120 {
            let now = Double(tick) / 2
            let requested = e.seenTitle
            let due = Finder.shouldMeasure(e, now: now, dragging: false)
            e.see(size, title: "Progress \(tick)", at: now + 0.5)
            guard due else { continue }
            requests += 1
            let accepted = e.acceptsLook(size: size, title: requested, probing: true, at: now + 0.5)
            #expect(!accepted)
        }
        #expect(requests == 1, "Requested \(requests) stale captures")
        #expect(Finder.nextMeasurement(for: e, now: 60.5, dragging: false) == nil)
        #expect(Finder.shouldMeasure(e, now: 62, dragging: false))
    }

    @Test func aDiscardedLookWaitsForQuietWithoutHoldingUpAResize() {
        typealias Finder = TitleBarSlotFinder
        let size = CGSize(width: 600, height: 400)
        var e = Finder.Entry(size: size, right: 500, sure: false, tries: 1, at: 0)
        e.see(size, title: "Changed", at: 1)
        let accepted = e.acceptsLook(size: size, title: nil, probing: true, at: 1)
        #expect(!accepted)
        let due = 1 + Finder.titleSettle
        #expect(Finder.nextMeasurement(for: e, now: 1, dragging: false) == due)
        #expect(!Finder.shouldMeasure(e, now: due - 0.01, dragging: false))
        #expect(Finder.shouldMeasure(e, now: due, dragging: false))
        e.see(CGSize(width: 800, height: 400), title: "Changed again", at: 3)
        #expect(Finder.nextMeasurement(for: e, now: 3, dragging: false) == 3 + Finder.settle)
    }

    @Test(arguments: [false, true])
    func aMovedToolbarIsRecognizedAfterItsButtonsWereHiddenOrTimedOut(timeout: Bool) throws {
        typealias Finder = TitleBarSlotFinder
        let original = entry(DrawnBar(lightsMidY: 16))
        let size = original.size
        let spot = try #require(original.spot(fixed: nil, width: size.width, side: side))
        let missing = timeout
            ? Finder.failedLook(size: size, end: .left, badge: side, probing: true, previous: spot, at: 1)
            : Finder.lookedEntry(DrawnBar(lightsMidY: nil).pixels, size: size, prefer: .left,
                                 badge: side, previous: spot, line: original.top, at: 1)
        let kept = try #require(missing.spot(fixed: nil, width: size.width, side: side))
        #expect(kept == spot)
        let moved = Finder.lookedEntry(DrawnBar(lightsMidY: 26).pixels, size: size, prefer: .left,
                                       badge: side, previous: kept, line: missing.lineForNextLook, at: 2)
        #expect(moved.spot(fixed: nil, width: size.width, side: side)?.top == 15)
    }

    @Test func aSettledSpotIsNotKeptOnceTheTitleBarsLineMoves() {
        let old = BadgeSpot(right: 400, top: 5)
        func top(line: CGFloat) -> CGFloat? {
            TitleBarSlotFinder.lookedEntry(DrawnBar(lightsMidY: 26).pixels, size: CGSize(width: 600, height: 400),
                                           prefer: .left, badge: side, previous: old, line: line, at: 1)
                .spot(fixed: nil, width: 600, side: side)?.top
        }
        #expect(top(line: 5) != old.top)
        #expect(top(line: 15) == old.top)
    }

    @Test func isFinal() {
        let e = entry(DrawnBar())
        #expect(TitleBarSlotFinder.nextMeasurement(for: e, now: 5, dragging: false) == nil)
        #expect(!TitleBarSlotFinder.shouldMeasure(e, now: 60, dragging: false))
    }
}


@Suite struct TitleBarPixelsFromImageTests {
    /// A capture at twice the points, as on a Retina display, read one pixel to a point.
    @Test func aRetinaCaptureIsReadAtOnePixelToAPoint() {
        let ctx = CGContext(data: nil, width: 1200, height: 112, bitsPerComponent: 8, bytesPerRow: 0,
                            space: CGColorSpaceCreateDeviceRGB(),
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.setFillColor(gray: 0.96, alpha: 1)
        ctx.fill(CGRect(x: 0, y: 0, width: 1200, height: 112))
        ctx.setFillColor(gray: 0.2, alpha: 1)
        // 200 to 240 points across, 10 to 22 points down: rows count from the bottom here.
        ctx.fill(CGRect(x: 400, y: 112 - 44, width: 80, height: 24))
        let pixels = TitleBarPixels(ctx.makeImage()!, width: 600, height: 56)!
        let busy = pixels.busyColumns(top: 5, side: 22)
        #expect(busy[200] && busy[239])
        #expect(!busy[190] && !busy[250])
    }
}
