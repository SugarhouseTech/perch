import AppKit

/// Small perch buttons in windows' title bars.
///
/// - On every perched window, a button with a perched robin: click it to
///   unperch. It follows the floating copy while that is showing, and the
///   real window while you are in its app.
/// - On the window you are working in, a faint button with a robin in flight:
///   click it to perch that window.
///
/// Each badge is Perch's own small window, ordered just above the window it
/// belongs to, so anything covering that window covers the badge too. The one
/// on the window in use sits a layer up, as nothing ordinary covers that
/// window. Both kinds can be turned off in Settings.
///
/// The app makes one, which lives as long as the app, so it never removes its
/// observers and has no deinit.
final class PinBadgeController {

    static let pinnedKey = "badgePinnedWindows"
    /// The focused window's button: see `updateFocusedBadge`.
    static let focusedLevel = NSWindow.Level(rawValue: NSWindow.Level.normal.rawValue + 1)
    static let focusedKey = "badgeFocusedWindow"

    static var showsPinned: Bool { UserDefaults.standard.object(forKey: pinnedKey) as? Bool ?? true }
    static var showsFocused: Bool { UserDefaults.standard.object(forKey: focusedKey) as? Bool ?? true }

    private let tracker: PinnedWindowTracker
    /// Pin or unpin a window, with the same feedback as the shortcut.
    private let toggle: (ForeignWindow) -> Void

    private var pinnedBadges: [UInt32: BadgePanel] = [:]
    private let focusedBadge = BadgePanel(pinned: false)
    private var focusedWindow: ForeignWindow? {
        didSet {
            if focusedWindow == nil {
                focusedElement = nil
                prompt = FocusedPrompt()
            }
        }
    }
    private var focusedElement: AXUIElement?
    private var prompt = FocusedPrompt()
    /// Keeps badges off the window's own title-bar buttons.
    private let slots = TitleBarSlotFinder()
    /// Apps whose windows get a badge only once pinned: see `BadgeOffsets`.
    private var onlyWhenPinned: Set<String> = []
    /// Apps Perch ignores: no buttons on their windows at all.
    private var ignoredApps: Set<String> = []
    private var badgeAppearance = BadgeAppearance.default
    private var trackingPress = false
    private var deferredUpdate = false

    // Nothing here runs on a timer while nothing is happening. A badge only
    // has to move when a window does, and every way a window can change says
    // so: the active app changes, the app reports a window focused, moved or
    // resized, a mouse button goes down (the start of every drag), the Space
    // changes, or a pin is made or removed. Each of those calls `refresh`,
    // which follows closely for a second and then stops. A click is the
    // exception, being by far the most common and usually nothing to do with
    // a window moving: it gets one check, and is followed only for as long as
    // the button stays down.
    //
    // This used to be one timer, ten times a second, for as long as Perch
    // was running, which kept an app that is idle nearly all day awake.

    /// Runs ten times a second, only for a moment after something changed and
    /// while a mouse button is held.
    private var followTimer: Timer?
    /// One quiet wake-up for the next title-bar retry.
    private var slotRetryTimer: Timer?
    private var slotRetrySchedule = SlotRetrySchedule()
    /// When to refresh, follow and stop: see `BadgeSchedule`.
    private var schedule = BadgeSchedule()
    /// Runs twice a second, only while something is pinned: a showing pin
    /// follows its window on a timer of its own, and its badge follows it.
    private var pinnedTimer: Timer?
    /// Waits for titles in the active app to stop changing: see `titleChanged`.
    private var titleTimer: Timer?

    /// Accessibility notifications from the active app.
    private var appObserver: AXObserver?
    private var observedPID: pid_t = 0
    private var isPaused = false
    /// An app that would not take notifications is asked again only now and then.
    private var refusals = RefusalBackoff()
    // An app can report a moved or resized window dozens of times a second,
    // during an animation or a fight between window managers; a burst like
    // that is handled at the follow timer's pace instead of once per report
    // (see `BadgeSchedule.refresh`).

    private var now: TimeInterval { ProcessInfo.processInfo.systemUptime }

    init(tracker: PinnedWindowTracker, toggle: @escaping (ForeignWindow) -> Void) {
        self.tracker = tracker
        self.toggle = toggle

        let workspace = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.activeSpaceDidChangeNotification,
                     NSWorkspace.didHideApplicationNotification,
                     NSWorkspace.didUnhideApplicationNotification,
                     NSWorkspace.didTerminateApplicationNotification] {
            observe(workspace, name)
        }
        observe(.default, NSApplication.didChangeScreenParametersNotification)
        workspace.observeOnMain(NSWorkspace.didTerminateApplicationNotification) { [weak self] note in
            if let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication {
                self?.slots.forget(pid: app.processIdentifier)
            }
        }
        // The two switches and the distances in Settings.
        observe(.default, UserDefaults.didChangeNotification)
        slots.offsets = BadgeOffsets.all()
        tracker.onWillToggle = { [weak self] pid, windowID in
            self?.slots.beginInteraction(pid: pid, windowID: windowID)
        }
        tracker.onWindowClosed = { [weak self] pid, windowID in
            self?.slots.forget(pid: pid, windowID: windowID)
        }
        // The store build looks at a window's title bar in the background.
        slots.onLooked = { [weak self] in
            guard let self, !self.isPaused else { return }
            self.update(restack: false)
        }

        // Mouse buttons need no permission to watch, unlike keys. Clicks on
        // Perch's own windows are not reported here; a click on a badge
        // changes the pinned set, which refreshes by itself.
        _ = NSEvent.addGlobalMonitorForEvents(
            matching: [.leftMouseDown, .leftMouseUp]
        ) { [weak self] _ in self?.refresh(following: false) }

        refresh()
    }

    private func observe(_ center: NotificationCenter, _ name: Notification.Name) {
        center.observeOnMain(name) { [weak self] _ in self?.refresh() }
    }

    /// Hide every badge while an app-specific pause is active.
    func setPaused(_ paused: Bool) {
        guard paused != isPaused else { return }
        isPaused = paused
        guard paused else {
            refresh()
            return
        }

        schedule = BadgeSchedule()
        followTimer?.invalidate()
        followTimer = nil
        titleTimer?.invalidate()
        titleTimer = nil
        scheduleSlotRetry(at: nil)
        pinnedTimer?.invalidate()
        pinnedTimer = nil
        stopObservingApp()
        focusedWindow = nil
        for badge in pinnedBadges.values { badge.orderOut(nil) }
        focusedBadge.orderOut(nil)
    }

    // MARK: - Update

    /// Bring the badges up to date now, and follow closely for the next
    /// second: what was just reported is often the start of something still
    /// going on, such as a drag, an animated resize, or a pin fading in.
    ///
    /// - Parameter following: false for a mouse button going down or up, which
    ///   is followed only while the button is held. If the click did move a
    ///   window, the app says so, and that report is followed as usual.
    func refresh(following: Bool = true) {
        guard !isPaused else { return }
        let decision = schedule.refresh(following: following, buttonHeld: NSEvent.pressedMouseButtons != 0, now: now)
        if decision.startsTimer { startFollowingTimer() }
        // A put-off refresh is part of a burst: the next follow tick picks it up.
        guard decision.runsNow else { return }
        performRefresh()
    }

    /// Even the last event in a burst can start or stop the timer for
    /// perched windows, so deferred refreshes do the same work as immediate ones.
    private func performRefresh() {
        readSettings()
        observeFrontmostApp()
        readFocusedWindow()
        update()

        let anyPinned = Self.showsPinned && !tracker.pinnedWindows.isEmpty
        if anyPinned, pinnedTimer == nil {
            let t = Timer.onMainUnscheduled(every: 0.5, repeats: true) { [weak self] in
                guard let self, !self.isPaused else { return }
                self.update(restack: false)
            }
            t.tolerance = 0.1
            RunLoop.main.add(t, forMode: .common)
            pinnedTimer = t
        } else if !anyPinned {
            pinnedTimer?.invalidate()
            pinnedTimer = nil
        }
    }

    /// What Settings, or dragging a button, says about apps and sides.
    /// Read on every refresh, put off or not: a burst of changes, such as
    /// typing in Settings, is handled as one put-off refresh after the first.
    private func readSettings() {
        slots.offsets = BadgeOffsets.all()
        slots.side = BadgeSide.stored(in: .standard)
        slots.sides = BadgeOffsets.sides()
        slots.pixelCheck = Edition.current.usesAccessibility ? PixelCheck.stored(in: .standard) : .off
        badgeAppearance = BadgeAppearance.stored(in: .standard)
        onlyWhenPinned = BadgeOffsets.onlyWhenPinned()
        ignoredApps = BadgeOffsets.ignored()
    }

    private func startFollowingTimer() {
        guard followTimer == nil else { return }
        // Common modes, so it keeps up during a drag.
        let t = Timer.onMainUnscheduled(every: BadgeSchedule.tickInterval, repeats: true) { [weak self] in self?.follow() }
        RunLoop.main.add(t, forMode: .common)
        followTimer = t
    }

    private func follow() {
        guard !isPaused else {
            followTimer?.invalidate()
            followTimer = nil
            return
        }
        switch schedule.tick(now: now, buttonHeld: NSEvent.pressedMouseButtons != 0) {
        case .stop:
            followTimer?.invalidate()
            followTimer = nil
            return
        case .runPendingRefresh:
            performRefresh()
            return
        case .readFocusedWindow:
            // Asking the front app for its focused window is an Accessibility
            // call, so do it a few times a second rather than every tick.
            readFocusedWindow()
        case .update:
            break
        }
        update()
    }

    private func scheduleSlotRetry(at deadline: TimeInterval?) {
        let requestedDeadline = isPaused ? nil : deadline
        guard let deadline = requestedDeadline else {
            _ = slotRetrySchedule.set(nil)
            slotRetryTimer?.invalidate()
            slotRetryTimer = nil
            return
        }
        guard slotRetrySchedule.set(deadline) || slotRetryTimer == nil else { return }
        slotRetryTimer?.invalidate()
        let delay = max(0.001, deadline - now)
        let timer = Timer.onMainUnscheduled(every: delay, repeats: false) { [weak self] in
            guard let self, !self.isPaused,
                  self.slotRetrySchedule.consume(deadline) else { return }
            self.slotRetryTimer = nil
            self.update(restack: false)
        }
        // Set the absolute fire date explicitly; this timer is only added to
        // the run loop after its deadline is known.
        timer.fireDate = Date(timeIntervalSinceNow: delay)
        RunLoop.main.add(timer, forMode: .common)
        slotRetryTimer = timer
    }

    /// - Parameter restack: put each badge back above its window even if
    ///   nothing about it changed. Done after anything that may have raised a
    ///   window over it; the steady timer for pins only moves badges.
    private func update(restack: Bool = true) {
        guard !trackingPress else {
            deferredUpdate = true
            return
        }
        slots.beginPass()
        updatePinnedBadges(restack: restack)
        updateFocusedBadge()
        // A window's app may not have described its title bar yet: keep
        // checking until it has, or the finder gives up on it.
        scheduleSlotRetry(at: slots.nextRecheckAt)
    }

    /// A click can replace the panel under the pointer. Finish tracking and
    /// applying the action before letting a queued placement change the panel.
    private func trackPress(on badge: BadgePanel, pid: pid_t, windowID: UInt32) {
        badge.onTracking = { [weak self] pressed in
            guard let self else { return }
            self.trackingPress = pressed
            if pressed {
                self.slots.beginInteraction(pid: pid, windowID: windowID)
            } else if self.deferredUpdate {
                self.deferredUpdate = false
                if !self.isPaused { self.update() }
            }
        }
    }

    private func readFocusedWindow() {
        guard badgeAppearance.needsFocus(showsFocused: Self.showsFocused,
                                         showsPinned: Self.showsPinned,
                                         hasPins: !tracker.pinnedWindows.isEmpty) else {
            focusedWindow = nil
            return
        }
        switch Self.focusedForeignWindow() {
        case .window(let window, let element):
            focusedWindow = window
            focusedElement = element
        case .noWindow:
            focusedWindow = nil
        case .noAnswer(let pid, let error):
            // A busy app can miss the short wait: Discord does while starting
            // up. Hiding the badge then would also end the checks still
            // waiting on its title bar. Keep the last answer for the same app;
            // a window it has closed since drops out when its frame is looked up.
            if error == AXError.cannotComplete.rawValue {
                wplog("badge: focused window of pid=\(pid) not answered (err \(error)), keeping last")
            } else {
                wplog("badge: focused window of pid=\(pid) failed (err \(error)), keeping last")
            }
            focusedWindow = BadgePlacement.focusedAfterNoAnswer(
                last: focusedWindow, lastPID: \.ownerPID, answeringPID: pid)
        }
    }

    // MARK: - The active app's window changes

    /// Ask the active app to report when its focused window changes and when
    /// a window moves, is resized or is minimised. Registered on the app, the
    /// notifications cover all its windows. This is what catches a change
    /// made from the keyboard, where no mouse button goes down.
    private func observeFrontmostApp() {
        guard let app = NSWorkspace.shared.frontmostApplication else { return }
        let pid = app.processIdentifier
        guard pid != observedPID else { return }
        stopObservingApp()
        // Without Accessibility there is nothing to register: the badge follows
        // the mouse instead (see `BadgeSchedule`), and a window moved from the
        // keyboard is caught up with at the next click or app switch.
        guard Edition.current.usesAccessibility, pid != ProcessInfo.processInfo.processIdentifier else { return }
        let now = self.now
        guard refusals.mayAsk(pid: pid, now: now) else { return }

        var created: AXObserver?
        guard AXObserverCreate(pid, badgeAXCallback, &created) == .success, let observer = created else { return }
        let element = AXUIElementCreateApplication(pid)
        // Registering waits on the app, on the main thread: never long.
        AXUIElementSetMessagingTimeout(element, 0.1)
        let context = Unmanaged.passUnretained(self).toOpaque()
        var registered = false
        for name in [kAXFocusedWindowChangedNotification, kAXMainWindowChangedNotification,
                     kAXWindowMovedNotification, kAXWindowResizedNotification,
                     kAXWindowMiniaturizedNotification, kAXWindowDeminiaturizedNotification,
                     kAXTitleChangedNotification] {
            if AXObserverAddNotification(observer, element, name as CFString, context) == .success {
                registered = true
            }
        }
        // Nothing registered: no Accessibility yet, or the app is not
        // answering. Leave it unrecorded so a later refresh tries again, but
        // not for a few seconds: each try waits on the app.
        guard registered else {
            if refusals.refused(pid: pid, now: now) {
                DispatchQueue.main.asyncAfter(deadline: .now() + RefusalBackoff.retryDelay) { [weak self] in
                    guard let self, !self.isPaused, self.observedPID == 0,
                          NSWorkspace.shared.frontmostApplication?.processIdentifier == pid else { return }
                    self.refresh(following: false)
                }
            }
            return
        }
        CFRunLoopAddSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .commonModes)
        appObserver = observer
        observedPID = pid
    }

    /// How long titles must be quiet before a pass notes the new one.
    private static let titleQuiet: TimeInterval = 0.3

    /// A title changed in the active app: a window's, which a button placed
    /// after it may now cover, or any other element's. Some change many times
    /// a second (a terminal running a command, a spinner), so this only
    /// waits for them to stop: one pass then notes the window's title, and
    /// the finder decides when, if ever, to place the button again
    /// (`TitleBarSlotFinder.Entry.titleDue`).
    fileprivate func titleChanged() {
        if let titleTimer {
            titleTimer.fireDate = Date(timeIntervalSinceNow: Self.titleQuiet)
            return
        }
        titleTimer = Timer.onMain(every: Self.titleQuiet, repeats: false) { [weak self] in
            guard let self else { return }
            self.titleTimer = nil
            self.refresh(following: false)
        }
    }

    private func stopObservingApp() {
        if let appObserver {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(appObserver), .commonModes)
        }
        appObserver = nil
        observedPID = 0
    }

    private func updatePinnedBadges(restack: Bool) {
        let pinned = (Self.showsPinned ? tracker.pinnedWindows : [])
            .filter { tracker.overlay(for: $0.windowID) != nil && (ignoredApps.isEmpty || !ignoredApps.contains(slots.bundleID(of: $0.ownerPID))) }
        let ids = Set(pinned.map(\.windowID))
        for (id, badge) in pinnedBadges where !ids.contains(id) {
            badge.orderOut(nil)
            pinnedBadges[id] = nil
        }
        for pw in pinned {
            let badge = pinnedBadges[pw.windowID] ?? {
                let b = BadgePanel(pinned: true)
                pinnedBadges[pw.windowID] = b
                return b
            }()
            trackPress(on: badge, pid: pw.ownerPID, windowID: pw.windowID)
            badge.onClick = { [weak self] in
                self?.toggle(ForeignWindow(windowID: pw.windowID, ownerPID: pw.ownerPID,
                                           ownerName: pw.ownerName, windowTitle: pw.windowTitle))
            }
            let (pid, name) = (pw.ownerPID, pw.ownerName)
            badge.contextMenu = { [weak self, weak badge] in
                self?.buttonMenu(pid: pid, appName: name, perched: true) { badge?.onClick?() }
            }
            let active = focusedWindow.map { $0.windowID == pw.windowID && $0.ownerPID == pw.ownerPID } ?? false
            badge.configure(appearance: badgeAppearance, active: active)
            // While the floating pin is showing it is what you see, and it may be
            // cropped or moved away from the real window, so the badge goes on it.
            if let overlay = tracker.overlay(for: pw.windowID), overlay.isPinVisible, overlay.isVisible {
                // A pin cropped down to a sliver would be mostly badge, and the
                // badge would take the clicks meant to move it or clear its
                // crop. Such a pin is unpinned from the menu instead.
                if overlay.frame.width >= BadgePanel.side * 3, overlay.frame.height >= BadgePanel.side * 2,
                   let spot = overlaySpot(pw.windowID, overlay) {
                    // Moved on the window itself, not on a copy at another scale.
                    badge.drag = nil
                    badge.show(on: overlay.frame, at: spot,
                               level: overlay.level, above: overlay.windowNumber, restack: restack)
                } else {
                    badge.orderOut(nil)
                }
            } else if let (frame, title) = Self.onScreen(pw.windowID),
                      let spot = slots.spot(pid: pw.ownerPID, windowID: pw.windowID, frame: frame, title: title,
                                            side: BadgePanel.side) {
                badge.drag = dragTarget(pid: pw.ownerPID, windowID: pw.windowID, frame: frame)
                badge.show(on: frame, at: spot, level: .normal, above: Int(pw.windowID), restack: restack)
            } else {
                badge.orderOut(nil)
            }
        }
    }

    private func isPrompt(_ window: ForeignWindow) -> Bool {
        if FocusedPrompt.isPromptHelper(slots.bundleID(of: window.ownerPID)) { return true }
        // The store build has no Accessibility element. Never guess from
        // a window's title, size or lack of traffic lights.
        guard let element = focusedElement else { return false }
        return prompt.isAlert(pid: window.ownerPID, id: window.windowID) {
            guard AXUIElementSetMessagingTimeout(element, 0.05) == .success else { return .subrole(nil) }
            var value: AnyObject?
            let result = AXUIElementCopyAttributeValue(element, kAXSubroleAttribute as CFString, &value)
            if result == .cannotComplete { return .busy }
            return .subrole(result == .success ? value as? String : nil)
        }
    }

    private func updateFocusedBadge() {
        guard Self.showsFocused, let fw = focusedWindow, !tracker.isPinned(windowID: fw.windowID),
              onlyWhenPinned.isEmpty || !onlyWhenPinned.contains(slots.bundleID(of: fw.ownerPID)),
              ignoredApps.isEmpty || !ignoredApps.contains(slots.bundleID(of: fw.ownerPID)),
              let (frame, title) = Self.onScreen(fw.windowID),
              frame.width >= 200, frame.height >= 120,
              // A window filling a whole display is full screen: a film, a
              // presentation, a game. There is no title bar for the badge to
              // sit in there, only the corner of the content.
              !NSScreen.screens.contains(where: { $0.frame == frame }),
              !isPrompt(fw) else {
            if focusedBadge.isVisible {
                wplog("badge: hiding focused button (\(focusedWindow.map { "wid=\($0.windowID)" } ?? "no focused window"))")
            }
            focusedBadge.orderOut(nil)
            return
        }
        trackPress(on: focusedBadge, pid: fw.ownerPID, windowID: fw.windowID)
        focusedBadge.onClick = { [weak self] in
            // Full details (title and all) for the menu; the badge's own copy is minimal.
            let full = WindowDetector.getFrontmostForeignWindow()
            self?.toggle(full?.windowID == fw.windowID ? full! : fw)
        }
        let (pid, name) = (fw.ownerPID, fw.ownerName)
        focusedBadge.configure(appearance: badgeAppearance, active: true)
        focusedBadge.contextMenu = { [weak self] in
            self?.buttonMenu(pid: pid, appName: name, perched: false) { self?.focusedBadge.onClick?() }
        }
        guard let spot = slots.spot(pid: fw.ownerPID, windowID: fw.windowID, frame: frame, title: title,
                                    side: BadgePanel.side) else {
            focusedBadge.orderOut(nil)
            return
        }
        // One layer above ordinary windows. A click on a window raises it to
        // the top of the ordinary layer, above this button, which is another
        // app's window, until the click's refresh puts the button back: it
        // blinked on every click (measured at 4-9 ms, on mouse up). The window
        // in use is already the front ordinary window, so a layer up covers
        // nothing that should be in front of the button.
        focusedBadge.drag = dragTarget(pid: fw.ownerPID, windowID: fw.windowID, frame: frame)
        focusedBadge.show(on: frame, at: spot, level: Self.focusedLevel, above: Int(fw.windowID))
    }

    /// What right-clicking a button offers: perching or unperching its window,
    /// how the button is placed in the window's app, and leaving the app
    /// alone. Each choice is saved like one made in Settings, which every
    /// button then picks up from the defaults change.
    private func buttonMenu(pid: pid_t, appName: String, perched: Bool, toggle: @escaping () -> Void) -> NSMenu? {
        let id = slots.bundleID(of: pid)
        let menu = NSMenu()
        menu.autoenablesItems = false
        menu.addItem(MenuAction.item(perched ? "Unperch This Window" : "Perch This Window", toggle))
        guard !id.isEmpty else { return menu }
        menu.addItem(.separator())
        let placement = BadgeOffsets.placement(for: id, offsets: slots.offsets, sides: slots.sides, everyApp: slots.side)
        for side in [BadgeSide.left, .right] {
            let item = MenuAction.item(side.menuTitle) { BadgeOffsets.apply(.automatic(side), for: id) }
            item.state = placement == .automatic(side) ? .on : .off
            menu.addItem(item)
        }
        if placement == .custom {
            // Shown so the menu says where the button is: a position is set by
            // dragging the button, so this is not a choice.
            let item = NSMenuItem(title: "Custom Position", action: nil, keyEquivalent: "")
            item.state = .on
            item.isEnabled = false
            menu.addItem(item)
        }
        // Not for a perched window: an ignored app's windows show no button,
        // so its unperch button would vanish too.
        if !perched {
            menu.addItem(.separator())
            menu.addItem(MenuAction.item("Ignore \(appName)") { BadgeOffsets.setIgnored(true, for: id) })
        }
        return menu
    }

    /// Where a badge on a window may be dragged, and what dropping it there
    /// keeps: the position for the window's app, which every window of the
    /// app then uses, and which Settings lists.
    private func dragTarget(pid: pid_t, windowID: UInt32, frame: NSRect) -> BadgePanel.DragTarget? {
        let id = slots.bundleID(of: pid)
        guard !id.isEmpty else { return nil }
        let guides = slots.dragGuides(pid: pid, windowID: windowID)
        return BadgePanel.DragTarget(frame: frame, leftClear: guides.leftClear, lines: guides.lines) { origin in
            let position = BadgePosition.dropped(at: origin, on: frame, side: BadgePanel.side,
                                                 automaticTop: guides.buttonsLine)
            wplog("badge: dragged in \(id) to \(position.anchor.rawValue) \(position.distance) top \(position.top.map { "\(Int($0))" } ?? "window buttons")")
            // Settings and every badge pick it up from the defaults change.
            BadgeOffsets.set(position, for: id)
        }
    }

    /// The floating pin shows the window scaled to its own size, so a spot
    /// found on the window scales with it. A cropped pin shows only part of the
    /// window and its corner is somewhere else entirely, so it keeps the corner.
    private func overlaySpot(_ windowID: UInt32, _ overlay: WindowOverlay) -> BadgeSpot? {
        guard overlay.crop == nil else { return .corner }
        if let known = slots.knownSpot(pid: overlay.targetPID, windowID: windowID, side: BadgePanel.side) {
            guard known.size.width > 0, let spot = known.spot else { return nil }
            return BadgePlacement.scaledSpot(spot, windowWidth: known.size.width,
                                             overlayWidth: overlay.frame.width, side: BadgePanel.side)
        }
        // A placement may still be pending. Ask the same finder used by the
        // real window and scale its answer to the floating copy.
        guard let (frame, title) = Self.onScreen(windowID), frame.width > 0,
              let spot = slots.spot(pid: overlay.targetPID, windowID: windowID,
                                    frame: frame, title: title, side: BadgePanel.side) else { return nil }
        return BadgePlacement.scaledSpot(spot, windowWidth: frame.width,
                                         overlayWidth: overlay.frame.width, side: BadgePanel.side)
    }

    // MARK: - Windows

    /// The focused window of the frontmost app, if it is an ordinary window of
    /// another app.
    private enum FocusedLookup {
        case window(ForeignWindow, AXUIElement?)
        /// No ordinary window of another app has focus.
        case noWindow
        /// The app did not answer: it was busy, or failed the question.
        case noAnswer(pid_t, Int32)
    }

    private static func focusedForeignWindow() -> FocusedLookup {
        guard let app = NSWorkspace.shared.frontmostApplication,
              app.processIdentifier != ProcessInfo.processInfo.processIdentifier else { return .noWindow }
        guard Edition.current.usesAccessibility else {
            return WindowDetector.focusedWindow(of: app).map { .window($0, nil) } ?? .noWindow
        }
        let axApp = AXUIElementCreateApplication(app.processIdentifier)
        // Several times a second, on the main thread: never wait long on a slow app.
        AXUIElementSetMessagingTimeout(axApp, 0.1)
        var ref: AnyObject?
        let err = AXUIElementCopyAttributeValue(axApp, kAXFocusedWindowAttribute as CFString, &ref)
        // Any failure counts as no answer, not as no window. An app handling
        // a click, above all one with web views inside its window, can fail
        // the question for a moment, and treating that as "no window" hid the
        // button until the button came up again: it blinked on every click.
        // A window that really has gone drops out when its frame is looked up.
        guard err == .success else { return .noAnswer(app.processIdentifier, err.rawValue) }
        guard let window = WindowLevelManager.element(from: ref) else { return .noWindow }
        let wid = WindowLevelManager.windowID(of: window)
        WindowSurvey.record(window, windowID: wid, app: app)
        guard let wid else { return .noWindow }
        return .window(ForeignWindow(windowID: wid, ownerPID: app.processIdentifier,
                                     ownerName: app.localizedName ?? "", windowTitle: ""), window)
    }

    /// A window's frame in AppKit coordinates, if it is an ordinary on-screen window.
    /// A window's frame in AppKit's coordinates, and its title if Screen
    /// Recording lets Perch see it, or nil when it is not on screen.
    private static func onScreen(_ windowID: UInt32) -> (frame: NSRect, title: String?)? {
        guard let info = (CGWindowListCopyWindowInfo([.optionIncludingWindow], CGWindowID(windowID))
                          as? [[String: Any]])?.first,
              info[kCGWindowIsOnscreen as String] as? Bool == true,
              info[kCGWindowLayer as String] as? Int == 0,
              let b = info[kCGWindowBounds as String] as? [String: CGFloat],
              let primary = NSScreen.screens.first else { return nil }
        let h = b["Height"] ?? 0
        // Window-list bounds are top-left based; AppKit's are bottom-left from the primary screen.
        return (NSRect(x: b["X"] ?? 0, y: primary.frame.height - (b["Y"] ?? 0) - h, width: b["Width"] ?? 0, height: h),
                info[kCGWindowName as String] as? String)
    }
}

/// Accessibility notifications arrive at a C function, on the main run loop
/// (its source is added to the main run loop where the observer is made).
nonisolated private func badgeAXCallback(_ observer: AXObserver, _ element: AXUIElement,
                                         _ notification: CFString, _ context: UnsafeMutableRawPointer?) {
    guard let context else { return }
    let controller = Unmanaged<PinBadgeController>.fromOpaque(context)
    let titled = CFEqual(notification, kAXTitleChangedNotification as CFString)
    MainActor.assumeIsolated {
        if titled {
            controller.takeUnretainedValue().titleChanged()
        } else {
            controller.takeUnretainedValue().refresh()
        }
    }
}

// MARK: - Badge window

private final class BadgePanel: NSPanel {

    static let side: CGFloat = 22
    var onClick: (() -> Void)?
    var onTracking: ((Bool) -> Void)?
    /// The menu a right-click shows, made when it is asked for, so it says
    /// how things stand then.
    var contextMenu: (() -> NSMenu?)?

    /// A window a badge can be dragged along the title bar of.
    struct DragTarget {
        /// The window's frame when the badge was last placed on it.
        let frame: NSRect
        /// Where its traffic lights end, from its left edge.
        let leftClear: CGFloat
        /// Heights the badge snaps to, below the window's top edge.
        let lines: [CGFloat]
        /// Keep the spot the badge was dropped at, its bottom-left corner.
        let drop: (NSPoint) -> Void
    }
    /// Nil where the badge cannot be dragged: on a floating copy.
    var drag: DragTarget?
    /// The badge is following the pointer: placing it is left until it is dropped.
    private(set) var isDragging = false

    init(pinned: Bool) {
        super.init(contentRect: NSRect(x: 0, y: 0, width: Self.side, height: Self.side),
                   styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = pinned
        hidesOnDeactivate = false
        becomesKeyOnlyIfNeeded = true
        isReleasedWhenClosed = false
        collectionBehavior = [.fullScreenAuxiliary, .transient, .ignoresCycle]
        contentView = BadgeView(pinned: pinned, panel: self)
        // Only the button inside is announced, not the panel as a window.
        setAccessibilityElement(false)
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    /// A button taken away while hovered takes its label with it.
    override func orderOut(_ sender: Any?) {
        (contentView as? BadgeView)?.hideLabel()
        super.orderOut(sender)
    }

    /// The window this badge was last put above.
    private var orderedAbove = 0

    /// Put the badge at `spot` on `frame`, just above window `above`.
    ///
    /// - Parameter restack: order it above the window even if it already was.
    func show(on frame: NSRect, at spot: BadgeSpot, level: NSWindow.Level, above windowNumber: Int,
              restack: Bool = true) {
        guard !isDragging else { return }
        let origin = NSPoint(x: frame.maxX - Self.side - spot.right,
                             y: frame.maxY - Self.side - spot.top)
        let moved = self.frame.origin != origin || self.level != level
        if self.frame.origin != origin { setFrameOrigin(origin) }
        if self.level != level { self.level = level }
        guard restack || moved || !isVisible || orderedAbove != windowNumber else { return }
        orderedAbove = windowNumber
        order(.above, relativeTo: windowNumber)
    }

    func configure(appearance: BadgeAppearance, active: Bool) {
        (contentView as? BadgeView)?.configure(appearance: appearance, active: active)
    }

    /// Follow a press on the badge until the button is released: a click if
    /// it stayed put, otherwise a drag along the window's title bar, kept for
    /// the window's app when dropped.
    func track(from down: NSEvent) {
        let tracking = onTracking
        tracking?(true)
        defer { tracking?(false) }
        // The window and the click as they were when pressed: the badge can be
        // handed to another window while the button is down.
        let click = onClick
        let target = drag
        let start = Self.screenLocation(of: down)
        let startOrigin = frame.origin
        var moved = false
        var snapped: CGFloat?
        var released = start
        // A loop of its own, so the drag needs no permission to watch the
        // mouse outside the badge, and ends however the button is released.
        trackEvents(matching: [.leftMouseDragged, .leftMouseUp], timeout: NSEvent.foreverDuration,
                    mode: .eventTracking) { event, stop in
            guard let event else { stop.pointee = true; return }
            let now = Self.screenLocation(of: event)
            released = now
            if event.type == .leftMouseUp { stop.pointee = true }
            guard let target else { return }
            if !moved, hypot(now.x - start.x, now.y - start.y) < BadgePanel.dragThreshold { return }
            guard let step = BadgePosition.dragOrigin(
                NSPoint(x: startOrigin.x + now.x - start.x, y: startOrigin.y + now.y - start.y),
                on: target.frame, side: Self.side, leftClear: target.leftClear, lines: target.lines) else { return }
            moved = true
            isDragging = true
            setFrameOrigin(step.origin)
            if let line = step.line, line != snapped {
                // Snapped into line: the tap a trackpad gives, and the guide.
                NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                SnapGuide.snapped(around: frame, level: level, below: windowNumber)
            } else if step.line != nil {
                SnapGuide.follow(frame)
            }
            snapped = step.line
        }
        isDragging = false
        if moved {
            // Taken away mid-drag, with its window closed or hidden: nothing to keep.
            if isVisible { target?.drop(frame.origin) }
        } else if frame.contains(released) {
            click?()
        }
    }

    /// Where an event happened on screen, in AppKit's coordinates. The
    /// event's own place rather than the pointer's now, which may have moved
    /// on, and not relative to the badge, which moves during the drag.
    private static func screenLocation(of event: NSEvent) -> NSPoint {
        guard let location = event.cgEvent?.location, let primary = NSScreen.screens.first else {
            return NSEvent.mouseLocation
        }
        return NSPoint(x: location.x, y: primary.frame.height - location.y)
    }

    /// How far the pointer moves before a press is a drag, not a click: a
    /// hand on a trackpad wobbles a point or two.
    static let dragThreshold: CGFloat = 4
}

private final class BadgeView: NSView {

    private let pinned: Bool
    private unowned let panel: BadgePanel
    private var hovering = false { didSet { needsDisplay = true } }
    private var usesColor = true

    init(pinned: Bool, panel: BadgePanel) {
        self.pinned = pinned
        self.panel = panel
        super.init(frame: NSRect(x: 0, y: 0, width: BadgePanel.side, height: BadgePanel.side))
        addTrackingArea(NSTrackingArea(rect: .zero,
                                       options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
                                       owner: self))
    }

    /// What the button does, shown beside it after a short hover. Not the
    /// view's `toolTip`: macOS shows those only for the active app, and
    /// Perch never is.
    private var label: String { pinned ? "Unperch this window" : "Perch this window on top" }
    private var pendingLabel: DispatchWorkItem?

    required init?(coder: NSCoder) { fatalError("not used") }

    // A drawn view, so it says what it is: a button VoiceOver can name and
    // press, rather than an unnamed shape in an untitled window.
    override func isAccessibilityElement() -> Bool { true }
    override func accessibilityRole() -> NSAccessibility.Role? { .button }
    override func accessibilityLabel() -> String? { label }
    override func accessibilityPerformPress() -> Bool {
        panel.onClick?()
        return true
    }

    // The click must work while another app is active, without activating Perch.
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) {
        hideLabel()
        if event.modifierFlags.contains(.control) { showMenu(for: event); return }
        panel.track(from: event)
    }
    override func rightMouseDown(with event: NSEvent) { showMenu(for: event) }
    override func accessibilityPerformShowMenu() -> Bool { showMenu(for: nil) }
    /// Show the button's menu at a click, or for VoiceOver, below the button.
    @discardableResult private func showMenu(for event: NSEvent?) -> Bool {
        hideLabel()
        guard let menu = panel.contextMenu?() else { return false }
        if let event {
            NSMenu.popUpContextMenu(menu, with: event, for: self)
        } else {
            menu.popUp(positioning: nil, at: NSPoint(x: 0, y: bounds.minY), in: self)
        }
        return true
    }
    override func mouseEntered(with event: NSEvent) {
        // Already hovering: a spurious leave was ignored, so the label is up
        // or on its way.
        guard !hovering else { return }
        hovering = true
        let show = DispatchWorkItem { [weak self] in
            guard let self, self.hovering, !self.panel.isDragging, let window = self.window, window.isVisible
            else { return }
            HoverLabel.shared.show(self.label, below: window.frame, for: self)
        }
        pendingLabel = show
        DispatchQueue.main.asyncAfter(deadline: .now() + HoverLabel.delay, execute: show)
    }
    override func mouseExited(with event: NSEvent) {
        // A perched window's button is moved and restacked with its window
        // every half second, and macOS reports each as the pointer leaving:
        // the label vanished after a moment. Leave only if it really has.
        if let frame = window?.frame, frame.contains(NSEvent.mouseLocation) { return }
        hovering = false
        hideLabel()
    }
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window == nil { hideLabel() }
    }
    func hideLabel() {
        pendingLabel?.cancel()
        pendingLabel = nil
        HoverLabel.shared.hide(for: self)
    }

    func configure(appearance: BadgeAppearance, active: Bool) {
        let color = appearance.usesColor(perched: pinned, active: active)
        guard usesColor != color else { return }
        usesColor = color
        needsDisplay = true
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        // Hovering only changes how solid the button is; showing the other
        // bird read as the state having changed.
        let opacity = pinned ? (hovering ? 0.85 : 1) : (hovering ? 1 : 0.85)
        let dark = effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        BadgeArtwork.image(perched: pinned, dark: dark, color: usesColor)?
            .draw(in: bounds, from: .zero, operation: .sourceOver, fraction: opacity)
    }
}

// MARK: - Hover label

/// A small label under a button, saying what it does: the tooltip macOS will
/// not show for an app that is not active. One is shared by every button, as
/// only one can be hovered at a time.
private final class HoverLabel {
    static let shared = HoverLabel()
    /// About as long as macOS waits before a tooltip.
    static let delay: TimeInterval = 0.6

    private let panel: NSPanel
    private let text = NSTextField(labelWithString: "")
    /// The button the label is showing for. Only that button may take it
    /// down: the hidden buttons are told to hide again on every refresh,
    /// and when they took the shared label with them, a perched window's
    /// label vanished half a second after it appeared.
    private weak var owner: AnyObject?

    private init() {
        panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                        backing: .buffered, defer: true)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.level = .popUpMenu
        panel.ignoresMouseEvents = true
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.collectionBehavior = [.fullScreenAuxiliary, .transient, .ignoresCycle]
        let box = NSVisualEffectView()
        box.material = .toolTip
        box.state = .active
        box.wantsLayer = true
        box.layer?.cornerRadius = 5
        text.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
        text.textColor = .labelColor
        text.translatesAutoresizingMaskIntoConstraints = false
        box.addSubview(text)
        NSLayoutConstraint.activate([
            text.leadingAnchor.constraint(equalTo: box.leadingAnchor, constant: 7),
            text.trailingAnchor.constraint(equalTo: box.trailingAnchor, constant: -7),
            text.topAnchor.constraint(equalTo: box.topAnchor, constant: 3),
            text.bottomAnchor.constraint(equalTo: box.bottomAnchor, constant: -3),
        ])
        panel.contentView = box
    }

    /// Under the button, right edges aligned, so it stays over the window
    /// the button belongs to rather than running off its right edge.
    func show(_ string: String, below button: NSRect, for owner: AnyObject) {
        self.owner = owner
        text.stringValue = string
        let size = panel.contentView!.fittingSize
        var origin = NSPoint(x: button.maxX - size.width, y: button.minY - 6 - size.height)
        if let screen = NSScreen.screens.first(where: { $0.frame.intersects(button) }) {
            origin.x = max(origin.x, screen.visibleFrame.minX + 4)
        }
        panel.setFrame(NSRect(origin: origin, size: size), display: true)
        panel.orderFrontRegardless()
    }

    func hide(for owner: AnyObject) {
        guard self.owner === owner else { return }
        self.owner = nil
        panel.orderOut(nil)
    }
}

/// What a menu item made on the spot runs: its target, kept alive by the item.
private final class MenuAction: NSObject {
    private let run: () -> Void

    init(_ run: @escaping () -> Void) { self.run = run }

    @objc func invoke(_ sender: Any?) { run() }

    static func item(_ title: String, _ run: @escaping () -> Void) -> NSMenuItem {
        let action = MenuAction(run)
        let item = NSMenuItem(title: title, action: #selector(invoke(_:)), keyEquivalent: "")
        item.target = action
        item.representedObject = action
        return item
    }
}
