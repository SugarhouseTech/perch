import Foundation

/// Who makes Perch and where to find out more, for the About window and
/// Settings alike.
enum PerchInfo {
    nonisolated static let website = URL(string: "https://sugarhouse.tech/products/perch/")!
    static let source = URL(string: "https://github.com/SugarhouseTech/perch")!
    nonisolated static let guide = URL(string: "https://github.com/SugarhouseTech/perch/blob/main/docs/guide.md")!
    static let windowPin = URL(string: "https://github.com/PerpetualBeta/WindowPin")!
    static let supportAddress = "support@sugarhouse.tech"
    static let thanksText = (try? AttributedString(markdown:
        "Perch grew from WindowPin, by Jonathan Hollin of [Jorvik Software](https://jorviksoftware.cc/), who shared it freely.\nThank you, Jonathan.",
        options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)))
        ?? AttributedString("Perch grew from WindowPin, by Jonathan Hollin of Jorvik Software, who shared it freely.\nThank you, Jonathan.")

    static var version: String {
        let info = Bundle.main.infoDictionary ?? [:]
        let short = info["CFBundleShortVersionString"] as? String ?? "1.0"
        guard let build = info["CFBundleVersion"] as? String, build != short else { return short }
        return "\(short) (\(build))"
    }

    /// A support email that already says which Perch and which macOS, the
    /// first two questions any reply would ask.
    static var supportMail: URL {
        let os = ProcessInfo.processInfo.operatingSystemVersion
        var parts = URLComponents()
        parts.scheme = "mailto"
        parts.path = supportAddress
        parts.queryItems = [URLQueryItem(
            name: "subject",
            value: "Perch \(version) on macOS \(os.majorVersion).\(os.minorVersion)")]
        return parts.url ?? URL(string: "mailto:\(supportAddress)")!
    }
}
