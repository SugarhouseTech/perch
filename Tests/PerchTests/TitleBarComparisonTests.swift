import CoreGraphics
import Foundation
import Testing
@testable import Perch

@Suite struct PixelCheckTests {
    @Test func offUnlessSet() {
        let name = "PixelCheckTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defer { defaults.removePersistentDomain(forName: name) }
        #expect(PixelCheck.stored(in: defaults) == .off)
        defaults.set("shadow", forKey: PixelCheck.key)
        #expect(PixelCheck.stored(in: defaults) == .shadow)
        defaults.set("fallback", forKey: PixelCheck.key)
        #expect(PixelCheck.stored(in: defaults) == .fallback)
        defaults.set("sometimes", forKey: PixelCheck.key)
        #expect(PixelCheck.stored(in: defaults) == .off)
    }
}

@Suite struct TitleBarComparisonTests {
    private func compare(first: CGFloat?? = nil, ax: CGFloat?, pixel: CGFloat?, own: CGFloat? = nil,
                         covers: Bool? = false, lookFailed: Bool = false) -> TitleBarComparison {
        TitleBarComparison(app: "com.example.app", width: 800, side: .left, axFirst: first ?? ax, axFinal: ax,
                           axTries: 2, axControls: 3, axTop: 5, axCovers: covers, pixel: pixel, pixelTop: 6,
                           lookFailed: lookFailed, own: own)
    }

    @Test(arguments: [
        (CGFloat?(161), CGFloat?(163), "same"),
        (161, 175, "differ"),
        (nil, 161, "ax-none"),
        (161, nil, "pixel-none"),
        (nil, nil, "same"),
    ])
    func verdict(ax: CGFloat?, pixel: CGFloat?, expected: String) {
        #expect(compare(ax: ax, pixel: pixel).verdict == expected)
    }

    @Test func aFailedLookSaysSo() {
        #expect(compare(ax: 161, pixel: nil, lookFailed: true).verdict == "look-failed")
    }

    @Test func aLazyAppsFirstAnswerIsComparedToo() {
        // Discord-like: Accessibility first saw nothing and took the corner,
        // then found the controls; the capture had them from the start.
        let c = compare(first: .some(770), ax: 600, pixel: 602)
        #expect(c.firstVerdict == "differ")
        #expect(c.verdict == "same")
    }

    @Test func anAppWithItsOwnPositionIsComparedWithThatPosition() {
        let c = compare(ax: nil, pixel: 600, own: 598)
        #expect(c.verdict == "same")
        #expect(compare(ax: nil, pixel: 200, own: 598).verdict == "differ")
    }

    private func field(_ c: TitleBarComparison, _ column: String) -> String {
        c.fields[TitleBarComparison.columns.firstIndex(of: column)!]
    }

    @Test func aRowHasEveryColumnAndNoTitle() {
        let c = compare(ax: 161, pixel: 163)
        #expect(c.fields.count == TitleBarComparison.columns.count)
        #expect(field(c, "app") == "com.example.app")
        #expect(field(c, "ax_first") == "161" && field(c, "ax_final") == "161")
        #expect(field(c, "ax_covers") == "no" && field(c, "pixel") == "163")
    }

    @Test func noneIsWrittenAsADash() {
        let c = compare(ax: nil, pixel: nil, covers: nil)
        #expect(field(c, "ax_final") == "-" && field(c, "ax_covers") == "-" && field(c, "pixel") == "-")
    }
}

@Suite struct LookFallbackTests {
    typealias F = TitleBarSlotFinder
    private let size = CGSize(width: 800, height: 600)

    @Test func aSearchThatFoundNoSpotGivesWay() {
        let failed = F.Entry(size: size, right: nil, sure: false, tries: 4, at: 0)
        #expect(F.prefersLook(over: failed))
    }

    @Test func aSearchThatNamedNoControlGivesWay() {
        // What a lazily built tree answers first: everything free, the corner.
        let empty = F.Entry(size: size, right: 8, sure: false, known: [], tries: 1, at: 0)
        #expect(F.prefersLook(over: empty))
    }

    @Test func aSearchThatFoundControlsStands() {
        let found = F.Entry(size: size, right: 120, sure: true, known: [8, 12, 16], tries: 1, at: 0)
        #expect(!F.prefersLook(over: found))
    }

    @Test func anAppWithItsOwnPositionStands() {
        let own = F.Entry(size: size, right: nil, sure: true, probed: false, tries: 1, at: 0)
        #expect(!F.prefersLook(over: own))
        #expect(!F.prefersLook(over: own, covers: true))
    }

    /// Word names some of its toolbar but not its AutoSave switch, and the
    /// button landed on the switch.
    @Test func aSearchThatPutTheButtonOnSomethingDrawnGivesWay() {
        let found = F.Entry(size: size, right: 120, sure: true, known: [8, 12, 16], tries: 1, at: 0)
        #expect(F.prefersLook(over: found, covers: true))
    }
}

@Suite struct CoversTests {
    typealias F = TitleBarSlotFinder
    /// Something drawn from 100 to 129, marked busy with the pixels' 2pt margin.
    private var busy: [Bool] {
        (0..<400).map { $0 >= 100 - TitleBarPixels.margin && $0 < 130 + TitleBarPixels.margin }
    }

    @Test(arguments: [
        (CGFloat(110), true),
        (90, true),
        (78, false),  // ends where the drawing starts: only the margin is touched
        (130, false), // starts where it ends
        (300, false),
    ])
    func covers(x: CGFloat, expected: Bool) {
        #expect(F.covers(busy, at: x, side: 22) == expected)
    }

    @Test func aSpotPastTheCaptureCoversNothing() {
        #expect(!F.covers(busy, at: 390, side: 22))
        #expect(!F.covers(busy, at: -30, side: 22))
    }
}

@Suite struct TSVLogTests {
    @Test func aTabOrLineBreakInAFieldCannotBreakTheColumns() {
        #expect(TSVLog.row(["a\tb", "c\nd", "e"]) == "a b\tc d\te\n")
    }
}
