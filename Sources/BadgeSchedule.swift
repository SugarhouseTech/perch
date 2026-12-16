import Foundation

// The timing decisions behind `PinBadgeController`, kept apart from its timers
// and Accessibility calls so they can be tested with time passed in. Each
// type here only answers "should this run now?"; the controller does the work.

/// When the badges refresh and how long they are followed afterwards.
///
/// The controller owns one timer that fires every `tickInterval` while this
/// says it should run. Nothing runs by itself: with no events, `isFollowing`
/// stays false and no refresh is ever due.
nonisolated struct BadgeSchedule {

    /// Refreshes closer together than this are one burst.
    static let burstGap: TimeInterval = 0.05
    /// How long a refresh that follows keeps the timer going.
    static let followAfterRefresh: TimeInterval = 1
    /// How long a put-off refresh keeps it going: just enough to be picked up.
    static let followAfterPutOff: TimeInterval = 0.2
    static let tickInterval: TimeInterval = 0.1
    /// The focused window is read on every this-many-th tick.
    static let focusReadEvery = 3

    /// When the last refresh ran, whether one was put off since, and until
    /// when the timer is wanted regardless of the mouse.
    private(set) var lastRefresh: TimeInterval = -.infinity
    private(set) var refreshPending = false
    private(set) var followUntil: TimeInterval = -.infinity
    /// Whether the controller has a timer running.
    private(set) var isFollowing = false
    private var ticks = 0

    struct Refresh: Equatable {
        /// Do the whole refresh now. False: it was put off for the next tick.
        var runsNow: Bool
        /// The controller should create its timer.
        var startsTimer: Bool
    }

    /// Something reported a change.
    ///
    /// An app can report a moved window dozens of times a second, so a refresh
    /// within `burstGap` of the last is put off and picked up by the timer.
    ///
    /// - Parameters:
    ///   - following: false for a mouse button going down or up, which is
    ///     followed only while the button is held.
    ///   - buttonHeld: a mouse button is down right now.
    mutating func refresh(following: Bool, buttonHeld: Bool, now: TimeInterval) -> Refresh {
        if following { extend(to: now + Self.followAfterRefresh) }
        if now - lastRefresh < Self.burstGap {
            refreshPending = true
            extend(to: now + Self.followAfterPutOff)
            return Refresh(runsNow: false, startsTimer: startFollowing())
        }
        lastRefresh = now
        refreshPending = false
        return Refresh(runsNow: true, startsTimer: (following || buttonHeld) ? startFollowing() : false)
    }

    enum Tick: Equatable {
        /// Nothing left to follow: the controller drops its timer.
        case stop
        /// A refresh was put off: do it now, then update.
        case runPendingRefresh
        /// Read the focused window, then update.
        case readFocusedWindow
        /// Just update.
        case update
    }

    mutating func tick(now: TimeInterval, buttonHeld: Bool) -> Tick {
        // The follow window limits extra updates. A delayed tick still owes
        // the last refresh, even if nothing else wakes the app after it.
        guard refreshPending || now < followUntil || buttonHeld else {
            isFollowing = false
            return .stop
        }
        ticks += 1
        if refreshPending {
            refreshPending = false
            lastRefresh = now
            return .runPendingRefresh
        }
        return ticks % Self.focusReadEvery == 0 ? .readFocusedWindow : .update
    }

    private mutating func extend(to time: TimeInterval) { followUntil = max(followUntil, time) }

    private mutating func startFollowing() -> Bool {
        guard !isFollowing else { return false }
        isFollowing = true
        ticks = 0
        return true
    }
}

/// How often an app that refuses Accessibility notifications is asked again.
/// Asking a hung app waits on it, on the main thread.
nonisolated struct RefusalBackoff {

    /// A second the first time, as an app just launched often answers a
    /// moment later; five after that.
    static let firstWait: TimeInterval = 1
    static let laterWait: TimeInterval = 5
    /// The one scheduled retry, just after `firstWait`.
    static let retryDelay: TimeInterval = 1.05

    /// A refusal this old is forgotten, and the app starts over as if it had
    /// never refused.
    static let memory: TimeInterval = 60

    /// Each app that refused, when it was last asked and how long it waits.
    /// Per app: remembering only the last one meant switching between two
    /// refusing apps asked each again on every switch, each ask waiting on a
    /// hung app on the main thread.
    private var refusals: [Int32: (askedAt: TimeInterval, wait: TimeInterval)] = [:]

    func mayAsk(pid: Int32, now: TimeInterval) -> Bool {
        guard let r = refusals[pid], now - r.askedAt < Self.memory else { return true }
        return now - r.askedAt >= r.wait
    }

    /// The app refused. Returns whether to schedule one retry, so a launching
    /// app is not left unobserved until the next click; a hung one waits for those.
    mutating func refused(pid: Int32, now: TimeInterval) -> Bool {
        let earlier = refusals[pid].flatMap { now - $0.askedAt < Self.memory ? $0 : nil }
        if refusals.count > 32 { refusals = refusals.filter { now - $0.value.askedAt < Self.memory } }
        refusals[pid] = (now, earlier == nil ? Self.firstWait : Self.laterWait)
        return earlier == nil
    }
}

/// The single pending title-bar retry deadline. Keeping this state pure lets
/// the controller preserve an existing timer across unrelated updates.
nonisolated struct SlotRetrySchedule {
    private(set) var deadline: TimeInterval?

    /// Returns true when the requested deadline differs from the current one.
    mutating func set(_ next: TimeInterval?) -> Bool {
        guard deadline != next else { return false }
        deadline = next
        return true
    }

    /// Consume only the timer that still owns this deadline, and only once due.
    mutating func consume(_ expected: TimeInterval) -> Bool {
        guard deadline == expected else { return false }
        deadline = nil
        return true
    }
}

/// Only the offer to perch disappears. A dialog or sheet can be useful
/// to keep in sight, so require a dedicated prompt helper or an alert.
nonisolated struct FocusedPrompt {
    enum Reading: Equatable {
        case subrole(String?)
        case busy
    }

    private var last: (pid: Int32, id: UInt32, alert: Bool?)?

    static func isPromptHelper(_ bundleID: String) -> Bool {
        switch bundleID {
        case "com.apple.SecurityAgent", "com.apple.accessibility.universalAccessAuthWarn",
             "com.apple.UserNotificationCenter": true
        default: false
        }
    }

    /// A missing subrole is a valid answer. A busy app gets one more
    /// chance on the next update, without starting a timer or hiding
    /// ordinary windows' buttons while we wait.
    mutating func isAlert(pid: Int32, id: UInt32, subrole: () -> Reading) -> Bool {
        let sameWindow = last?.pid == pid && last?.id == id
        if sameWindow, let alert = last?.alert { return alert }
        let reading = subrole()
        if reading == .busy && !sameWindow {
            last = (pid, id, nil)
            return false
        }
        let alert = reading == .subrole("AXModalAlert")
        last = (pid, id, alert)
        return alert
    }
}

nonisolated enum BadgePlacement {

    /// The floating pin shows the window scaled to its own size, so a spot
    /// found on the window scales with it, and stays clear of both edges.
    static func scaledSpot(_ spot: BadgeSpot, windowWidth: CGFloat, overlayWidth: CGFloat,
                           side: CGFloat) -> BadgeSpot {
        var scaled = spot.scaled(by: overlayWidth / windowWidth)
        scaled.right = min(max(scaled.right, TitleBarSlot.margin), overlayWidth - side * 2)
        scaled.top = max(scaled.top, 0)
        return scaled
    }

    /// What to do with the focused window when its app did not answer, busy
    /// or failing the question for a moment.
    /// A busy app can miss the short wait, and hiding the badge then would also
    /// end the checks still waiting on its title bar, so the last window is
    /// kept, but only for the same app.
    static func focusedAfterNoAnswer<W>(last: W?, lastPID: (W) -> Int32, answeringPID: Int32) -> W? {
        guard let last, lastPID(last) == answeringPID else { return nil }
        return last
    }
}
