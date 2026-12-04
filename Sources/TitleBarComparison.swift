import CoreGraphics
import Foundation

/// Whether the full build also looks at title bars, as the store build does
/// (`TitleBarPixels`), to learn where that agrees with asking the app.
///
/// Off by default, and local only. Turn on with
///   defaults write tech.sugarhouse.Perch titleBarPixels -string shadow
/// (or `fallback`); each window is then looked at once per size and title,
/// and the two answers are written side by side to
///   ~/Library/Logs/Perch/titlebar-compare.tsv
/// Window titles are not recorded.
nonisolated enum PixelCheck: String, Sendable {
    case off
    /// Accessibility places the button; the look is only compared with it.
    case shadow
    /// The same, and the look's answer is used where Accessibility found no
    /// control or no spot, or put the button on something drawn
    /// (`TitleBarSlotFinder.prefersLook`).
    case fallback

    static let key = "titleBarPixels"

    static func stored(in defaults: UserDefaults) -> PixelCheck {
        defaults.string(forKey: key).flatMap(PixelCheck.init(rawValue:)) ?? .off
    }
}

/// One window's two answers, once Accessibility has settled. Spots are
/// distances from the window's left edge to the button's, nil for none.
nonisolated struct TitleBarComparison {
    var app: String
    var width: CGFloat
    var side: BadgeSide
    /// Accessibility's answer on its first try, and when it settled.
    var axFirst: CGFloat?
    var axFinal: CGFloat?
    var axTries: Int
    /// How many points Accessibility named a control under.
    var axControls: Int
    var axTop: CGFloat
    /// Whether the capture shows something drawn under Accessibility's spot;
    /// nil when it gave none, or the app has a position of its own.
    var axCovers: Bool?
    var pixel: CGFloat?
    var pixelTop: CGFloat?
    /// The capture could not be made, or took too long.
    var lookFailed: Bool
    /// The app's own position (built in, or dragged), if it has one: then
    /// Accessibility was asked only for the height, and the look is compared
    /// with this.
    var own: CGFloat?

    /// Spots this close count as the same: a search step and a little.
    static let tolerance: CGFloat = 8

    static let columns = [
        "app", "width", "side", "ax_first", "ax_final", "ax_tries", "ax_controls", "ax_top",
        "ax_covers", "pixel", "pixel_top", "own", "first_verdict", "verdict",
    ]

    /// How the look compares with what placed the button: the app's own
    /// position if it has one, otherwise Accessibility's settled answer.
    var verdict: String {
        if lookFailed { return "look-failed" }
        return Self.compare(own ?? axFinal, pixel)
    }

    /// The same for Accessibility's first answer, which for an app that
    /// builds its tree lazily is the one shown until the later tries.
    var firstVerdict: String {
        guard own == nil, !lookFailed else { return "-" }
        return Self.compare(axFirst, pixel)
    }

    private static func compare(_ placed: CGFloat?, _ looked: CGFloat?) -> String {
        switch (placed, looked) {
        case (nil, nil): "same"
        case (nil, _): "ax-none"
        case (_, nil): "pixel-none"
        case let (a?, b?): abs(a - b) <= tolerance ? "same" : "differ"
        }
    }

    /// The row's fields, in the order of `columns`.
    var fields: [String] {
        func n(_ value: CGFloat?) -> String { value.map { "\(Int($0.rounded()))" } ?? "-" }
        return [
            app, n(width), side.rawValue, n(axFirst), n(axFinal), "\(axTries)", "\(axControls)", n(axTop),
            axCovers.map { $0 ? "yes" : "no" } ?? "-", n(pixel), n(pixelTop), n(own), firstVerdict, verdict,
        ]
    }

    @MainActor static let log = TSVLog(file: "titlebar-compare.tsv", columns: columns)
}
