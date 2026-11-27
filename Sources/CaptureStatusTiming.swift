import Foundation

/// Delays routine starting/reconnecting notices until capture has been
/// continuously pending while the pin is visible.
nonisolated struct CaptureStatusTiming {
    static let noticeDelay: TimeInterval = 0.35

    enum Decision: Equatable {
        case hidden
        case wait(TimeInterval)
        case show
    }

    private var pendingSince: TimeInterval?
    private var hasShown = false

    mutating func update(isPending: Bool, isVisible: Bool, now: TimeInterval) -> Decision {
        guard isPending, isVisible else {
            reset()
            return .hidden
        }

        if hasShown { return .show }
        if pendingSince == nil { pendingSince = now }
        let elapsed = now - (pendingSince ?? now)
        guard elapsed >= Self.noticeDelay else { return .wait(Self.noticeDelay - elapsed) }
        hasShown = true
        return .show
    }

    mutating func reset() {
        pendingSince = nil
        hasShown = false
    }
}
