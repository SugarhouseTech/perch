/// Sparkle supplies one continuation for a staged background update. While
/// we hold it, Sparkle cannot start another check, including a manual one.
nonisolated enum AutomaticInstall: Equatable {
    case idle
    case waitingForUnperch
    case restarting
    case returningToSparkle(manualCheck: Bool)

    /// A transition consumes the continuation. Sparkle then asks whether it
    /// may relaunch. A veto ends this install attempt, freeing the updater to
    /// schedule another check or show the update the user just asked for.
    func handoff(hasPerches: Bool, enabled: Bool, manualCheck: Bool = false) -> Self? {
        guard self == .waitingForUnperch else { return nil }
        if manualCheck || !enabled {
            return .returningToSparkle(manualCheck: manualCheck)
        }
        return hasPerches ? nil : .restarting
    }

    func allowsRelaunch(hasPerches: Bool, enabled: Bool) -> Bool {
        switch self {
        case .idle: true // A user chose Install and Relaunch in Sparkle.
        case .restarting: enabled && !hasPerches
        case .waitingForUnperch, .returningToSparkle: false
        }
    }
}
