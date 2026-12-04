import Foundation

/// Which of Perch's three builds this is, and the decisions that differ
/// between them. One codebase makes all three; `Package.swift` picks the
/// build from the environment:
///
/// - `source`: a plain `swift build` or `make app`. Free, updated by hand.
/// - `direct`: `PERCH_DIRECT=1`, the download sold at sugarhouse.tech. It
///   adds Sparkle for updates and the trial and licence, which a source
///   build does not even compile: that code sits behind `#if PERCH_DIRECT`
///   (`Updater`, `Licensing` and the views that show them).
/// - `store`: `PERCH_MAS=1`, the Mac App Store build (docs/app-store.md). It
///   runs in the App Sandbox, where the APIs Accessibility gates do not work:
///   `AXIsProcessTrusted()` stays false whatever System Settings says. So it
///   finds windows through the window list, which Screen Recording covers,
///   and leaves out what only Accessibility can do. The store sells and
///   updates it.
///
/// Everything else is shared. A place that differs asks here, rather than
/// testing a compile flag, unless the code it needs is compiled out.
nonisolated enum Edition: Sendable {
    case source, direct, store

    static let current: Edition = {
        #if PERCH_MAS
        .store
        #elseif PERCH_DIRECT
        .direct
        #else
        .source
        #endif
    }()

    /// Whether to ask other apps about their windows through Accessibility.
    var usesAccessibility: Bool { self != .store }

    /// Whether clicks and scrolls on a perched window may be sent on to the
    /// real one. Sending them needs Accessibility, or the separate permission
    /// to post events, which App Review has refused as Accessibility used for
    /// something other than accessibility. The store build hands a click over
    /// to the real window instead.
    var forwardsEvents: Bool { self != .store }

    /// Whether Perch turns on opening at login by itself, on its first
    /// launch. The store allows that only when the user asks (guideline
    /// 2.4.5(iii)).
    var opensAtLoginOnFirstLaunch: Bool { self != .store }

    /// A link to read more about Perch: its name in Settings, its line in
    /// the About window, and the symbol beside that line.
    struct Link: Sendable {
        let title: String
        let aboutLine: String
        let symbol: String
        let url: URL
    }

    /// Where Settings and About send people to read about Perch. The store
    /// build may not point anywhere that sells the download (guideline
    /// 3.1.1), and the website's page for Perch does, so it gets the guide.
    var helpLink: Link {
        switch self {
        case .source, .direct:
            Link(title: "Perch Website", aboutLine: "sugarhouse.tech/products/perch", symbol: "globe",
                 url: PerchInfo.website)
        case .store:
            Link(title: "Perch Guide", aboutLine: "Perch Guide", symbol: "book", url: PerchInfo.guide)
        }
    }
}
