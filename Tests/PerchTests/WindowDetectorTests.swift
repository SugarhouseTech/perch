import CoreGraphics
import Foundation
import Testing
@testable import Perch

@Suite struct FocusedWindowMatchingTests {
    private let first = CGRect(x: 20, y: 40, width: 500, height: 400)
    private let second = CGRect(x: 30, y: 70, width: 500, height: 400)

    private func window(_ id: CGWindowID, title: String = "zsh", bounds: CGRect,
                        pid: pid_t = 20, layer: Int = 0) -> [String: Any] {
        [
            kCGWindowNumber as String: id,
            kCGWindowName as String: title,
            kCGWindowBounds as String: bounds.dictionaryRepresentation as NSDictionary,
            kCGWindowOwnerPID as String: pid,
            kCGWindowLayer as String: layer
        ]
    }

    private func match(_ list: [[String: Any]], id: CGWindowID? = nil,
                       title: String? = "zsh", bounds: CGRect? = nil) -> CGWindowID? {
        WindowDetector.matchFocusedWindow(id: id, title: title, bounds: bounds,
                                          ownerPID: 20, ownerName: "Terminal", in: list)?.windowID
    }

    @Test func exactWindowIDWinsOverTitleAndBounds() {
        let list = [window(1, bounds: first), window(2, title: "Shell", bounds: second)]
        #expect(match(list, id: 2, bounds: first) == 2)
    }

    @Test func knownIDNeverFallsThroughToAnUnrelatedWindow() {
        let list = [window(1, bounds: first), window(2, bounds: first, layer: 3), window(3, bounds: first, pid: 99)]
        for id: CGWindowID in [2, 3, 4] {
            #expect(match(list, id: id, bounds: first) == nil)
        }
    }

    @Test func boundsDisambiguateDuplicateTitles() {
        let list = [window(1, bounds: first), window(2, bounds: second)]
        #expect(match(list, bounds: second) == 2)
        #expect(match(list) == nil)
    }

    @Test func conflictingEvidenceAndUnmatchedWindowsAreNotGuessed() {
        let list = [window(1, bounds: first), window(2, title: "Shell", bounds: second)]
        #expect(match(list, bounds: second) == nil)
        #expect(match([list[0]], bounds: second) == nil)
        #expect(match([list[0]], title: nil) == nil)
    }

    @Test func usesUniqueBoundsOrTitleWhenOtherEvidenceIsMissing() {
        #expect(match([window(1, title: "", bounds: first)], bounds: first) == 1)
        #expect(match([window(1, bounds: first), window(2, title: "Shell", bounds: second)]) == 1)
    }
}

/// The store build, which cannot ask an app for its focused window, takes the
/// app's front ordinary window from the window list.
@Suite struct FrontmostWindowTests {
    private let big = CGRect(x: 0, y: 0, width: 800, height: 600)

    private func window(_ id: CGWindowID, pid: pid_t = 20, layer: Int = 0,
                        alpha: Double = 1, bounds: CGRect? = nil) -> [String: Any] {
        [
            kCGWindowNumber as String: id,
            kCGWindowBounds as String: (bounds ?? big).dictionaryRepresentation as NSDictionary,
            kCGWindowOwnerPID as String: pid,
            kCGWindowLayer as String: layer,
            kCGWindowAlpha as String: alpha,
        ]
    }

    private func front(_ list: [[String: Any]]) -> CGWindowID? {
        WindowDetector.frontmostWindow(ownerPID: 20, ownerName: "Notes", in: list)?.windowID
    }

    @Test func takesTheAppsFrontOrdinaryWindow() {
        #expect(front([window(1, pid: 99), window(2), window(3)]) == 2)
    }

    enum Skipped: CaseIterable, Sendable { case otherApp, panelLayer, invisible, paletteSized }

    @Test(arguments: Skipped.allCases)
    func skipsWindowsNobodyMeansToPerch(kind: Skipped) {
        let skipped = switch kind {
        case .otherApp: window(1, pid: 99)
        case .panelLayer: window(1, layer: 3)
        case .invisible: window(1, alpha: 0)
        case .paletteSized: window(1, bounds: CGRect(x: 0, y: 0, width: 40, height: 300))
        }
        #expect(front([skipped, window(2)]) == 2)
    }

    @Test func noOrdinaryWindowIsNoAnswer() {
        #expect(front([]) == nil)
        #expect(front([window(1, layer: 8), window(2, pid: 4)]) == nil)
    }
}
