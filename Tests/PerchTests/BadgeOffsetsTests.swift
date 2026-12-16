import CoreGraphics
import Foundation
import Testing
@testable import Perch

/// A defaults suite of its own for one test, removed when it ends.
private func withDefaults(_ body: (UserDefaults) -> Void) {
    let suite = "BadgeOffsetsTests-\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: suite)!
    defer { defaults.removePersistentDomain(forName: suite) }
    body(defaults)
}

private func right(_ distance: Double, top: Double? = nil) -> BadgePosition {
    BadgePosition(anchor: .right, distance: distance, top: top)
}

private func left(_ distance: Double, top: Double? = nil) -> BadgePosition {
    BadgePosition(anchor: .left, distance: distance, top: top)
}

private func across(_ percent: Double, top: Double? = nil) -> BadgePosition {
    BadgePosition(anchor: .across, distance: percent, top: top)
}

@Suite struct BadgeOffsetsStoreTests {

    @Test func builtInDistancesAreThereFromTheStart() {
        withDefaults { defaults in
            #expect(BadgeOffsets.all(in: defaults) == BadgeOffsets.builtIn.mapValues { right($0) })
        }
    }

    @Test func anAppCanBeAddedChangedAndRemoved() {
        withDefaults { defaults in
            BadgeOffsets.set(right(120), for: "a", in: defaults)
            #expect(BadgeOffsets.all(in: defaults)["a"] == right(120))
            BadgeOffsets.set(left(90, top: 14), for: "a", in: defaults)
            #expect(BadgeOffsets.all(in: defaults)["a"] == left(90, top: 14))
            BadgeOffsets.set(right(60), for: "a", in: defaults)
            #expect(BadgeOffsets.all(in: defaults)["a"] == right(60), "back to the right, and the height forgotten")
            BadgeOffsets.set(left(90, top: 14), for: "a", in: defaults)
            BadgeOffsets.remove("a", in: defaults)
            #expect(BadgeOffsets.all(in: defaults)["a"] == nil)
            BadgeOffsets.set(right(70), for: "a", in: defaults)
            #expect(BadgeOffsets.all(in: defaults)["a"] == right(70), "nothing of the removed one comes back")
        }
    }

    @Test func aBuiltInCanBeChangedRemovedAndAddedBack() {
        withDefaults { defaults in
            let id = "com.hnc.Discord"
            BadgeOffsets.set(left(100), for: id, in: defaults)
            #expect(BadgeOffsets.all(in: defaults)[id] == left(100))
            BadgeOffsets.remove(id, in: defaults)
            #expect(BadgeOffsets.all(in: defaults)[id] == nil, "a removed built-in stays removed")
            BadgeOffsets.set(right(90), for: id, in: defaults)
            #expect(BadgeOffsets.all(in: defaults)[id] == right(90))
        }
    }

    @Test func distancesSavedBeforeEdgesExistedStillMeanTheRightEdge() {
        withDefaults { defaults in
            defaults.set(["md.obsidian": 40], forKey: BadgeOffsets.key)
            #expect(BadgeOffsets.all(in: defaults)["md.obsidian"] == right(40))
        }
    }

    @Test func storedValuesOutsideTheRangesArePulledIn() {
        withDefaults { defaults in
            defaults.set(["a": ["anchor": "right", "distance": 5_000.0, "top": 500.0],
                          "b": ["anchor": "left", "distance": -3.0, "top": -9.0],
                          "c": Double.nan], forKey: BadgeOffsets.key)
            let all = BadgeOffsets.all(in: defaults)
            #expect(all["a"]?.distance == BadgeOffsets.range.upperBound)
            #expect(all["a"]?.top == BadgeOffsets.topRange.upperBound)
            #expect(all["b"]?.distance == BadgeOffsets.range.lowerBound)
            #expect(all["b"]?.top == BadgeOffsets.topRange.lowerBound)
            #expect(all["c"]?.distance == BadgeOffsets.range.lowerBound)
        }
    }

    @Test func oneBadValueDoesNotLoseTheOthers() {
        withDefaults { defaults in
            defaults.set(["a": 120, "b": "oops", "c": ["anchor": "left", "distance": 60.5, "top": 12],
                          "e": ["anchor": "up", "distance": 10], "f": ["anchor": "left"]], forKey: BadgeOffsets.key)
            BadgeOffsets.set(right(70), for: "d", in: defaults)
            let all = BadgeOffsets.all(in: defaults)
            #expect(all["a"] == right(120))
            #expect(all["c"] == left(61, top: 12))
            #expect(all["d"] == right(70))
            #expect(all["b"] == nil)
            #expect(all["e"] == nil, "an anchor that is not one")
            #expect(all["f"] == nil, "no distance")
        }
    }

    @Test(arguments: [right(40), right(40, top: 12), left(90), left(90, top: 0), across(72.35), across(50, top: 20)])
    func whatIsStoredReadsBackTheSame(position: BadgePosition) {
        #expect(BadgePosition(stored: position.stored) == position)
    }

    @Test func aPlainPositionIsStoredAsTheNumberItAlwaysWas() {
        #expect(right(40).stored as? Double == 40)
    }

    @Test func anAddedAppStartsWhereTheButtonAlreadyIs() {
        #expect(BadgeOffsets.starting(for: "a", automatic: nil) == right(BadgeOffsets.range.lowerBound))
        #expect(BadgeOffsets.starting(for: "a", automatic: right(143.6)) == right(144))
        #expect(BadgeOffsets.starting(for: "a", automatic: left(82)) == left(82))
        #expect(BadgeOffsets.starting(for: "com.hnc.Discord", automatic: left(82)) == right(90))
    }
}

@Suite struct BadgeAppSwitchTests {

    @Test func anAppCanShowItsButtonOnlyWhenPinned() {
        withDefaults { defaults in
            #expect(BadgeOffsets.onlyWhenPinned(in: defaults).isEmpty)
            BadgeOffsets.setOnlyWhenPinned(true, for: "a", in: defaults)
            BadgeOffsets.setOnlyWhenPinned(true, for: "a", in: defaults)
            #expect(BadgeOffsets.onlyWhenPinned(in: defaults) == ["a"])
            BadgeOffsets.setOnlyWhenPinned(false, for: "a", in: defaults)
            #expect(BadgeOffsets.onlyWhenPinned(in: defaults).isEmpty)
        }
    }

    @Test func removingAnAppShowsItsButtonAgain() {
        withDefaults { defaults in
            BadgeOffsets.set(right(50), for: "a", in: defaults)
            BadgeOffsets.setOnlyWhenPinned(true, for: "a", in: defaults)
            BadgeOffsets.remove("a", in: defaults)
            #expect(BadgeOffsets.onlyWhenPinned(in: defaults).isEmpty)
        }
    }

    @Test func placingAutomaticallyForgetsOnlyThePosition() {
        withDefaults { defaults in
            BadgeOffsets.set(right(50), for: "a", in: defaults)
            BadgeOffsets.setIgnored(true, for: "a", in: defaults)
            BadgeOffsets.placeAutomatically(at: .right, for: "a", in: defaults)
            #expect(BadgeOffsets.all(in: defaults)["a"] == nil)
            #expect(BadgeOffsets.sides(in: defaults) == ["a": .right])
            #expect(BadgeOffsets.ignored(in: defaults) == ["a"], "the app's other settings stay")
            // A built-in position goes too, and stays gone.
            BadgeOffsets.placeAutomatically(at: .left, for: "md.obsidian", in: defaults)
            #expect(BadgeOffsets.all(in: defaults)["md.obsidian"] == nil)
            #expect(BadgeOffsets.sides(in: defaults) == ["a": .right, "md.obsidian": .left])
            // Removing the app forgets its side as well.
            BadgeOffsets.remove("a", in: defaults)
            #expect(BadgeOffsets.sides(in: defaults) == ["md.obsidian": .left])
        }
    }

    @Test func everyAppWithASettingIsListedUntilRemoved() {
        withDefaults { defaults in
            let before = BadgeOffsets.settingsSnapshot(in: defaults).configuredApps
            BadgeOffsets.setIgnored(true, for: "a", in: defaults)
            BadgeOffsets.setPauseApp(true, for: "b", in: defaults)
            BadgeOffsets.setSide(.right, for: "c", in: defaults)
            BadgeOffsets.set(right(50), for: "d", in: defaults)
            #expect(BadgeOffsets.settingsSnapshot(in: defaults).configuredApps == before.union(["a", "b", "c", "d"]))
            for id in ["a", "b", "c", "d"] { BadgeOffsets.remove(id, in: defaults) }
            #expect(BadgeOffsets.settingsSnapshot(in: defaults).configuredApps == before)
        }
    }

    @Test func onlyWhenPinnedAloneKeepsAnAppInTheRulesList() {
        withDefaults { defaults in
            BadgeOffsets.setOnlyWhenPinned(true, for: "a", in: defaults)
            let snapshot = BadgeOffsets.settingsSnapshot(in: defaults)
            #expect(snapshot.onlyWhenPinned == ["a"])
            #expect(snapshot.configuredApps.contains("a"))

            BadgeOffsets.remove("a", in: defaults)
            #expect(!BadgeOffsets.settingsSnapshot(in: defaults).configuredApps.contains("a"))
        }
    }

    @Test(arguments: [BadgeSide.left, .right])
    func addingAnAppUsesAutomaticPlacementAndKeepsOtherRules(currentSide: BadgeSide) {
        withDefaults { defaults in
            BadgeOffsets.set(left(70), for: "other", in: defaults)
            BadgeOffsets.setIgnored(true, for: "another", in: defaults)
            defaults.set(currentSide.rawValue, forKey: BadgeSide.key)

            BadgeOffsets.addApp("new", currentSide: BadgeSide.stored(in: defaults), in: defaults)

            #expect(BadgeOffsets.all(in: defaults)["new"] == nil)
            #expect(BadgeOffsets.sides(in: defaults)["new"] == currentSide)
            #expect(BadgeOffsets.all(in: defaults)["other"] == left(70))
            #expect(BadgeOffsets.ignored(in: defaults) == ["another"])

            let laterGlobalSide: BadgeSide = currentSide == .left ? .right : .left
            defaults.set(laterGlobalSide.rawValue, forKey: BadgeSide.key)
            #expect(BadgeOffsets.placement(for: "new", offsets: BadgeOffsets.all(in: defaults),
                                           sides: BadgeOffsets.sides(in: defaults),
                                           everyApp: BadgeSide.stored(in: defaults)) == .automatic(currentSide))
        }
    }

    @Test func addingAnAppDoesNotReplaceARuleAddedAfterTheMenuOpened() {
        withDefaults { defaults in
            BadgeOffsets.setSide(.left, for: "new", in: defaults)

            BadgeOffsets.addApp("new", currentSide: .right, in: defaults)

            #expect(BadgeOffsets.all(in: defaults)["new"] == nil)
            #expect(BadgeOffsets.sides(in: defaults)["new"] == .left)
        }
    }

    @Test func addingARemovedBuiltInDoesNotRestoreItsFixedPosition() {
        withDefaults { defaults in
            let id = "com.hnc.Discord"
            BadgeOffsets.remove(id, in: defaults)

            BadgeOffsets.addApp(id, currentSide: .right, in: defaults)

            #expect(BadgeOffsets.all(in: defaults)[id] == nil)
            #expect(BadgeOffsets.sides(in: defaults)[id] == .right)
        }
    }

    @Test(arguments: [
        // A position wins; otherwise the app's own side, then every app's.
        (true, BadgeSide?.none, ButtonPlacement.custom),
        (true, .right, .custom),
        (false, .right, .automatic(.right)),
        (false, nil, .automatic(.left)),
    ])
    func placementComesFromPositionThenSide(positioned: Bool, own: BadgeSide?, expected: ButtonPlacement) {
        let offsets = positioned ? ["a": right(50)] : [:]
        let sides = own.map { ["a": $0] } ?? [:]
        #expect(BadgeOffsets.placement(for: "a", offsets: offsets, sides: sides, everyApp: .left) == expected)
    }
}

@Suite struct BadgePositionTests {

    /// Traffic lights ending 80pt from the left edge.
    let lights: CGFloat = 80

    @Test(arguments: [
        // Against the right edge, and further in.
        (right(8), 1000 as CGFloat, BadgeSpot(right: 8, top: 15) as BadgeSpot?),
        (right(300), 1000, BadgeSpot(right: 300, top: 15)),
        // From the left: beside the traffic lights, at any width.
        (left(90), 1000, BadgeSpot(right: 1000 - 90 - 22, top: 15)),
        (left(90), 400, BadgeSpot(right: 400 - 90 - 22, top: 15)),
        // Just fits, from either edge.
        (right(898), 1000, BadgeSpot(right: 898, top: 15)),
        (left(970), 1000, BadgeSpot(right: 8, top: 15)),
        // A window narrowed since: over the traffic lights, or past the other edge.
        (right(899), 1000, nil),
        (right(300), 390, nil),
        (left(971), 1000, nil),
        (left(300), 320, nil),
        // From the left, but over the traffic lights at any width.
        (left(60), 1000, nil),
    ])
    func fitsOrLeavesItToTheAutomaticPlacement(position: BadgePosition, width: CGFloat, expected: BadgeSpot?) {
        #expect(position.spot(width: width, side: 22, leftClear: lights, automaticTop: 15) == expected)
    }

    @Test func aHeightOfItsOwnOverridesTheWindowButtonsLine() {
        #expect(right(40, top: 20).spot(width: 800, side: 22, leftClear: lights, automaticTop: 15)
                == BadgeSpot(right: 40, top: 20))
    }

    let window = CGRect(x: 100, y: 200, width: 1000, height: 600)

    @Test(arguments: [
        // Within a quarter of the width of an edge: that edge's group.
        (CGPoint(x: 1000, y: 763), right(78, top: 15)),
        (CGPoint(x: 200, y: 763), left(100, top: 15)),
        (CGPoint(x: 349, y: 763), left(249, top: 15)),
        (CGPoint(x: 828, y: 763), right(250, top: 15)),
        // Further in: a share of the width, to the button's middle.
        (CGPoint(x: 589, y: 778), across(50, top: 0)),
        (CGPoint(x: 778, y: 760), across(68.9, top: 18)),
        // On the window buttons' line: kept to that line.
        (CGPoint(x: 1000, y: 764), right(78)),
    ])
    func aDroppedButtonIsAnchoredToWhatItIsNear(origin: CGPoint, expected: BadgePosition) {
        #expect(BadgePosition.dropped(at: origin, on: window, side: 22, automaticTop: 14) == expected)
    }

    @Test func onAVeryWideWindowTheEdgeGroupsStillEndWhereToolbarsDo() {
        // A quarter of 2400 would reach 600 in: 500 in is already the open middle.
        let wide = CGRect(x: 0, y: 0, width: 2400, height: 800)
        let middle = BadgePosition.dropped(at: CGPoint(x: 500, y: 763), on: wide, side: 22, automaticTop: nil)
        #expect(middle.anchor == .across)
        let near = BadgePosition.dropped(at: CGPoint(x: 300, y: 763), on: wide, side: 22, automaticTop: nil)
        #expect(near.anchor == .left)
    }

    @Test func aShareOfTheWidthKeepsItsShareAsTheWindowIsResized() {
        let position = across(75)
        #expect(position.spot(width: 1000, side: 22, leftClear: lights, automaticTop: 15)
                == BadgeSpot(right: 239, top: 15))
        #expect(position.spot(width: 600, side: 22, leftClear: lights, automaticTop: 15)
                == BadgeSpot(right: 139, top: 15))
    }

    @Test(arguments: [
        // Within the strip: where the pointer put it.
        (CGPoint(x: 600, y: 770), CGPoint(x: 600, y: 770) as CGPoint?),
        // Above the window, or below the strip: held at its edges.
        (CGPoint(x: 600, y: 900), CGPoint(x: 600, y: 778)),
        (CGPoint(x: 600, y: 300), CGPoint(x: 600, y: 746)),
        // Past the right edge, or onto the traffic lights.
        (CGPoint(x: 2000, y: 770), CGPoint(x: 1070, y: 770)),
        (CGPoint(x: 100, y: 770), CGPoint(x: 180, y: 770)),
        (CGPoint(x: CGFloat.nan, y: 770), nil),
    ])
    func aDraggedButtonStaysInTheTitleBarStrip(proposed: CGPoint, expected: CGPoint?) {
        #expect(BadgePosition.dragOrigin(proposed, on: window, side: 22, leftClear: lights)?.origin == expected)
    }

    @Test(arguments: [
        // Top 8pt (origin.y 770): within reach of the line at 15, snapped.
        (CGFloat(770), CGFloat(763), CGFloat(15) as CGFloat?),
        // Top 22pt: 7pt off, still held to it.
        (756, 763, 15),
        // Top 24pt: 9pt off, free of it, and nearer the control line at 30.
        (754, 748, 30),
        // Top 2pt: free of both.
        (776, 776, nil),
    ])
    func aDraggedButtonSnapsToTheNearestLine(proposedY: CGFloat, expectedY: CGFloat, line: CGFloat?) {
        let step = BadgePosition.dragOrigin(CGPoint(x: 600, y: proposedY), on: window, side: 22,
                                            leftClear: lights, lines: [15, 30])
        #expect(step?.origin.y == expectedY)
        #expect(step?.line == line)
    }

    @Test func aDropAgainstAFractionalClearanceStillFits() {
        let origin = BadgePosition.dragOrigin(CGPoint(x: 0, y: 770), on: window, side: 22, leftClear: 83.4)?.origin
        #expect(origin == CGPoint(x: 184, y: 770))
        let position = BadgePosition.dropped(at: origin!, on: window, side: 22, automaticTop: nil)
        #expect(position.spot(width: window.width, side: 22, leftClear: 83.4, automaticTop: 0) != nil)
    }

    @Test func aShareOfTheWidthRoundsTowardTheMiddleSoItStillFits() {
        let narrow = CGRect(x: 0, y: 0, width: 208, height: 400)
        let position = BadgePosition.dropped(at: CGPoint(x: 72, y: 364), on: narrow, side: 22, automaticTop: nil)
        #expect(position.anchor == .across)
        #expect(position.spot(width: 208, side: 22, leftClear: 72, automaticTop: 0) != nil)
        let mirrored = BadgePosition.dropped(at: CGPoint(x: 208 - 72 - 22, y: 364), on: narrow, side: 22,
                                             automaticTop: nil)
        #expect(mirrored.spot(width: 208, side: 22, leftClear: 8, automaticTop: 0) != nil)
    }

    @Test func aWindowTooNarrowCannotHaveItsButtonMoved() {
        let narrow = CGRect(x: 0, y: 0, width: 100, height: 300)
        #expect(BadgePosition.dragOrigin(.zero, on: narrow, side: 22, leftClear: lights) == nil)
    }

    /// Wherever it is dropped within the window, the button stays there:
    /// what is kept fits the window it was dropped on, at the same spot, to
    /// within the rounding of a share of the width.
    @Test func aDropAlwaysFitsWhereItWasDropped() {
        var random = SeededGenerator(seed: 17)
        for _ in 0..<2_000 {
            let width = CGFloat.random(in: 140...4000, using: &random).rounded()
            let frame = CGRect(x: CGFloat.random(in: -3000...3000, using: &random).rounded(),
                               y: CGFloat.random(in: -1000...2000, using: &random).rounded(),
                               width: width, height: 400)
            let lights = CGFloat.random(in: 72...96, using: &random)
            let lines = [CGFloat.random(in: 0...40, using: &random).rounded()]
            let proposed = CGPoint(x: CGFloat.random(in: frame.minX - 200...frame.maxX + 200, using: &random),
                                   y: CGFloat.random(in: frame.minY...frame.maxY + 100, using: &random))
            guard let origin = BadgePosition.dragOrigin(proposed, on: frame, side: 22, leftClear: lights,
                                                        lines: lines)?.origin else { continue }
            let position = BadgePosition.dropped(at: origin, on: frame, side: 22, automaticTop: lines[0])
            guard let spot = position.spot(width: width, side: 22, leftClear: lights, automaticTop: lines[0]) else {
                Issue.record("\(position) does not fit \(frame) where dropped at \(origin)")
                continue
            }
            #expect(abs(spot.right - (frame.maxX - origin.x - 22)) <= 0.5, "\(position) on \(frame) from \(origin)")
            #expect(spot.top == frame.maxY - origin.y - 22)
        }
    }
}

@Suite struct SnapGuideTests {
    @Test func theGuideReachesSixButtonsOutOnEachSideThroughTheMiddle() {
        let guide = SnapGuide.frame(around: CGRect(x: 500, y: 300, width: 22, height: 22))
        #expect(guide == CGRect(x: 500 - 4 - 132, y: 311, width: 22 + (4 + 132) * 2, height: 1))
    }
}
