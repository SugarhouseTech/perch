import Foundation
import Testing
@testable import Perch

@Suite struct ToolbarSearchTests {

    @Test func freeRightCornerWinsWithinTheProbeBound() {
        var probes: [(CGFloat, CGFloat)] = []
        let inset = TitleBarSlot.inset(side: 22, width: 1000) { x, y in
            probes.append((x, y))
            return .free
        }

        #expect(inset == TitleBarSlot.margin)
        // The center samples and four edge checks should stay cheap at the corner.
        #expect(probes.count <= 11)
        #expect(Set(probes.map { $0.1 }) == Set([-11, 0, 11]))
    }

    @Test func distantControlDoesNotDislodgeAFreeRightCorner() {
        let inset = TitleBarSlot.inset(side: 22, width: 1200) { x, _ in
            (500...540).contains(x) ? .taken : .free
        }

        #expect(inset == TitleBarSlot.margin)
    }

    @Test func leftPassKeepsTrafficLightRegionClear() {
        let width: CGFloat = 1200
        var rightAsked = 0
        var leftAsked = 0
        let inset = TitleBarSlot.inset(side: 22, width: width) { x, y in
            if x <= 400 {
                rightAsked += 1
                // The center looks clear, but the top edge keeps hitting a
                // control. This spends the first pass's entire probe allowance.
                return y < 0 ? .taken : .free
            }
            leftAsked += 1
            return .free
        }

        #expect(rightAsked == TitleBarSlot.maxProbes / 2)
        #expect(leftAsked > 0)
        #expect(inset == 1104)
        if let inset {
            #expect(width - inset - 22 >= TitleBarSlot.leftExclusion)
        }
    }

    @Test func centerLineChecksBadgeEndpointsAndInteriorSamples() {
        let inset = TitleBarSlot.inset(side: 22, width: 800) { x, _ in
            // The anchored center grid reaches x=16 between the badge endpoints.
            x == 16 ? .taken : .free
        }

        #expect(inset == 32)
    }

    @Test func upperOrLowerEdgeCollisionRejectsCandidate() {
        let inset = TitleBarSlot.inset(side: 22, width: 800) { x, y in
            x == 30 && y == -11 ? .taken : .free
        }

        #expect(inset == 44)
    }

    @Test func opaqueHitsOnBothSidesStopAfterTwoPerPass() {
        var rightUnknowns = 0
        var leftUnknowns = 0
        let inset = TitleBarSlot.inset(side: 22, width: 1200) { x, _ in
            if x <= 400 {
                rightUnknowns += 1
                return .unknown
            }
            leftUnknowns += 1
            return .unknown
        }

        #expect(rightUnknowns == 2)
        #expect(leftUnknowns == 2)
        #expect(inset == nil)
    }

    @Test func probeBudgetIsSharedAcrossBothPassesAndRows() {
        var asked = 0
        _ = TitleBarSlot.inset(side: 22, width: 4000) { _, _ in
            asked += 1
            return .taken
        }

        #expect(asked <= TitleBarSlot.maxProbes)
    }

    @Test func anOpaqueRightSideCanStillHaveAUsableLeftSlot() {
        let inset = TitleBarSlot.inset(side: 22, width: 920) { x, _ in
            x <= 400 ? .unknown : .free
        }
        #expect(inset == 824)
    }

    @Test func aTimedOutAppIsAskedOnlyOnce() {
        var probes = 0
        let inset = TitleBarSlot.inset(side: 22, width: 920) { _, _ in
            probes += 1
            return .failed
        }
        #expect(inset == nil)
        #expect(probes == 1)
    }
}
