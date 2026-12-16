import Foundation
import CoreGraphics

/// Where the pin button goes in apps that its automatic placement gets wrong:
/// a distance from the nearer edge of the window, and optionally a height, set
/// per app by dragging the button or in Settings.
///
/// The automatic placement asks each app what lies along its title bar, and
/// most answer well. Some answer late, partly, or not at all, and an app's
/// title bar can change with any update. A fixed position is the reliable
/// answer for those, and costs the app little: an app with one is asked only
/// where its window's own buttons are.
///
/// A distance in points rather than a share of the window's width, because
/// title-bar buttons are a fixed size and stay put against their edge as a
/// window is resized. A window too narrow for the distance gets the automatic
/// placement until it is wide enough again (see `BadgePosition.spot`).
nonisolated enum BadgeOffsets {

    /// A coherent read of the app rules shown together in Settings.
    nonisolated struct SettingsSnapshot {
        var offsets: [String: BadgePosition]
        let onlyWhenPinned: Set<String>
        let ignored: Set<String>
        let pauseApps: Set<String>
        let sides: [String: BadgeSide]
        let configuredApps: Set<String>
    }

    static func settingsSnapshot(in defaults: UserDefaults = .standard) -> SettingsSnapshot {
        let offsets = all(in: defaults)
        let onlyWhenPinned = onlyWhenPinned(in: defaults)
        let ignored = ignored(in: defaults)
        let pauseApps = pauseApps(in: defaults)
        let sides = sides(in: defaults)
        let configuredApps = Set(offsets.keys).union(onlyWhenPinned).union(ignored)
            .union(pauseApps).union(sides.keys)
        return SettingsSnapshot(offsets: offsets, onlyWhenPinned: onlyWhenPinned, ignored: ignored,
                               pauseApps: pauseApps, sides: sides, configuredApps: configuredApps)
    }

    /// The user's own positions, by bundle identifier: see `BadgePosition.stored`.
    static let key = "badgeOffsets"
    /// Built-in distances the user removed.
    static let removedKey = "badgeOffsetsRemoved"
    /// Apps whose windows show the pin button only once pinned. The button
    /// that pins a window is left out; the one saying a window is pinned
    /// never is, as a pinned window with no sign of it would be a mystery.
    static let onlyWhenPinnedKey = "badgeOnlyWhenPinned"
    /// Apps Perch leaves alone: no perch buttons on their windows, and their
    /// windows cannot be perched. One already perched can still be unperched.
    static let ignoredKey = "ignoredApps"
    /// Apps that temporarily suspend Perch while they are frontmost.
    static let pauseAppsKey = "pauseApps"
    /// The end of the title bar each app's automatic placement looks at
    /// first, for apps given their own on the button's menu or in Settings.
    /// Others follow Settings' choice for every app (`BadgeSide.key`).
    static let sidesKey = "badgeSides"

    /// Where the automatic placement last put the button in each app, so an
    /// app added in Settings starts from there rather than from the corner.
    @MainActor static var lastAutomatic: [String: BadgePosition] = [:]

    /// From the edge, as the automatic placement would have it with nothing
    /// in the way, to half the widest display: a dragged button is measured
    /// from the nearer edge, so never further than half the window.
    static let range: ClosedRange<Double> = Double(TitleBarSlot.margin)...3000
    /// Heights within the title bar strip: from the window's top edge to the
    /// bottom of the tallest unified toolbar, a 52pt one, and a little more.
    static let topRange: ClosedRange<Double> = 0...32

    /// Apps known to need a distance. Listed in Settings like any other, so
    /// what Perch is doing is visible and can be changed or removed.
    static let builtIn: [String: Double] = [
        // Inbox and help buttons at the right of its own title bar, which it
        // describes only seconds after first being asked, and piecemeal.
        "com.hnc.Discord": 90,
        // Describes nothing in its title bar, so the button went to the
        // corner, over the right sidebar's toggle, which every window has.
        // Surveyed 2026-11-18 alongside Chrome, VS Code, Messages, ChatGPT
        // and Claude, which needed nothing, and Music and Photos, where the
        // button sits at the end of the search field, which is acceptable.
        "md.obsidian": 40,
    ]

    /// Every app with a position, built-in ones included. A value that cannot
    /// be read is dropped rather than taking every other one with it.
    static func all(in defaults: UserDefaults = .standard) -> [String: BadgePosition] {
        let removed = Set(defaults.stringArray(forKey: removedKey) ?? [])
        return builtIn.filter { !removed.contains($0.key) }
            .mapValues { BadgePosition(anchor: .right, distance: $0) }
            .merging((defaults.dictionary(forKey: key) ?? [:]).compactMapValues(BadgePosition.init(stored:))) { _, mine in mine }
    }

    static func set(_ position: BadgePosition, for bundleID: String, in defaults: UserDefaults = .standard) {
        var own = defaults.dictionary(forKey: key) ?? [:]
        own[bundleID] = position.stored
        // One write, so nothing ever reads half a position.
        defaults.set(own, forKey: key)
        var removed = defaults.stringArray(forKey: removedKey) ?? []
        if removed.contains(bundleID) {
            removed.removeAll { $0 == bundleID }
            defaults.set(removed, forKey: removedKey)
        }
    }

    static func onlyWhenPinned(in defaults: UserDefaults = .standard) -> Set<String> {
        Set(defaults.stringArray(forKey: onlyWhenPinnedKey) ?? [])
    }

    static func setOnlyWhenPinned(_ on: Bool, for bundleID: String, in defaults: UserDefaults = .standard) {
        var ids = onlyWhenPinned(in: defaults)
        guard ids.contains(bundleID) != on else { return }
        if on { ids.insert(bundleID) } else { ids.remove(bundleID) }
        defaults.set(ids.sorted(), forKey: onlyWhenPinnedKey)
    }

    static func ignored(in defaults: UserDefaults = .standard) -> Set<String> {
        Set(defaults.stringArray(forKey: ignoredKey) ?? [])
    }

    static func setIgnored(_ on: Bool, for bundleID: String, in defaults: UserDefaults = .standard) {
        var ids = ignored(in: defaults)
        guard ids.contains(bundleID) != on else { return }
        if on { ids.insert(bundleID) } else { ids.remove(bundleID) }
        defaults.set(ids.sorted(), forKey: ignoredKey)
    }

    static func pauseApps(in defaults: UserDefaults = .standard) -> Set<String> {
        Set(defaults.stringArray(forKey: pauseAppsKey) ?? [])
    }

    static func setPauseApp(_ on: Bool, for bundleID: String, in defaults: UserDefaults = .standard) {
        var ids = pauseApps(in: defaults)
        guard ids.contains(bundleID) != on else { return }
        if on { ids.insert(bundleID) } else { ids.remove(bundleID) }
        defaults.set(ids.sorted(), forKey: pauseAppsKey)
    }

    /// A distance or height dragged, typed or read back: in whole points, or
    /// `step`, within `range` or `topRange`.
    static func validated(_ value: Double, in range: ClosedRange<Double> = range, step: Double = 1) -> Double {
        guard value.isFinite else { return range.lowerBound }
        return min(max((value / step).rounded() * step, range.lowerBound), range.upperBound)
    }

    /// The position an app added in Settings starts at: its built-in one, or
    /// `automatic`, where the button already is (see `lastAutomatic`).
    static func starting(for bundleID: String, automatic: BadgePosition?) -> BadgePosition {
        builtIn[bundleID].map { BadgePosition(anchor: .right, distance: $0) }
            ?? automatic ?? BadgePosition(anchor: .right, distance: range.lowerBound)
    }

    static func sides(in defaults: UserDefaults = .standard) -> [String: BadgeSide] {
        (defaults.dictionary(forKey: sidesKey) ?? [:]).compactMapValues { ($0 as? String).flatMap(BadgeSide.init) }
    }

    static func setSide(_ side: BadgeSide?, for bundleID: String, in defaults: UserDefaults = .standard) {
        var own = defaults.dictionary(forKey: sidesKey) ?? [:]
        guard own[bundleID] as? String != side?.rawValue else { return }
        own[bundleID] = side?.rawValue
        defaults.set(own, forKey: sidesKey)
    }

    /// Place the app's button automatically again, looking at `side` first:
    /// its position goes, its other settings stay.
    static func placeAutomatically(at side: BadgeSide, for bundleID: String, in defaults: UserDefaults = .standard) {
        removePosition(bundleID, in: defaults)
        setSide(side, for: bundleID, in: defaults)
    }

    /// Give the app a position, starting from where its button is now.
    @MainActor static func setStartingPosition(for bundleID: String) {
        set(starting(for: bundleID, automatic: lastAutomatic[bundleID]), for: bundleID)
    }

    /// Add an app with automatic placement from the current global side,
    /// unless a rule was added after the menu opened.
    static func addApp(_ bundleID: String, currentSide: BadgeSide, in defaults: UserDefaults = .standard) {
        guard !settingsSnapshot(in: defaults).configuredApps.contains(bundleID) else { return }
        placeAutomatically(at: currentSide, for: bundleID, in: defaults)
    }

    /// The end of the title bar an app's automatic placement looks at first:
    /// its own, or failing that the one chosen for every app.
    static func side(for bundleID: String, sides: [String: BadgeSide], everyApp: BadgeSide) -> BadgeSide {
        sides[bundleID] ?? everyApp
    }

    /// How the app's button is placed: a position, set or built in, wins.
    static func placement(for bundleID: String, offsets: [String: BadgePosition], sides: [String: BadgeSide],
                          everyApp: BadgeSide) -> ButtonPlacement {
        offsets[bundleID] != nil ? .custom : .automatic(side(for: bundleID, sides: sides, everyApp: everyApp))
    }

    /// Place the app's button as chosen on its menu or in Settings.
    @MainActor static func apply(_ placement: ButtonPlacement, for bundleID: String) {
        switch placement {
        case .automatic(let side): placeAutomatically(at: side, for: bundleID)
        case .custom: setStartingPosition(for: bundleID)
        }
    }

    /// Forget everything about the app: automatic placement at the side
    /// chosen for every app, a button on every window, and not ignored.
    static func remove(_ bundleID: String, in defaults: UserDefaults = .standard) {
        setOnlyWhenPinned(false, for: bundleID, in: defaults)
        setIgnored(false, for: bundleID, in: defaults)
        setPauseApp(false, for: bundleID, in: defaults)
        setSide(nil, for: bundleID, in: defaults)
        removePosition(bundleID, in: defaults)
    }

    /// Forget the app's position, built-in or its own.
    private static func removePosition(_ bundleID: String, in defaults: UserDefaults) {
        var own = defaults.dictionary(forKey: key) ?? [:]
        if own.removeValue(forKey: bundleID) != nil { defaults.set(own, forKey: key) }
        if builtIn[bundleID] != nil {
            var removed = defaults.stringArray(forKey: removedKey) ?? []
            if !removed.contains(bundleID) {
                removed.append(bundleID)
                defaults.set(removed, forKey: removedKey)
            }
        }
    }

}

/// How an app's perch button is placed: by the automatic search, looking at
/// one end of the title bar first, or at a position of the app's own.
nonisolated enum ButtonPlacement: Hashable, Sendable {
    case automatic(BadgeSide)
    case custom
}

/// What a perch button's place along the title bar is measured from.
///
/// Title bar contents hang from one of three places: the left edge (the
/// traffic lights and what follows them), the right edge, or the middle (a
/// centred toolbar). A button beside an edge's group keeps its distance from
/// that edge as the window is resized. One in the open space between groups
/// keeps its share of the width, which keeps it in the gap: halfway between a
/// centred group and the right edge, the gap moves three-quarters as far as
/// the edge, and so does a point three-quarters across.
nonisolated enum BadgeAnchor: String, CaseIterable, Sendable {
    /// Points from the left edge.
    case left
    /// Points from the right edge.
    case right
    /// Percent across the window, to the button's middle.
    case across

    /// A dropped button this close to an edge, as a share of the window's
    /// width, belongs to that edge's group: but never further in than
    /// `maxEdgeZone`, past which a very wide window's title bar is open space
    /// between groups.
    static let edgeZone: CGFloat = 0.25
    static let maxEdgeZone: CGFloat = 400
}

/// Where an app's perch button goes, set by dragging it or in Settings.
nonisolated struct BadgePosition: Equatable, Sendable {
    var anchor: BadgeAnchor
    /// Points from the anchor edge to the button's nearer side, or for
    /// `across`, percent of the window's width to the button's middle.
    var distance: Double
    /// From the window's top edge to the button's, or nil to line it up with
    /// the window's own buttons.
    var top: Double?

    init(anchor: BadgeAnchor, distance: Double, top: Double? = nil) {
        self.anchor = anchor
        self.distance = anchor == .across
            ? BadgeOffsets.validated(distance, in: 0...100, step: 0.01)
            : BadgeOffsets.validated(distance)
        self.top = top.map { BadgeOffsets.validated($0, in: BadgeOffsets.topRange) }
    }

    /// How it is kept in the defaults: a number for a distance from the right
    /// edge at the window buttons' height, which is all a position was before
    /// it could be dragged, and otherwise the parts by name.
    var stored: Any {
        guard anchor != .right || top != nil else { return distance }
        var parts: [String: Any] = ["anchor": anchor.rawValue, "distance": distance]
        parts["top"] = top
        return parts
    }

    /// One read back from the defaults, or nil if it is not one.
    init?(stored: Any) {
        if let distance = stored as? NSNumber {
            self.init(anchor: .right, distance: distance.doubleValue)
            return
        }
        guard let parts = stored as? [String: Any],
              let distance = parts["distance"] as? NSNumber,
              let anchor = (parts["anchor"] as? String).flatMap(BadgeAnchor.init(rawValue:)) else { return nil }
        self.init(anchor: anchor, distance: distance.doubleValue, top: (parts["top"] as? NSNumber)?.doubleValue)
    }

    /// A button `right` from the right edge of a window this wide, measured
    /// from whichever edge is nearer.
    static func nearerEdge(right: CGFloat, width: CGFloat, side: CGFloat, top: Double? = nil) -> BadgePosition {
        let fromLeft = width - right - side
        return fromLeft < right
            ? BadgePosition(anchor: .left, distance: Double(fromLeft), top: top)
            : BadgePosition(anchor: .right, distance: Double(right), top: top)
    }

    /// Whether the button fits a window this wide: not past the other edge,
    /// nor over the traffic lights, which end `leftClear` from the left edge.
    func fits(width: CGFloat, side: CGFloat, leftClear: CGFloat) -> Bool {
        let right = right(width: width, side: side)
        return right >= TitleBarSlot.margin && width - right - side >= leftClear
    }

    /// From the window's right edge to the button's.
    private func right(width: CGFloat, side: CGFloat) -> CGFloat {
        switch anchor {
        case .right: CGFloat(distance)
        case .left: width - CGFloat(distance) - side
        case .across: width * (1 - CGFloat(distance) / 100) - side / 2
        }
    }

    /// The spot on a window this wide, or nil when the button would not fit
    /// there: past the other edge, or over the traffic lights, which start
    /// `leftClear` from the left edge. A window narrowed since the button was
    /// put there gets the automatic placement until it is wide enough again.
    ///
    /// - Parameter automaticTop: the height lining up with the window's own
    ///   buttons, for a position without a height of its own.
    func spot(width: CGFloat, side: CGFloat, leftClear: CGFloat, automaticTop: CGFloat) -> BadgeSpot? {
        guard fits(width: width, side: side, leftClear: leftClear) else { return nil }
        return BadgeSpot(right: right(width: width, side: side), top: top.map { CGFloat($0) } ?? automaticTop)
    }

    /// Where a button dropped with its bottom-left corner at `origin` on a
    /// window with this frame belongs, both in AppKit's screen coordinates:
    /// from the nearer edge if close to it, otherwise a share of the width
    /// (see `BadgeAnchor`). Dropped on `automaticTop`, the window buttons'
    /// line, it keeps to that line wherever the app draws it.
    static func dropped(at origin: CGPoint, on frame: CGRect, side: CGFloat,
                        automaticTop: CGFloat?) -> BadgePosition {
        let fromLeft = origin.x - frame.minX
        let fromRight = frame.maxX - origin.x - side
        let zone = min(frame.width * BadgeAnchor.edgeZone, BadgeAnchor.maxEdgeZone)
        let top = frame.maxY - origin.y - side
        let height = top == automaticTop ? nil : Double(top)
        if min(fromLeft, fromRight) > zone {
            // Rounded toward the middle, so the share kept never puts the
            // button nearer an edge, and the traffic lights, than it was.
            // A value a hair off a whole hundredth, from floating point, is
            // that hundredth.
            let middle = origin.x + side / 2
            let raw = Double((middle - frame.minX) / frame.width * 10_000)
            let whole = abs(raw - raw.rounded()) < 1e-6 ? raw.rounded() : raw
            let across = whole.rounded(middle < frame.midX ? .up : .down) / 100
            return BadgePosition(anchor: .across, distance: across, top: height)
        }
        return nearerEdge(right: fromRight, width: frame.width, side: side, top: height)
    }

    /// Where a button being dragged on a window with this frame may go: the
    /// nearest bottom-left corner to `origin` that keeps it within the title
    /// bar strip, clear of the right edge and of the traffic lights. Nil for a
    /// window too narrow to move it on.
    ///
    /// Its height snaps to whichever of `lines` (heights below the window's
    /// top edge: the window buttons', a control's beside it) is within
    /// `snapDistance`, as a drawing app snaps to guides, since a button lined
    /// up with what is beside it is nearly always what is wanted. The line it
    /// snapped to comes back too.
    static func dragOrigin(_ origin: CGPoint, on frame: CGRect, side: CGFloat, leftClear: CGFloat,
                           lines: [CGFloat] = []) -> (origin: CGPoint, line: CGFloat?)? {
        // Whole points, rounded inward, so that what is saved, rounded
        // itself, still fits the window it was dropped on.
        let minX = (frame.minX + leftClear).rounded(.up)
        let maxX = (frame.maxX - side - TitleBarSlot.margin).rounded(.down)
        guard minX <= maxX, origin.x.isFinite, origin.y.isFinite else { return nil }
        let range = BadgeOffsets.topRange
        let proposed = min(max((frame.maxY - side - origin.y).rounded(), CGFloat(range.lowerBound)),
                           CGFloat(range.upperBound))
        let line = lines.filter { abs($0 - proposed) <= snapDistance }
            .min { abs($0 - proposed) < abs($1 - proposed) }
        return (CGPoint(x: min(max(origin.x.rounded(), minX), maxX), y: frame.maxY - side - (line ?? proposed)), line)
    }

    /// How far, up or down, a dragged button stays on a line before it leaves it.
    static let snapDistance: CGFloat = 8
}
