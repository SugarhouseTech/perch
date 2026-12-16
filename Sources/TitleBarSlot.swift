import AppKit
import ApplicationServices

/// Where along a window's title bar a pin badge can sit without covering one
/// of the window's own controls.
///
/// The badge belongs in the top-right corner, but plenty of apps keep a
/// button there: Safari's tab overview, Chrome's tab search, Finder's search
/// field. So before placing it, ask the app what lies under each spot along the
/// title bar, starting at the right and then trying the left, and take a spot clear
/// of anything clickable.
nonisolated enum TitleBarSlot {

    /// What lies under one point of the title bar.
    enum Probe {
        /// Title text, toolbar background, the window itself: safe to cover.
        case free
        /// A button, field, tab or other control.
        case taken
        /// A hit that could not be classified as safe background.
        case unknown
        /// The app did not answer. Stop asking it.
        case failed
    }

    /// Distance from the window's right edge to the badge when nothing is in the way.
    static let margin: CGFloat = 8
    /// Spacing between the points asked about.
    static let step: CGFloat = 4
    /// Keep badges clear of the traffic-light buttons at the left edge.
    static let leftExclusion: CGFloat = 72
    /// Clear space between the badge and a control it was moved past: about
    /// the space between the traffic lights themselves.
    static let controlGap: CGFloat = 12
    /// How far in from its first end the automatic search looks.
    static let endReach: CGFloat = 400
    /// How far past the traffic lights' clearance a title beside them may
    /// start: a saved document's 18pt icon and the space after it.
    static let titleIndent: CGFloat = 28
    /// How far past a title the search from the left looks for room, even
    /// beyond `endReach` or the middle.
    static let afterTitle: CGFloat = 16
    /// How far past where it starts the search from the left may step over
    /// controls: a sidebar toggle, or a pair of small buttons. Further than
    /// that it is crossing a row of toolbar controls, and a gap after them
    /// sits among controls, or on one Accessibility does not report.
    static let leftPass: CGFloat = 48
    /// Never ask more than this many points about one window, across all rows.
    static let maxProbes = 64

    private struct Sample: Hashable {
        let x: CGFloat
        let y: CGFloat
    }

    /// Distances are measured from the right edge. Look first at the
    /// preferred end, as far as the middle of the title bar, then across the
    /// rest from the other end. A nil result leaves the toolbar clear.
    ///
    /// - Parameters:
    ///   - leftClear: how far from the left edge the badge must start, to
    ///     keep clear of the traffic lights: see `leftClear(zoomRight:)`.
    ///   - leftStart: where a search from the left begins, if further in:
    ///     see `leftStart(leftClear:title:)`. Only where it begins: with no
    ///     room on the left, the search from the right may still come back
    ///     as far as `leftClear`.
    ///   - previous: the button's last position, adjusted to the current width.
    ///   - top: the height at which a new search would probe the toolbar.
    ///   - onRetain: keep the old height too. A new search can return the
    ///     same horizontal position at a different height.
    static func inset(side: CGFloat, width: CGFloat, prefer: BadgeSide = .right,
                      leftClear: CGFloat = leftExclusion, leftStart: CGFloat? = nil,
                      previous: BadgeSpot? = nil, top: CGFloat = 0,
                      onRetain: () -> Void = {},
                      probe: (CGFloat, CGFloat) -> Probe) -> CGFloat? {
        guard side > 0, width >= leftClear + side + margin else { return nil }
        /// The last candidate whose left side is at least `fromLeft` in.
        func candidate(fromLeft: CGFloat) -> Int { Int(((width - fromLeft - side - margin) / step).rounded(.down)) }
        let last = candidate(fromLeft: leftClear)
        let leftBegin = max(leftStart ?? leftClear, leftClear)
        let leftFirst = candidate(fromLeft: leftBegin)
        let endLimit = min(width / 2, endReach)
        let rightEnd = min(last, Int(((endLimit - side - margin) / step).rounded(.down)))
        // From the left, past a title, a little further than that if need be:
        // a button that follows its title is better than one that jumps to
        // the far end when the title grows past the middle.
        let leftReach = max(endLimit, (leftStart ?? 0) + side + afterTitle)
        let leftEnd = max(0, Int(((width - leftReach - margin) / step).rounded(.up)))

        // Check the middle line at four-point intervals and both ends of
        // the upper and lower edges to catch controls off the middle line.
        let across = Array(stride(from: CGFloat.zero, to: side, by: step)) + [side]
        let corners = [-side / 2, side / 2].flatMap { y in
            [Sample(x: 0, y: y), Sample(x: side, y: y)]
        }
        var memo: [Sample: Probe] = [:]
        var appFailed = false
        var rowOnLeft = false
        var firstUnsearched = 0
        var lastUnsearched = last

        // Only a definite obstruction displaces a button the user has seen.
        // Probe at its actual height and share the search budget and answers.
        if let previous, previous.right.isFinite, previous.top.isFinite, previous.top >= 0,
           previous.right >= margin, width - previous.right - side >= leftBegin {
            let footprint = across.map { Sample(x: $0, y: 0) } + corners
            var obstructed = false
            for offset in footprint {
                let point = Sample(x: previous.right + offset.x, y: previous.top - top + offset.y)
                guard memo.count < maxProbes else { break }
                let answer = probe(point.x, point.y)
                memo[point] = answer
                if answer == .taken { obstructed = true; break }
                if answer == .failed { break }
            }
            if !obstructed {
                onRetain()
                return previous.right
            }
        }

        func scan(from start: Int, through end: Int, fromRight: Bool, limit: Int) -> CGFloat? {
            let row = fromRight ? Array(across.reversed()) : across
            // The button keeps `controlGap` clear of the controls on the side
            // it came from, so that strip is looked at too: a control met at
            // one sampled point may reach past it, and the jump past that
            // point would otherwise land right against the control's end.
            // Not over the traffic lights, whose clearance already includes
            // the gap, nor into the margin at the right edge.
            let gap = (fromRight ? stride(from: -step, through: -controlGap, by: -step)
                                 : stride(from: side + step, through: side + controlGap, by: step))
                .map { Sample(x: $0, y: 0) }
            let footprint = row.map { Sample(x: $0, y: 0) } + corners + gap
            var index = start
            var unknown = 0
            candidates: while fromRight ? index <= end : index >= end {
                let inset = margin + CGFloat(index) * step
                for offset in footprint {
                    let point = Sample(x: inset + offset.x, y: offset.y)
                    if offset.x > side, point.x > width - leftClear { continue }
                    if offset.x < 0, point.x < margin { continue }
                    let answer: Probe
                    if let known = memo[point] {
                        answer = known
                    } else {
                        guard memo.count < limit else { return nil }
                        answer = probe(point.x, point.y)
                        memo[point] = answer
                    }
                    switch answer {
                    case .free:
                        continue
                    case .failed:
                        appFailed = true
                        return nil
                    case .unknown:
                        unknown += 1
                        if unknown >= 2 { return nil }
                    case .taken:
                        break
                    }
                    // Every candidate still covering this point also fails.
                    // Always at least one candidate on, so the search ends.
                    if fromRight {
                        index = max(index + 1, Int(((point.x + controlGap - margin) / step).rounded(.down)) + 1)
                        firstUnsearched = index
                    } else if width - point.x - leftBegin > leftPass {
                        rowOnLeft = true
                        return nil
                    } else {
                        // Coming in from the left, the control passed is
                        // usually the traffic lights: leave a gap like theirs
                        // rather than butting up against the zoom button.
                        index = min(index - 1, Int(((point.x - controlGap - side - margin) / step).rounded(.down)))
                        lastUnsearched = index
                    }
                    continue candidates
                }
                return inset
            }
            return nil
        }

        switch prefer {
        case .right:
            if let right = scan(from: 0, through: rightEnd, fromRight: true, limit: maxProbes / 2) {
                return right
            }
            guard !appFailed else { return nil }
            return scan(from: last, through: firstUnsearched, fromRight: false, limit: maxProbes)
        case .left:
            if let left = scan(from: leftFirst, through: leftEnd, fromRight: false, limit: maxProbes / 2) {
                return left
            }
            guard !appFailed else { return nil }
            // Past a row of controls on the left, only the right end will do.
            return scan(from: 0, through: rowOnLeft ? min(lastUnsearched, rightEnd) : lastUnsearched,
                        fromRight: true, limit: maxProbes)
        }
    }

    /// Where to start looking from the left: past the window's title when it
    /// begins right beside the traffic lights, as macOS 27 draws titles, so
    /// the button follows the title instead of covering its first letters. A
    /// saved document's icon comes first, so the title may start up to
    /// `titleIndent` further in. A title anywhere else (centred, after a
    /// sidebar) or a toolbar's height (a toolbar's title area, not the text)
    /// changes nothing.
    ///
    /// - Parameter title: the title's frame, from the window's top-left corner.
    static func leftStart(leftClear: CGFloat, title: CGRect?) -> CGFloat {
        guard let title, title.width > 0, title.height <= 30,
              title.minX >= leftClear - 8, title.minX <= leftClear + titleIndent else { return leftClear }
        return title.maxX + controlGap
    }

    /// The same from a capture's busy columns: the first thing drawn past
    /// the traffic lights, running until a gap as wide as `controlGap`, wider
    /// than the space between words, is taken for the title.
    static func leftStart(leftClear: CGFloat, busy: [Bool]) -> CGFloat {
        let first = max(0, Int(leftClear - 8))
        guard first < busy.count, let start = busy[first...].firstIndex(of: true) else { return leftClear }
        var end = start, free = 0
        for x in start..<busy.count {
            if busy[x] { end = x; free = 0 } else { free += 1 }
            if free >= Int(controlGap) { break }
        }
        return leftStart(leftClear: leftClear,
                         title: CGRect(x: CGFloat(start), y: 0, width: CGFloat(end + 1 - start), height: 1))
    }

    /// How far from the window's left edge a badge must start: `controlGap`
    /// past the zoom button, whose right edge is `zoomRight` in from the
    /// left. Toolbar windows space their traffic lights wider than plain
    /// ones. Never nearer than `leftExclusion`, and an edge reported
    /// somewhere odd is ignored.
    static func leftClear(zoomRight: CGFloat?) -> CGFloat {
        guard let zoomRight, zoomRight.isFinite, zoomRight > 20, zoomRight < 140 else { return leftExclusion }
        return max(leftExclusion, zoomRight + controlGap)
    }

    /// Whether an element with no press action is still a button: a small
    /// image or group with a label, as SwiftUI makes of a tappable icon
    /// (Superwhisper's search). Unlabelled ones are decoration.
    static func looksLikeIconButton(role: String, label: String, size: CGSize) -> Bool {
        guard role == kAXImageRole || role == kAXGroupRole, !label.isEmpty else { return false }
        return size.width > 0 && size.width <= 44 && size.height > 0 && size.height <= 44
    }

    /// Of the frames given, the index of the smallest one containing `point`.
    /// The smallest, as an app may list a backdrop behind the controls on it.
    static func innermost(containing point: CGPoint, in frames: [CGRect]) -> Int? {
        frames.indices.filter { frames[$0].contains(point) }
            .min { frames[$0].width * frames[$0].height < frames[$1].width * frames[$1].height }
    }

    /// How far a control may be from the badge's side and still count as
    /// the one it sits beside.
    static let besideGap: CGFloat = 12

    /// Of the points a control was found under, as distances from the right
    /// edge, the one nearest either side of a badge at `inset`, if any is
    /// close enough for the badge to read as sitting beside it.
    static func neighbour(of inset: CGFloat, side: CGFloat, controls: some Collection<Int>) -> Int? {
        let gaps = controls.compactMap { distance -> (Int, CGFloat)? in
            let d = CGFloat(distance)
            let gap = d < inset ? inset - d : d - inset - side
            return gap >= 0 && gap <= besideGap ? (distance, gap) : nil
        }
        return gaps.min { $0.1 < $1.1 }?.0
    }

    /// How many points across the title bar are asked about for the line its
    /// controls share, on a window whose app has a position of its own.
    static let barSamples = 8

    /// Where to ask, from the window's left edge: `barSamples` points spread
    /// evenly between the traffic lights' clearance and the right margin.
    static func barSamplePoints(width: CGFloat, leftClear: CGFloat) -> [CGFloat] {
        let end = width - margin
        guard end > leftClear else { return [] }
        let spacing = (end - leftClear) / CGFloat(barSamples)
        return (0..<barSamples).map { leftClear + spacing * (CGFloat($0) + 0.5) }
    }

    /// The badge's top edge for its middle to line up with the line most of
    /// `controls` (frames measured from the window's top edge) are centred
    /// on. An app that draws its own tall bar centres its controls lower than
    /// the traffic lights. Ties go to the higher line. With no control to go
    /// by, the middle of `toolbar`: a SwiftUI app's toolbar answers for the
    /// buttons drawn under it, which are centred in it.
    static func barTop(controls: some Sequence<CGRect>, toolbar: CGRect? = nil, side: CGFloat) -> CGFloat? {
        let tops = controls.compactMap { BadgeSpot.top(beside: $0.minY, height: $0.height, side: side) }
        let counts = Dictionary(tops.map { ($0, 1) }, uniquingKeysWith: +)
        return counts.max { ($0.value, -$0.key) < ($1.value, -$1.key) }?.key
            ?? toolbar.flatMap { BadgeSpot.top(beside: $0.minY, height: $0.height, side: side, maxHeight: 64) }
    }
}

/// Finds and remembers a clear spot for the badge on each window, asking the
/// window's app through Accessibility.
///
/// An answer that saw no control at all is only provisional. Chromium and
/// Electron apps (Chrome, Discord, Slack, VS Code) build the accessibility
/// tree for their web content lazily: the first question only wakes it, and
/// the buttons appear a moment later. Until then every point along the title
/// bar looks free. So such an answer is asked again a few times, further apart
/// each time, before it is believed. A slow app that times out gets the same
/// treatment.
///
/// The tree also fills in piece by piece, and flickers while it does: a
/// freshly started Discord has answered nothing, then only its help button
/// (which put the badge between that and the inbox button beside it), then
/// nothing again, the whole tree only seconds after the first question. No
/// single answer from such an app can be trusted to be whole, so it is asked
/// the full number of times, a few seconds in all, and the badge keeps clear
/// of every control any of the answers named.
final class TitleBarSlotFinder {

    nonisolated struct Entry {
        /// The size measured, and the answer for it.
        let size: CGSize
        let right: CGFloat?
        let top: CGFloat
        /// The badge's top edge when lined up with the app's controls rather
        /// than the close button, as some apps draw their toolbar lower than
        /// the traffic lights: the control beside the spot the search found,
        /// or, for an app with a position of its own, the line most of the
        /// title bar's controls share. A placed badge uses only the first; a
        /// dragged one snaps to either.
        let besideTop: CGFloat?
        /// Where the badge may start from the left edge, past the traffic
        /// lights. Found with the close button (`topFound`).
        let leftClear: CGFloat
        /// The app named a control the first time it was asked at this size
        /// and answered every question: the spot is final.
        let sure: Bool
        /// Points along the title bar, as distances from the right edge, that
        /// any answer at this size named a control under. The badge keeps
        /// clear of all of them.
        let known: Set<Int>
        /// The last answer named a control the ones before it had not: the
        /// app is still filling in its tree.
        let grew: Bool
        /// The title bar was searched for controls. Not when the app has a
        /// distance of its own: only the height was measured.
        let probed: Bool
        /// The height came from the close button, not a fallback, so a
        /// retry at the same size need not look for it again.
        let topFound: Bool
        /// How many times this size has been measured.
        let tries: Int
        /// The spot was kept from an earlier settled answer.
        let retained: Bool
        let measuredAt: TimeInterval
        var usedAt: TimeInterval
        /// The click hands the position from one panel to another. Defer
        /// measurements already due until that handoff has settled.
        var holdUntil: TimeInterval = 0
        /// The size the window last had, and since when. A window that has
        /// not held still is not measured yet.
        var seenSize: CGSize
        var seenSince: TimeInterval
        /// When the window first left the measured size, if it has.
        var driftSince: TimeInterval?
        /// The window's title when measured, the one it last had, and since
        /// when: see `titleDue`.
        private(set) var title: String?
        private(set) var seenTitle: String?
        private(set) var titleSince: TimeInterval = 0
        private(set) var staleLookSince: TimeInterval?

        init(size: CGSize, right: CGFloat?, top: CGFloat = BadgeSpot.corner.top, besideTop: CGFloat? = nil,
             leftClear: CGFloat = TitleBarSlot.leftExclusion, sure: Bool, known: Set<Int> = [], grew: Bool = false,
             probed: Bool = true, topFound: Bool = true, tries: Int, retained: Bool = false, at now: TimeInterval) {
            self.size = size
            self.right = right
            self.top = top
            self.besideTop = besideTop
            self.leftClear = leftClear
            self.sure = sure
            self.known = known
            self.grew = grew
            self.probed = probed
            self.topFound = topFound
            self.tries = tries
            self.retained = retained
            measuredAt = now
            usedAt = now
            seenSize = size
            seenSince = now
        }

        /// A failed search leaves the toolbar clear. A position set for the app
        /// applies immediately while it fits, including when a previous
        /// automatic search found no room.
        func spot(fixed: BadgePosition?, width: CGFloat, side: CGFloat) -> BadgeSpot? {
            if let spot = fixed?.spot(width: width, side: side, leftClear: leftClear, automaticTop: top) {
                return spot
            }
            return automatic(side: side)?.spot(width: width, side: side, leftClear: leftClear,
                                               automaticTop: besideTop ?? top)
        }

        /// Whether the next measurement should keep this spot unless something
        /// is in its way. Not while the app is still being asked: its first
        /// answers are guesses, at a guessed height, that the later tries are
        /// there to correct. Nor when the window's buttons were never found.
        var isWorthKeeping: Bool {
            retained || (topFound && (sure || tries >= TitleBarSlotFinder.triesAllowed(self)))
        }

        /// A capture can miss the traffic lights or time out while the
        /// button stays put. Its retained height still tells the next look
        /// where the toolbar used to be.
        var lineForNextLook: CGFloat? {
            if topFound { return top }
            return retained ? (besideTop ?? top) : nil
        }

        /// A retry skips known occupied points, so it may not see the
        /// control beside the button a second time. A retained height
        /// came from the old button itself and says nothing about a neighbour.
        func rememberedNeighbour(at inset: CGFloat?, top newTop: CGFloat) -> CGFloat? {
            guard !retained, inset == right, !TitleBarSlotFinder.lineMoved(from: top, to: newTop) else { return nil }
            return besideTop
        }

        /// Where the search put the button, measured from the nearer edge.
        /// A window being resized is not asked again until it settles, and
        /// meanwhile the button keeps that distance: one beside the traffic
        /// lights stays beside them rather than riding along with the right
        /// edge and jumping back when the drag ends.
        func automatic(side: CGFloat) -> BadgePosition? {
            guard probed, let right else { return nil }
            return BadgePosition.nearerEdge(right: right, width: size.width, side: side)
        }

        /// Record the title the window had when measured.
        mutating func named(_ title: String?, at now: TimeInterval) {
            self.title = title
            seenTitle = title
            titleSince = now
        }

        /// If a title changes during capture, the provisional spot is
        /// still overdue. Wait for quiet before asking again or every
        /// discarded capture can immediately start another.
        mutating func acceptsLook(size: CGSize, title: String?, probing: Bool, at now: TimeInterval) -> Bool {
            guard seenSize == size, probed == probing else { return false }
            guard seenTitle != title else { return true }
            if staleLookSince == nil { staleLookSince = now }
            return false
        }

        /// When a new title will be worth measuring again for, if it will.
        /// Only for a button found at the left, where macOS 27 draws a title
        /// and the button may sit after it; only once the title has held for
        /// `titleSettle`, and no more often than `titleInterval`, as some
        /// titles never stop changing (a terminal's, a page loading).
        fileprivate var titleDue: TimeInterval? {
            guard seenTitle != title, let right, right > size.width / 2 else { return nil }
            return max(titleSince + TitleBarSlotFinder.titleSettle, measuredAt + TitleBarSlotFinder.titleInterval)
        }

        /// Note the window's current size and title.
        mutating func see(_ current: CGSize, title currentTitle: String? = nil, at now: TimeInterval) {
            if currentTitle != seenTitle {
                seenTitle = currentTitle
                titleSince = now
            }
            usedAt = now
            if current != seenSize {
                seenSize = current
                seenSince = now
                staleLookSince = nil
            }
            if current == size {
                driftSince = nil
            } else if driftSince == nil {
                driftSince = now
            }
        }
    }

    /// How many times a provisional answer is asked again before it is kept,
    /// about two seconds in all.
    nonisolated static let maxTries = 4
    /// The same for an app still filling in its tree when that runs out,
    /// about seven seconds in all.
    nonisolated static let maxTriesWhileGrowing = 6
    /// How many times a window new to the store build is looked at, about a
    /// second in all: the first look often catches it half drawn.
    nonisolated static let maxLooks = 3
    /// Remember this many windows; the least recently used is forgotten.
    nonisolated static let capacity = 32
    /// A resized window is measured once its size has held this long, so an
    /// animated resize (a window manager, zoom, tiling) is measured once at
    /// the end rather than at every step.
    nonisolated static let settle: TimeInterval = 0.2
    /// A window still changing size after this long is left until it stops,
    /// rather than kept under watch.
    nonisolated static let driftWatch: TimeInterval = 3
    /// How long a window's new title must hold before it is measured for.
    nonisolated static let titleSettle: TimeInterval = 1
    /// The least time between measurements of one window for its title.
    nonisolated static let titleInterval: TimeInterval = 4
    /// The most time one measurement may spend asking an app, on the main thread.
    nonisolated static let budget: TimeInterval = 0.25

    private struct WindowKey: Hashable {
        let pid: pid_t
        let id: UInt32
    }
    private var cache: [WindowKey: Entry] = [:]

    /// Positions set per app, by bundle identifier: see `BadgeOffsets`. A
    /// window whose app has one is searched only while it does not fit.
    var offsets: [String: BadgePosition] = [:]

    /// The end of the title bar to look at first. Every answer so far was
    /// found looking from the other end, so changing it forgets them.
    var side: BadgeSide = .default {
        didSet { if side != oldValue { cache.removeAll(); comparing.removeAll(); looking.removeAll() } }
    }
    /// Apps given an end of their own, by bundle identifier: see `BadgeOffsets.sides`.
    /// Changing one forgets only that app's answers.
    var sides: [String: BadgeSide] = [:] {
        didSet {
            guard sides != oldValue else { return }
            let changed = Set(sides.keys).union(oldValue.keys).filter { sides[$0] != oldValue[$0] }
            cache = cache.filter { !changed.contains(bundleID(of: $0.key.pid)) }
            looking = looking.filter { !changed.contains(bundleID(of: $0.key.pid)) }
            comparing = comparing.filter { !changed.contains(bundleID(of: $0.key.pid)) }
        }
    }

    /// The end of the title bar to look at first in an app's windows.
    private func preferredSide(for pid: pid_t) -> BadgeSide {
        BadgeOffsets.side(for: bundleID(of: pid), sides: sides, everyApp: side)
    }
    private var bundleIDs: [pid_t: String] = [:]

    /// An app's bundle identifier, or "" if it has none.
    func bundleID(of pid: pid_t) -> String {
        if let known = bundleIDs[pid] { return known }
        // Not kept when missing: an app just launched may not say yet.
        guard let id = NSRunningApplication(processIdentifier: pid)?.bundleIdentifier else { return "" }
        if bundleIDs.count > 200 { bundleIDs.removeAll() }
        bundleIDs[pid] = id
        return id
    }

    /// Forget an app that quit, whose process number may be reused.
    func forget(pid: pid_t) {
        bundleIDs[pid] = nil
        cache = cache.filter { $0.key.pid != pid }
        looking = looking.filter { $0.key.pid != pid }
        comparing = comparing.filter { $0.key.pid != pid }
    }

    func forget(pid: pid_t, windowID: UInt32) {
        let key = WindowKey(pid: pid, id: windowID)
        cache[key] = nil
        looking[key] = nil
        comparing[key] = nil
    }

    func beginInteraction(pid: pid_t, windowID: UInt32) {
        let key = WindowKey(pid: pid, id: windowID)
        // An in-flight screenshot describes the window before the click.
        // Keep completed comparisons because they may own the visible spot.
        looking[key] = nil
        if comparing[key]?.lookDone == false { comparing[key] = nil }
        cache[key]?.holdUntil = ProcessInfo.processInfo.systemUptime + Self.settle
    }

    private func position(for pid: pid_t) -> BadgePosition? {
        // Most people set none: skip looking up the app.
        guard !offsets.isEmpty else { return nil }
        return offsets[bundleID(of: pid)]
    }

    /// Earliest outstanding measurement among the windows visible this pass.
    private(set) var nextRecheckAt: TimeInterval?

    /// Roles a click is meant for. Covering one of these takes its clicks.
    private static let controls: Set<String> = [
        kAXButtonRole, kAXTextFieldRole, kAXTextAreaRole, kAXPopUpButtonRole,
        kAXMenuButtonRole, kAXCheckBoxRole, kAXRadioButtonRole, kAXRadioGroupRole,
        kAXComboBoxRole, kAXSliderRole, kAXIncrementorRole, kAXDisclosureTriangleRole,
        "AXLink", "AXTab", "AXSegmentedControl",
    ]

    /// Roles that end the walk up from a hit: past these, everything is the
    /// window's own surface.
    private static let surfaces: Set<String> = [
        kAXWindowRole, kAXToolbarRole, kAXSheetRole, kAXDrawerRole,
    ]

    /// Set an AX timeout no longer than the remaining measurement budget.
    private static func setTimeout(_ element: AXUIElement, before deadline: TimeInterval) -> Bool {
        let remaining = deadline - ProcessInfo.processInfo.systemUptime
        guard remaining > 0 else { return false }
        AXUIElementSetMessagingTimeout(element, Float(min(0.1, remaining)))
        return true
    }

    /// Wait this long after a provisional answer before asking again.
    nonisolated static func recheckDelay(afterTries tries: Int) -> TimeInterval {
        0.3 * pow(2, Double(max(tries - 1, 0)))
    }

    /// Whether to ask the app again, given what is known (already updated
    /// with the window's current size).
    ///
    /// While a mouse button is held, a window being resized keeps its last
    /// answer instead of being asked on every step of the drag.
    nonisolated static func shouldMeasure(_ entry: Entry?, now: TimeInterval, dragging: Bool) -> Bool {
        guard let entry else { return true }
        if dragging || now < entry.holdUntil { return false }
        if entry.staleLookSince != nil { return now >= entry.titleSince + titleSettle }
        if entry.seenSize != entry.size { return now - entry.seenSince >= settle }
        if let due = entry.titleDue, now >= due { return true }
        if entry.sure || entry.tries >= triesAllowed(entry) { return false }
        return now - entry.measuredAt >= recheckDelay(afterTries: entry.tries)
    }

    nonisolated static func triesAllowed(_ entry: Entry) -> Int {
        entry.grew ? maxTriesWhileGrowing : maxTries
    }

    /// A changing title invalidates the old controls, but must not keep
    /// resetting an unfinished search to its first try. Once the search
    /// ends, a title that settles can start a new one through titleDue.
    nonisolated static func nextProbe(after old: Entry?, size: CGSize, title: String?) -> (earlier: Entry?, tries: Int) {
        guard let old, old.size == size, old.tries > 0, !old.sure, old.tries < triesAllowed(old) else {
            return (nil, 1)
        }
        return (old.title == title ? old : nil, old.tries + 1)
    }

    /// What a fresh answer adds to the earlier ones at the same size.
    ///
    /// An app that names a control the first time it is asked has its tree
    /// built already, and is believed at once. One that named nothing at
    /// first is still building it, and is never sure: it is asked until the
    /// tries run out.
    ///
    /// - Parameters:
    ///   - found: the points this answer named a control under.
    ///   - failed: the app did not answer every question.
    ///   - earlier: the points earlier answers at this size named, or nil if
    ///     this is the first try at it.
    nonisolated static func merge(found: Set<Int>, failed: Bool, earlier: Set<Int>?)
        -> (sure: Bool, known: Set<Int>, grew: Bool) {
        guard let earlier else { return (!failed && !found.isEmpty, found, false) }
        return (false, earlier.union(found), !found.isSubset(of: earlier))
    }

    /// Whether an answer is final. An app too busy to say where its close
    /// button is gets asked again, rather than keeping the fallback height
    /// for good: Finder, busy for a moment, put the badge above its toolbar.
    nonisolated static func settled(sure: Bool, firstTry: Bool, toolbarGap: Bool, topFound: Bool) -> Bool {
        topFound && (sure || (firstTry && toolbarGap))
    }

    /// Whether the height found differs from the previous try's at this size.
    /// Some apps move their traffic lights after the window first appears:
    /// Maestri said 16pt down at first and 26pt later. A height that moved is
    /// not believed yet, so the window is asked again, within its tries.
    nonisolated static func topMoved(earlier: Entry?, top: CGFloat, topFound: Bool) -> Bool {
        guard let earlier, earlier.topFound, topFound else { return false }
        return earlier.top != top
    }

    /// Whether the line the title bar's contents share has moved since a spot
    /// was found, so that the spot's height no longer fits it. A point either
    /// way is how the buttons were drawn or rounded.
    nonisolated static func lineMoved(from old: CGFloat?, to new: CGFloat) -> Bool {
        old.map { abs($0 - new) > 1 } ?? false
    }

    /// Whether the answer will change by itself soon, so it is worth checking
    /// again shortly even if nothing else happens.
    nonisolated static func nextMeasurement(for entry: Entry, now: TimeInterval, dragging: Bool) -> TimeInterval? {
        guard !dragging else { return nil }
        guard let due = measurementDeadline(for: entry, now: now) else { return nil }
        return max(due, entry.holdUntil)
    }

    nonisolated private static func measurementDeadline(for entry: Entry, now: TimeInterval) -> TimeInterval? {
        if let stale = entry.staleLookSince {
            guard now - stale < driftWatch else { return nil }
            return entry.titleSince + titleSettle
        }
        if let drift = entry.driftSince {
            guard now - drift < driftWatch else { return nil }
            return entry.seenSince + settle
        }
        guard !entry.sure, entry.tries < triesAllowed(entry) else { return entry.titleDue }
        return entry.measuredAt + recheckDelay(afterTries: entry.tries)
    }

    func beginPass() { nextRecheckAt = nil }

    /// Forget the least recently used window before remembering a new one.
    private func makeRoom() {
        guard cache.count >= Self.capacity,
              let oldest = cache.min(by: { $0.value.usedAt < $1.value.usedAt })?.key else { return }
        forget(pid: oldest.pid, windowID: oldest.id)
    }

    /// The answer for a window that cannot be asked about its title bar: the
    /// chosen end, at the height most title bars centre their contents on.
    /// Beside the traffic lights is clear in nearly every window; the right
    /// end often holds a toolbar's buttons, which the badge may then cover.
    nonisolated static func unmeasuredEntry(size: CGSize, end: BadgeSide, badge: CGFloat, probing: Bool = true,
                                            at now: TimeInterval) -> Entry {
        let right = switch end {
        case .right: TitleBarSlot.margin
        case .left: size.width - TitleBarSlot.leftExclusion - badge
        }
        // No room between the traffic lights and the right edge: no badge.
        return Entry(size: size, right: probing && right >= TitleBarSlot.margin ? right : nil, top: BadgeSpot.fallbackTop,
                     sure: true, probed: probing, topFound: false, tries: 1, at: now)
    }

    /// The answer for a window looked at rather than asked: the same search
    /// as the app's answers get, over the columns its capture shows something
    /// in, lined up with and clear of the traffic lights it shows.
    ///
    /// - Parameter probing: false for an app with a position of its own,
    ///   which needs only the height and the traffic lights' clearance.
    /// - Parameter previous: a settled spot to keep while nothing covers it.
    /// - Parameter line: the height of the window's buttons when it was found.
    /// - Parameter looks: how many looks this makes. Before `maxLooks` the
    ///   answer is provisional, unless it keeps `previous`.
    nonisolated static func lookedEntry(_ pixels: TitleBarPixels, size: CGSize, prefer: BadgeSide, badge: CGFloat,
                                        probing: Bool = true, previous: BadgeSpot? = nil, line: CGFloat? = nil,
                                        looks: Int = maxLooks, at now: TimeInterval) -> Entry {
        let lights = pixels.trafficLights
        let top = lights.map { BadgeSpot.top(centredOn: $0.midY, side: badge) } ?? BadgeSpot.fallbackTop
        let leftClear = TitleBarSlot.leftClear(zoomRight: lights?.maxX)
        var right: CGFloat?
        if probing {
            // Validate the old footprint at its actual height. Hidden controls
            // or a shorter title can free space without displacing this button.
            if let previous, lights == nil || !lineMoved(from: line, to: top), previous.right >= TitleBarSlot.margin,
               size.width - previous.right - badge >= leftClear, previous.top + badge <= size.height,
               !pixels.coversEdge(at: size.width - previous.right - badge, top: previous.top, side: badge) {
                return Entry(size: size, right: previous.right, top: top, besideTop: previous.top, leftClear: leftClear,
                             sure: true, topFound: lights != nil, tries: 1, retained: true, at: now)
            }
            let busy = pixels.busyColumns(top: top, side: badge)
            right = TitleBarSlot.inset(side: badge, width: size.width, prefer: prefer, leftClear: leftClear,
                                       leftStart: TitleBarSlot.leftStart(leftClear: leftClear, busy: busy)) { fromRight, _ in
                let x = Int((size.width - fromRight).rounded(.down))
                return busy.indices.contains(x) && busy[x] ? .taken : .free
            }
        }
        return Entry(size: size, right: right, top: top, leftClear: leftClear, sure: looks >= maxLooks, probed: probing,
                     topFound: lights != nil, tries: looks, at: now)
    }

    /// Which look at a window the next one is. Only a new window gets several,
    /// and a change of size or title uses one up rather than starting again,
    /// so a title that never stops changing cannot keep Perch looking.
    nonisolated static func looks(after old: Entry?) -> Int {
        guard let old else { return 1 }
        return old.sure ? maxLooks : min(old.tries + 1, maxLooks)
    }

    /// The same window, title and size may be requested again after a click.
    /// Only the exact request still outstanding can publish its result.
    private final class Request {}
    private var looking: [WindowKey: Request] = [:]
    /// The longest a look may take before the window is placed without one.
    nonisolated static let lookTimeout: TimeInterval = 1
    /// Called when a look has come back and a window's spot may have moved.
    var onLooked: (() -> Void)?

    /// What a look found: the placement it gives, and the capture it was read from.
    typealias Looked = (entry: Entry, pixels: TitleBarPixels)

    /// Answered once, so a capture that comes back after the timeout is dropped.
    private final class Once { var done = false }

    /// Look at a window's title bar. `apply` is called once: with what was
    /// found, or nil if the capture failed or took over `lookTimeout`.
    /// Callers check that the side, which every answer depends on, has not
    /// changed meanwhile.
    private func look(_ key: WindowKey, size: CGSize, badge: CGFloat, probing: Bool,
                      previous: BadgeSpot?, line: CGFloat? = nil, looks: Int = maxLooks,
                      then apply: @escaping (Looked?) -> Void) {
        let prefer = preferredSide(for: key.pid), once = Once()
        let finish = { (found: Looked?) in
            guard !once.done else { return }
            once.done = true
            apply(found)
        }
        let timeout = Timer.onMain(every: Self.lookTimeout, repeats: false) {
            wplog("titlebar look wid=\(key.id) timed out")
            finish(nil)
        }
        Task { @MainActor in
            let pixels = await TitleBarLook.capture(windowID: key.id, pid: key.pid, size: size)
            guard !once.done else { return }
            let found = pixels.map {
                (entry: Self.lookedEntry($0, size: size, prefer: prefer, badge: badge, probing: probing,
                                         previous: previous, line: line, looks: looks,
                                         at: ProcessInfo.processInfo.systemUptime), pixels: $0)
            }
            let entry = found?.entry
            wplog("titlebar look wid=\(key.id) width=\(Int(size.width)) " + (entry.map {
                "top=\(Int($0.top)) left=\(Int($0.leftClear)) inset=\($0.right.map { "\(Int($0))" } ?? "none")"
            } ?? "failed"))
            timeout.invalidate()
            finish(found)
        }
    }

    /// The store build's placement: from a look, only when the window's size
    /// settles or it is new, as with asking an app. A timeout keeps the
    /// position shown, with the usual end as a fallback for a new window.
    ///
    /// - Parameters:
    ///   - shown: where the button is now, if anywhere.
    ///   - keep: whether that is a settled spot, to be kept if still clear.
    private func placeByLooking(_ key: WindowKey, size: CGSize, title: String?, badge: CGFloat,
                                probing: Bool, shown: BadgeSpot?, keep: Bool) {
        guard looking[key] == nil else { return }
        let request = Request()
        looking[key] = request
        let prefer = preferredSide(for: key.pid)
        let old = cache[key]
        look(key, size: size, badge: badge, probing: probing, previous: keep ? shown : nil,
             line: old?.lineForNextLook, looks: Self.looks(after: old)) { [weak self] found in
            guard let self, self.looking[key] === request else { return }
            self.looking[key] = nil
            let now = ProcessInfo.processInfo.systemUptime
            if self.cache[key]?.acceptsLook(size: size, title: title, probing: probing, at: now) == false {
                self.onLooked?()
                return
            }
            var entry = found?.entry ?? Self.failedLook(size: size, end: prefer, badge: badge,
                                                       probing: probing, previous: shown, retained: keep, at: now)
            entry.named(title, at: entry.measuredAt)
            if self.cache[key] == nil { self.makeRoom() }
            self.cache[key] = entry
            self.onLooked?()
        }
    }

    nonisolated static func failedLook(size: CGSize, end: BadgeSide, badge: CGFloat, probing: Bool,
                                       previous: BadgeSpot?, retained: Bool = true, at now: TimeInterval) -> Entry {
        guard probing, let previous else {
            return unmeasuredEntry(size: size, end: end, badge: badge, probing: probing, at: now)
        }
        return Entry(size: size, right: previous.right, top: previous.top, sure: true,
                     topFound: false, tries: 1, retained: retained, at: now)
    }

    // MARK: - Comparing with a look (full build)

    /// Whether the full build also looks at title bars: see `PixelCheck`.
    var pixelCheck: PixelCheck = .off {
        didSet { if pixelCheck != oldValue { comparing.removeAll() } }
    }

    /// A window looked at alongside asking its app, for one size and title.
    private struct Comparing {
        let request = Request()
        let size: CGSize
        let title: String?
        /// Accessibility's first answer at this size and title.
        let axFirst: CGFloat?
        var looked: Entry?
        /// The look's drawn columns at its button height (`TitleBarPixels.busyColumns`).
        var busy: [Bool] = []
        var lookDone = false
        var logged = false

        /// Whether this record is about the answer given for `entry`.
        func matches(_ entry: Entry) -> Bool { size == entry.size && title == entry.title }
    }
    private var comparing: [WindowKey: Comparing] = [:]

    /// Whether the look's answer should place the button instead of
    /// Accessibility's, in fallback mode: where the app named no control at
    /// all (a tree built lazily answers so at first, and some apps always),
    /// no spot was found, or the spot is on something drawn that the app
    /// did not name. An app with a position of its own keeps it.
    nonisolated static func prefersLook(over ax: Entry, covers: Bool = false) -> Bool {
        ax.probed && (ax.right == nil || ax.known.isEmpty || covers)
    }

    /// Whether a button at `x` from the left would cover something drawn.
    /// The busy columns carry a margin either side of each edge
    /// (`TitleBarPixels.margin`), so a button only touching that margin,
    /// flush beside a control, does not count.
    nonisolated static func covers(_ busy: [Bool], at x: CGFloat, side: CGFloat) -> Bool {
        let inside = TitleBarPixels.interior(at: x, side: side, width: busy.count)
        return !inside.isEmpty && busy[inside].contains(true)
    }

    /// Whether Accessibility's spot covers something the look saw; nil
    /// when there is no spot or no look to tell.
    private func axCovers(_ record: Comparing, _ entry: Entry, badge: CGFloat) -> Bool? {
        guard entry.probed, !record.busy.isEmpty, let x = Self.fromLeft(entry, badge: badge) else { return nil }
        return Self.covers(record.busy, at: x, side: badge)
    }

    /// Where an answer puts the button, from the window's left edge.
    private static func fromLeft(_ entry: Entry, badge: CGFloat) -> CGFloat? {
        fromLeft(entry.spot(fixed: nil, width: entry.size.width, side: badge), width: entry.size.width, badge: badge)
    }

    private static func fromLeft(_ spot: BadgeSpot?, width: CGFloat, badge: CGFloat) -> CGFloat? {
        spot.map { width - $0.right - badge }
    }

    /// After asking the app about a window: look at it too, once for each size
    /// and title, and write the two answers down once both are in and the
    /// app's has settled.
    private func compare(_ key: WindowKey, ax entry: Entry, badge: CGFloat) {
        if !(comparing[key]?.matches(entry) ?? false) {
            // Kept for windows still remembered, as many as those are.
            if comparing.count >= Self.capacity { comparing = comparing.filter { cache[$0.key] != nil } }
            let comparison = Comparing(size: entry.size, title: entry.title, axFirst: Self.fromLeft(entry, badge: badge))
            comparing[key] = comparison
            let prefer = preferredSide(for: key.pid)
            let previous = entry.isWorthKeeping ? entry.spot(fixed: nil, width: entry.size.width, side: badge) : nil
            look(key, size: entry.size, badge: badge, probing: true,
                 previous: pixelCheck == .fallback ? previous : nil) { [weak self] found in
                guard let self, self.preferredSide(for: key.pid) == prefer, var record = self.comparing[key],
                      record.request === comparison.request else { return }
                record.looked = found?.entry
                // Only the columns are kept, not the capture.
                record.busy = found.map { $0.pixels.busyColumns(top: $0.entry.top, side: badge) } ?? []
                record.lookDone = true
                self.comparing[key] = record
                if let ax = self.cache[key] { self.logIfReady(key, ax: ax, badge: badge) }
                if self.pixelCheck == .fallback { self.onLooked?() }
            }
        }
        logIfReady(key, ax: entry, badge: badge)
    }

    private func logIfReady(_ key: WindowKey, ax entry: Entry, badge: CGFloat) {
        guard var record = comparing[key], record.lookDone, !record.logged, record.matches(entry),
              !entry.probed || entry.sure || entry.tries >= Self.triesAllowed(entry) else { return }
        record.logged = true
        comparing[key] = record
        let width = entry.size.width
        let own = entry.probed ? nil : Self.fromLeft(
            position(for: key.pid)?.spot(width: width, side: badge, leftClear: entry.leftClear, automaticTop: entry.top),
            width: width, badge: badge)
        TitleBarComparison.log.write(TitleBarComparison(
            app: bundleID(of: key.pid), width: width, side: side,
            axFirst: record.axFirst, axFinal: entry.probed ? Self.fromLeft(entry, badge: badge) : nil,
            axTries: entry.tries, axControls: entry.known.count, axTop: entry.top,
            axCovers: axCovers(record, entry, badge: badge), pixel: record.looked.flatMap { Self.fromLeft($0, badge: badge) }, pixelTop: record.looked?.top,
            lookFailed: record.looked == nil, own: own).fields)
    }

    /// The answer the button is placed by: Accessibility's, or in fallback
    /// mode the look's where Accessibility's is not worth having.
    private func answer(_ key: WindowKey, _ entry: Entry, badge: CGFloat) -> Entry {
        guard pixelCheck == .fallback, let record = comparing[key], record.matches(entry), let looked = record.looked,
              Self.prefersLook(over: entry, covers: axCovers(record, entry, badge: badge) ?? false) else { return entry }
        return looked
    }

    /// Where on the window to place the badge.
    ///
    /// - Parameter title: the window's title, if it is known: a button after
    ///   the title is placed again when it changes (see `Entry.titleDue`).
    func spot(pid: pid_t, windowID: UInt32, frame: NSRect, title: String?, side: CGFloat) -> BadgeSpot? {
        let now = ProcessInfo.processInfo.systemUptime
        let key = WindowKey(pid: pid, id: windowID)
        let dragging = NSEvent.pressedMouseButtons != 0
        var old = cache[key]
        // The app's own position, unless the window is too narrow for it now.
        let leftClear = old?.leftClear ?? TitleBarSlot.leftExclusion
        let fixed = position(for: pid).flatMap { $0.fits(width: frame.width, side: side, leftClear: leftClear) ? $0 : nil }
        // A position set, removed, or come to fit or not since: the height
        // still holds, but the search is to be done, or no longer needed. No
        // tries yet, so the next answer counts as a first one.
        if let o = old, o.probed != (fixed == nil) {
            old = Entry(size: o.size, right: nil, top: o.top, leftClear: o.leftClear, sure: false, probed: fixed == nil,
                        topFound: o.topFound, tries: 0, at: 0)
        }
        old?.see(frame.size, title: title, at: now)
        let measureNow = Self.shouldMeasure(old, now: now, dragging: dragging)
        let shown = measureNow && fixed == nil ? old.flatMap {
            answer(key, $0, badge: side).spot(fixed: nil, width: frame.width, side: side)
        } : nil
        let keep = old?.isWorthKeeping ?? false
        var entry: Entry
        if measureNow, !Edition.current.usesAccessibility {
            // Nothing to ask: look at the window instead. Until the look comes
            // back the button stays where it was, and a window seen for the
            // first time shows none rather than one that jumps a moment later.
            placeByLooking(key, size: frame.size, title: title, badge: side, probing: fixed == nil,
                           shown: shown, keep: keep)
            guard let old else { return nil }
            entry = old
        } else if measureNow {
            let (earlier, tries) = Self.nextProbe(after: old, size: frame.size, title: title)
            let (right, top, besideTop, leftClear, found, failed, topFound, toolbarGap, retained) = measure(
                pid: pid, windowID: windowID, frame: frame, side: side,
                known: earlier?.known ?? [], lastButtons: old.flatMap { $0.topFound ? ($0.top, $0.leftClear) : nil },
                probing: fixed == nil, attempt: tries, previous: keep ? shown : nil)
            let finished = ProcessInfo.processInfo.systemUptime
            let topMoved = Self.topMoved(earlier: earlier, top: top, topFound: topFound)
            if fixed == nil {
                let merged = Self.merge(found: found, failed: failed, earlier: earlier?.known)
                let settled = Self.settled(sure: merged.sure, firstTry: earlier == nil,
                                           toolbarGap: toolbarGap, topFound: topFound) && !topMoved
                let beside = besideTop ?? earlier?.rememberedNeighbour(at: right, top: top)
                entry = Entry(size: frame.size, right: right, top: top, besideTop: beside, leftClear: leftClear,
                              sure: settled, known: merged.known,
                              grew: merged.grew, topFound: topFound, tries: tries, retained: retained, at: finished)
                let id = bundleID(of: pid)
                if !merged.known.isEmpty, !id.isEmpty, let position = entry.automatic(side: side) {
                    BadgeOffsets.lastAutomatic[id] = position
                }
            } else {
                // Only the height to find: done once it is found.
                entry = Entry(size: frame.size, right: nil, top: top, besideTop: besideTop, leftClear: leftClear,
                              sure: topFound && !topMoved, probed: false,
                              topFound: topFound, tries: tries, at: finished)
            }
            if old == nil { makeRoom() }
            entry.named(title, at: finished)
            if pixelCheck != .off { compare(key, ax: entry, badge: side) }
        } else {
            entry = old!
        }
        cache[key] = entry
        // A window being looked at is checked again when the look comes back.
        if looking[key] == nil,
           let due = Self.nextMeasurement(for: entry, now: now, dragging: dragging) {
            nextRecheckAt = min(nextRecheckAt ?? due, due)
        }
        return answer(key, entry, badge: side).spot(fixed: fixed, width: frame.width, side: side)
    }

    /// The last answer for a window, without asking again.
    /// Counts as a use, so a pin showing its floating copy for hours keeps
    /// its answer while other windows come and go.
    func knownSpot(pid: pid_t, windowID: UInt32, side: CGFloat) -> (size: CGSize, spot: BadgeSpot?)? {
        let key = WindowKey(pid: pid, id: windowID)
        guard let entry = cache[key] else { return nil }
        cache[key]?.usedAt = ProcessInfo.processInfo.systemUptime
        // While a resize settles the real button already follows its nearer
        // edge at the new width. Scale that exact position on the copy too.
        return (entry.seenSize, answer(key, entry, badge: side).spot(fixed: position(for: pid),
                                                                    width: entry.seenSize.width, side: side))
    }

    /// What a button dragged on a window keeps to, as last measured: where its
    /// traffic lights end, from its left edge; the window buttons' line, if
    /// they were found, which a button dropped on keeps to wherever the app
    /// draws them; and every height it snaps to, that line among them.
    func dragGuides(pid: pid_t, windowID: UInt32) -> (leftClear: CGFloat, buttonsLine: CGFloat?, lines: [CGFloat]) {
        guard let entry = cache[WindowKey(pid: pid, id: windowID)] else { return (TitleBarSlot.leftExclusion, nil, []) }
        // A height found from a toolbar or a control rather than the window's
        // buttons is snapped to as a number: a position with no height of its
        // own looks only for the buttons.
        return (entry.leftClear, entry.topFound ? entry.top : nil,
                [entry.top] + (entry.besideTop.map { [$0] } ?? []))
    }

    /// Ask the app where the badge can go, keeping clear of `known` points
    /// too. Returns the points the app named a control under, and whether it
    /// failed to answer.
    ///
    /// - Parameters:
    ///   - lastButtons: the height and left clearance last found on this
    ///     window. The close button is asked for every time, as some apps move
    ///     it after the window appears, but an app that misses the question
    ///     keeps these rather than the defaults: going back to the default
    ///     clearance could make the app's own position fit again, and then
    ///     not, over and over.
    ///   - probing: false to find only the height, for an app with a
    ///     position of its own.
    private func measure(pid: pid_t, windowID: UInt32, frame: NSRect, side: CGFloat,
                         known: Set<Int>, lastButtons: (top: CGFloat, leftClear: CGFloat)?, probing: Bool,
                         attempt: Int, previous: BadgeSpot?) -> (right: CGFloat?, top: CGFloat, besideTop: CGFloat?, leftClear: CGFloat,
                                           found: Set<Int>, failed: Bool, topFound: Bool, toolbarGap: Bool, retained: Bool) {
        guard let primary = NSScreen.screens.first else {
            return (nil, BadgeSpot.fallbackTop, nil, TitleBarSlot.leftExclusion, [], true, false, false, false)
        }
        let app = AXUIElementCreateApplication(pid)
        let prefer = preferredSide(for: pid)
        // Accessibility positions are top-left based, from the primary screen.
        let windowTop = primary.frame.height - frame.maxY

        // Line the badge up with the close button. Its middle is the line a
        // title bar's contents are centred on, however tall the bar is: a plain
        // title bar, a tall unified toolbar, a browser's tab strip.
        var top = lastButtons?.top ?? BadgeSpot.fallbackTop
        var leftClear = lastButtons?.leftClear ?? TitleBarSlot.leftExclusion
        var topFound = lastButtons != nil
        var title: CGRect?
        var previous = previous
        let deadline = ProcessInfo.processInfo.systemUptime + Self.budget
        if let found = Self.windowButtons(windowID: windowID, app: app, title: probing && prefer == .left,
                                          deadline: deadline) {
            title = found.title?.offsetBy(dx: -frame.minX, dy: -windowTop)
            top = BadgeSpot.top(centredOn: found.closeMidY - windowTop, side: side)
            // No zoom button in the answer may be one that did not come in
            // time: keep the clearance last found rather than the default.
            leftClear = found.zoomMaxX.map { TitleBarSlot.leftClear(zoomRight: $0 - frame.minX) }
                ?? lastButtons?.leftClear ?? TitleBarSlot.leftClear(zoomRight: nil)
            // The title bar's own line moved, so the old height no longer fits it.
            if Self.lineMoved(from: lastButtons?.top, to: top) { previous = nil }
            topFound = true
        }
        guard probing else {
            let bar = Self.barTop(app: app, frame: frame, windowTop: windowTop, top: top, leftClear: leftClear, side: side,
                             deadline: deadline)
            wplog("titlebar slot wid=\(windowID) pid=\(pid) try=\(attempt) top=\(Int(top)) found=\(topFound) bar=\(bar.map { "\(Int($0))" } ?? "none") distance set for the app")
            return (nil, top, bar, leftClear, [], false, topFound, false, false)
        }
        var log: [String] = []
        var failed = false
        var found: Set<Int> = []
        var seen: Set<String> = []
        // Neighbouring points mostly land on the same element, or on children
        // of the same toolbar: what each element turned out to be is kept for
        // the rest of this measurement rather than asked again.
        var classified: [AXUIElement: Classified] = [:]
        // Children of the containers hits stopped at: see `descend`.
        var childFrames: [AXUIElement: [(element: AXUIElement, frame: CGRect)]] = [:]
        // The control found under each point, to line the badge up with.
        var controlAt: [Int: AXUIElement] = [:]
        var toolbar: AXUIElement?

        let leftStart = TitleBarSlot.leftStart(leftClear: leftClear, title: title)
        var retainedTop: CGFloat?
        let inset = TitleBarSlot.inset(side: side, width: frame.width, prefer: prefer, leftClear: leftClear,
                                       leftStart: leftStart, previous: previous, top: top,
                                       onRetain: { retainedTop = previous?.top }) { fromRight, verticalDelta in
            // Previous answers are deliberately conservative across rows: a
            // point once identified as occupied stays occupied for this size.
            let distance = Int(fromRight)
            if known.contains(distance) { return .taken }
            let x = Float(frame.maxX - fromRight)
            let sampleY = Float(windowTop + top + side / 2 + verticalDelta)
            var hit: AXUIElement?
            guard Self.setTimeout(app, before: deadline) else {
                log.append("\(distance):budget")
                failed = true
                return .failed
            }
            let err = AXUIElementCopyElementAtPosition(app, x, sampleY, &hit)
            switch err {
            case .success:
                guard let hit else {
                    log.append("\(distance):nil")
                    failed = true
                    return .unknown
                }
                let target = Self.descend(hit, to: CGPoint(x: CGFloat(x), y: CGFloat(sampleY)), deadline: deadline,
                                          memo: &childFrames)
                let (probe, role, element) = Self.classify(target, deadline: deadline, memo: &classified)
                switch probe {
                case .free:
                    seen.insert(role)
                    if role == kAXToolbarRole { toolbar = toolbar ?? element }
                case .taken:
                    found.insert(distance)
                    controlAt[distance] = element
                    log.append("\(distance):\(role)")
                case .unknown, .failed:
                    failed = true
                    log.append("\(distance):\(role)")
                }
                return probe
            case .noValue:
                failed = true
                log.append("\(distance):no-value")
                return .unknown
            default:
                log.append("\(distance):err\(err.rawValue)")
                failed = true
                return .failed
            }
        }
        // No close button to go by: centre on the toolbar the search ran
        // into, or failing that on the control nearest the right edge, as a
        // title bar's contents share one middle line. Only a window with
        // neither keeps the plain title bar's height. Still not found: the
        // close button is asked for again next time.
        if !topFound {
            let band = toolbar.flatMap { Self.frame(of: $0, deadline: deadline) }
                .flatMap { BadgeSpot.top(beside: $0.minY - windowTop, height: $0.height, side: side, maxHeight: 64) }
            let nearest = controlAt.keys.min().flatMap { controlAt[$0] }
                .flatMap { Self.frame(of: $0, deadline: deadline) }
                .flatMap { BadgeSpot.top(beside: $0.minY - windowTop, height: $0.height, side: side) }
            top = band ?? nearest ?? top
        }
        var besideTop = retainedTop
        if retainedTop == nil, let inset, let near = TitleBarSlot.neighbour(of: inset, side: side, controls: controlAt.keys),
           let control = controlAt[near], let box = Self.frame(of: control, deadline: deadline) {
            besideTop = BadgeSpot.top(beside: box.minY - windowTop, height: box.height, side: side)
        }
        wplog("titlebar slot wid=\(windowID) pid=\(pid) try=\(attempt) width=\(Int(frame.width)) top=\(Int(top)) left=\(Int(leftClear)) start=\(Int(leftStart)) kept=\(retainedTop != nil) beside=\(besideTop.map { "\(Int($0))" } ?? "none") inset=\(inset.map { "\(Int($0))" } ?? "none") failed=\(failed) known=\(known.sorted()) taken=[\(log.joined(separator: " "))] free=[\(seen.sorted().joined(separator: " "))]")
        let toolbarGap = inset != nil && !failed && seen == [kAXToolbarRole]
        return (inset, top, besideTop, leftClear, found, failed, topFound, toolbarGap, retainedTop != nil)
    }

    /// The line the controls across a window's title bar share, for a button
    /// dragged on it to snap to. Found for an app with a position of its own,
    /// which skips the search that finds the control beside the button, by
    /// asking about a few points along the line the button sits on.
    private static func barTop(app: AXUIElement, frame: NSRect, windowTop: CGFloat, top: CGFloat,
                               leftClear: CGFloat, side: CGFloat, deadline: TimeInterval) -> CGFloat? {
        let y = windowTop + top + side / 2
        var childFrames: [AXUIElement: [(element: AXUIElement, frame: CGRect)]] = [:]
        var classified: [AXUIElement: Classified] = [:]
        // One box per control: a wide one under several points counts once.
        var boxes: [AXUIElement: CGRect] = [:]
        var toolbar: AXUIElement?
        for x in TitleBarSlot.barSamplePoints(width: frame.width, leftClear: leftClear) {
            let point = CGPoint(x: frame.minX + x, y: y)
            var hit: AXUIElement?
            guard setTimeout(app, before: deadline) else { break }
            guard AXUIElementCopyElementAtPosition(app, Float(point.x), Float(point.y), &hit) == .success,
                  let hit else { continue }
            let target = descend(hit, to: point, deadline: deadline, memo: &childFrames)
            let (probe, role, element) = classify(target, deadline: deadline, memo: &classified)
            if probe == .free, role == kAXToolbarRole { toolbar = toolbar ?? element }
            guard probe == .taken, let element, boxes[element] == nil,
                  let box = Self.frame(of: element, deadline: deadline) else { continue }
            boxes[element] = box.offsetBy(dx: 0, dy: -windowTop)
        }
        let band = boxes.isEmpty ? toolbar.flatMap { Self.frame(of: $0, deadline: deadline) } : nil
        return TitleBarSlot.barTop(controls: boxes.values, toolbar: band?.offsetBy(dx: 0, dy: -windowTop), side: side)
    }

    /// The vertical middle of a window's close button and the right edge of
    /// its zoom button, in screen coordinates, and with `title`, the frame of
    /// its title text in Accessibility's. The zoom button and title are
    /// optional: some windows have neither.
    private static func windowButtons(windowID: UInt32, app: AXUIElement, title: Bool, deadline: TimeInterval)
        -> (closeMidY: CGFloat, zoomMaxX: CGFloat?, title: CGRect?)? {
        // Only the height depends on the close button. A busy app or a long
        // window list must still leave Perch responsive.
        guard let window = axWindow(windowID, app: app, deadline: deadline) else { return nil }
        var ref: AnyObject?
        guard setTimeout(window, before: deadline) else { return nil }
        let buttonError = AXUIElementCopyAttributeValue(window, kAXCloseButtonAttribute as CFString, &ref)
        guard buttonError == .success, let button = WindowLevelManager.element(from: ref),
              let f = frame(of: button, deadline: deadline) else {
            wplog("titlebar close button wid=\(windowID): button err \(buttonError.rawValue)")
            return nil
        }
        return (f.midY, frame(of: kAXZoomButtonAttribute, in: window, deadline: deadline)?.maxX,
                title ? frame(of: kAXTitleUIElementAttribute, in: window, deadline: deadline) : nil)
    }

    /// The frame of the part of a window named by `attribute`, if it has one.
    private static func frame(of attribute: String, in window: AXUIElement, deadline: TimeInterval) -> CGRect? {
        var ref: AnyObject?
        guard setTimeout(window, before: deadline),
              AXUIElementCopyAttributeValue(window, attribute as CFString, &ref) == .success,
              let part = WindowLevelManager.element(from: ref) else { return nil }
        return frame(of: part, deadline: deadline)
    }

    /// The app's Accessibility element for a window. Most apps list it among
    /// their windows. Finder refuses that list a range and leaves it empty
    /// whole, but still answers for its focused and main windows, which are
    /// the ones a badge is placed on.
    private static func axWindow(_ windowID: UInt32, app: AXUIElement, deadline: TimeInterval) -> AXUIElement? {
        var list: CFArray?
        guard setTimeout(app, before: deadline) else { return nil }
        if AXUIElementCopyAttributeValues(app, kAXWindowsAttribute as CFString, 0, capacity, &list) == .success,
           let windows = list as? [AXUIElement] {
            for window in windows {
                guard setTimeout(window, before: deadline) else { return nil }
                if WindowLevelManager.windowID(of: window) == windowID { return window }
            }
        }
        for attribute in [kAXFocusedWindowAttribute, kAXMainWindowAttribute] {
            var ref: AnyObject?
            guard setTimeout(app, before: deadline) else { return nil }
            if AXUIElementCopyAttributeValue(app, attribute as CFString, &ref) == .success,
               let window = WindowLevelManager.element(from: ref),
               setTimeout(window, before: deadline),
               WindowLevelManager.windowID(of: window) == windowID {
                return window
            }
        }
        wplog("titlebar close button wid=\(windowID): window not found")
        return nil
    }

    /// An element's frame in Accessibility's top-left screen coordinates.
    private static func frame(of element: AXUIElement, deadline: TimeInterval) -> CGRect? {
        var pos: AnyObject?, size: AnyObject?
        guard setTimeout(element, before: deadline),
              AXUIElementCopyAttributeValue(element, kAXPositionAttribute as CFString, &pos) == .success,
              setTimeout(element, before: deadline),
              AXUIElementCopyAttributeValue(element, kAXSizeAttribute as CFString, &size) == .success,
              let p = WindowLevelManager.point(from: pos), let s = WindowLevelManager.size(from: size),
              s.height > 0 else { return nil }
        return CGRect(origin: p, size: s)
    }

    /// An element's description, or failing that its title.
    private static func label(of element: AXUIElement, deadline: TimeInterval) -> String? {
        for attribute in [kAXDescriptionAttribute, kAXTitleAttribute] {
            var value: AnyObject?
            guard setTimeout(element, before: deadline) else { return nil }
            if AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success,
               let text = value as? String, !text.isEmpty {
                return text
            }
        }
        return nil
    }

    /// Roles an app's hit test may stop at while a control lies beneath:
    /// SwiftUI can answer with a group for a point over one of its buttons.
    private static let containers: Set<String> = [kAXGroupRole, kAXScrollAreaRole]
    /// How many levels of containers to look into, and how many children of
    /// each, so a large container cannot use up the measurement's budget.
    private static let containerDepth = 3
    private static let containerChildren = 32

    /// The element under `point`, looking inside a container the hit test
    /// stopped at for the child whose frame holds the point. Each element's
    /// children, empty for one that is no container, are kept in `memo` for
    /// the rest of the measurement, as neighbouring points share them.
    private static func descend(_ element: AXUIElement, to point: CGPoint, deadline: TimeInterval,
                                memo: inout [AXUIElement: [(element: AXUIElement, frame: CGRect)]]) -> AXUIElement {
        var current = element
        for _ in 0..<containerDepth {
            let children: [(element: AXUIElement, frame: CGRect)]
            if let known = memo[current] {
                children = known
            } else {
                var role: AnyObject?, list: AnyObject?
                if setTimeout(current, before: deadline),
                   AXUIElementCopyAttributeValue(current, kAXRoleAttribute as CFString, &role) == .success,
                   let role = role as? String, containers.contains(role), setTimeout(current, before: deadline),
                   AXUIElementCopyAttributeValue(current, kAXChildrenAttribute as CFString, &list) == .success,
                   let elements = list as? [AXUIElement] {
                    children = elements.prefix(containerChildren).compactMap { child in
                        frame(of: child, deadline: deadline).map { (child, $0) }
                    }
                } else {
                    children = []
                }
                memo[current] = children
            }
            guard let index = TitleBarSlot.innermost(containing: point, in: children.map(\.frame)) else { break }
            current = children[index].element
        }
        return current
    }

    /// What a hit turned out to be: the answer, the role to log, and the
    /// element itself when it is a control or a toolbar.
    private typealias Classified = (probe: TitleBarSlot.Probe, role: String, element: AXUIElement?)

    /// Whether a hit element is a control, looking up through its parents, as
    /// the hit is often a button's image or label rather than the button.
    ///
    /// Every element passed on the way is recorded in `memo` with the answer,
    /// and an element already there ends the walk.
    private static func classify(_ element: AXUIElement, deadline: TimeInterval,
                                 memo: inout [AXUIElement: Classified]) -> Classified {
        var current: AXUIElement? = element
        var passed: [AXUIElement] = []
        var answer: Classified = (.unknown, "unknown", nil)
        walk: for _ in 0..<5 {
            guard let el = current else { break }
            guard ProcessInfo.processInfo.systemUptime < deadline else {
                answer = (.failed, "budget", nil)
                break
            }
            if let known = memo[el] {
                answer = known
                break
            }
            passed.append(el)
            // Elements an app hands back carry the default wait of several
            // seconds, not the app's.
            guard setTimeout(el, before: deadline) else {
                answer = (.failed, "budget", nil)
                break
            }
            var roleRef: AnyObject?
            let roleError = AXUIElementCopyAttributeValue(el, kAXRoleAttribute as CFString, &roleRef)
            guard roleError == .success, let role = roleRef as? String else {
                if ProcessInfo.processInfo.systemUptime >= deadline {
                    answer = (.failed, "budget", nil)
                } else if roleError == .attributeUnsupported || roleError == .noValue {
                    answer = (.unknown, "unknown-role", nil)
                } else {
                    answer = (.failed, "role-err\(roleError.rawValue)", nil)
                }
                break
            }
            if controls.contains(role) { answer = (.taken, role, el); break walk }
            if surfaces.contains(role) {
                answer = (.free, role, role == kAXToolbarRole ? el : nil)
                break walk
            }
            // Custom controls can expose only a press action, even on an image.
            guard setTimeout(el, before: deadline) else {
                answer = (.failed, "budget", nil)
                break
            }
            var actions: CFArray?
            let actionError = AXUIElementCopyActionNames(el, &actions)
            if actionError == .success, let names = actions as? [String], names.contains(kAXPressAction) {
                answer = (.taken, "\(role)+AXPress", el)
                break walk
            }
            if actionError != .success && actionError != .attributeUnsupported && actionError != .noValue {
                answer = ProcessInfo.processInfo.systemUptime >= deadline
                    ? (.failed, "budget", nil) : (.failed, "\(role)-actions", nil)
                break walk
            }
            if role == kAXImageRole || role == kAXGroupRole,
               let label = label(of: el, deadline: deadline), !label.isEmpty,
               let box = frame(of: el, deadline: deadline),
               TitleBarSlot.looksLikeIconButton(role: role, label: label, size: box.size) {
                answer = (.taken, "\(role)+label", el)
                break walk
            }
            if role == "AXWebArea" {
                answer = (.unknown, "AXWebArea", nil)
                break walk
            }
            var parent: AnyObject?
            guard setTimeout(el, before: deadline) else {
                answer = (.failed, "budget", nil)
                break
            }
            let parentError = AXUIElementCopyAttributeValue(el, kAXParentAttribute as CFString, &parent)
            guard parentError == .success else {
                answer = parentError == .attributeUnsupported || parentError == .noValue
                    ? (.unknown, "\(role)-parent", nil) : (.failed, "\(role)-parent", nil)
                break
            }
            current = WindowLevelManager.element(from: parent)
        }
        for el in passed { memo[el] = answer }
        return answer
    }
}

/// Which end of the title bar the perch button looks for room at first,
/// chosen in Settings. The other end is still tried when the first is full.
nonisolated enum BadgeSide: String, CaseIterable, Sendable {
    /// The top-right corner, clear of the window's own buttons there.
    case right
    /// Beside the traffic lights, where most title bars have nothing else.
    case left

    static let key = "badgeSide"
    /// Nearly every title bar leaves the space beside the traffic lights
    /// clear, and it is the last part of a toolbar to be squeezed as a window
    /// narrows. The right end is where toolbars keep their buttons.
    static let `default`: BadgeSide = .left

    static func stored(in defaults: UserDefaults) -> BadgeSide {
        defaults.string(forKey: key).flatMap(BadgeSide.init(rawValue:)) ?? .default
    }

    var title: String {
        switch self {
        case .right: "At the right"
        case .left: "At the left"
        }
    }

    /// The button's menu item that places it automatically from this end.
    var menuTitle: String {
        switch self {
        case .right: "Place Automatically at the Right"
        case .left: "Place Automatically at the Left"
        }
    }
}

/// Where a badge sits on its window.
nonisolated struct BadgeSpot: Equatable {
    /// Distance from the window's right edge to the badge's right edge.
    var right: CGFloat
    /// Distance from the window's top edge to the badge's top edge.
    var top: CGFloat

    /// The top-right corner, for a window that cannot be asked and shows no
    /// toolbar: centred 15pt down, where a plain title bar's close button sits.
    static let corner = BadgeSpot(right: TitleBarSlot.margin, top: 4)

    /// The height for a window that says nothing of its title bar: centred
    /// 20pt down, between a plain title bar's middle line (16pt) and a
    /// unified toolbar's (26pt), where the tab strips and title bars of
    /// Chromium and Electron apps, the usual windows that say nothing, sit.
    static let fallbackTop: CGFloat = 9

    /// The badge's top edge for its middle to sit `mid` below the window's
    /// top edge. A close button reported somewhere odd keeps the badge within
    /// the title bar region rather than following it down the window.
    static func top(centredOn mid: CGFloat, side: CGFloat) -> CGFloat {
        guard mid.isFinite, mid > side / 2, mid < 48 else { return fallbackTop }
        return (mid - side / 2).rounded()
    }

    /// The badge's top edge for its middle to line up with a control beside
    /// it, or with a toolbar, `controlTop` below the window's top edge. Nil
    /// for something taller than `maxHeight`, such as a whole web view.
    static func top(beside controlTop: CGFloat, height: CGFloat, side: CGFloat,
                    maxHeight: CGFloat = 44) -> CGFloat? {
        guard height >= side / 2, height <= maxHeight else { return nil }
        let mid = controlTop + height / 2
        guard mid.isFinite, mid > side / 2, mid < 48 else { return nil }
        return (mid - side / 2).rounded()
    }

    /// The same spot on a copy of the window drawn at another size.
    func scaled(by factor: CGFloat) -> BadgeSpot {
        BadgeSpot(right: right * factor, top: top * factor)
    }
}
