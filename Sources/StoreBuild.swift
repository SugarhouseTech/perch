/// What the Mac App Store build may ask macOS for.
///
/// That build runs in the App Sandbox, and the APIs Accessibility gates do not
/// work there: `AXIsProcessTrusted()` stays false whatever System Settings
/// says, so nothing about another app's windows can be read or changed through
/// Accessibility. The store build finds windows through the window list
/// instead, which Screen Recording covers, and leaves out what only
/// Accessibility can do. Each place that differs asks here, so the full build
/// keeps doing exactly what it did.
nonisolated enum StoreBuild {
    #if PERCH_MAS
    static let isSandboxed = true
    #else
    static let isSandboxed = false
    #endif

    /// Whether to ask other apps about their windows through Accessibility.
    static var usesAccessibility: Bool { !isSandboxed }

    /// Whether clicks and scrolls on a perched window may be sent on to the
    /// real one. Sending them needs Accessibility, or the separate permission
    /// to post events, which App Review has refused as Accessibility used for
    /// something other than accessibility. The store build hands a click over
    /// to the real window instead.
    static var forwardsEvents: Bool { !isSandboxed }
}
