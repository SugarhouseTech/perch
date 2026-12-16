import AppKit
import ApplicationServices

nonisolated struct ForeignWindow: Hashable {
    let windowID: UInt32
    let ownerPID: pid_t
    let ownerName: String
    let windowTitle: String

    func hash(into hasher: inout Hasher) {
        hasher.combine(windowID)
    }

    static func == (lhs: ForeignWindow, rhs: ForeignWindow) -> Bool {
        lhs.windowID == rhs.windowID
    }
}

/// A missed reply is worth trying again when the user reopens the menu.
/// All callers still need a positive match before acting on a window.
nonisolated enum FocusedWindowLookup {
    case found(ForeignWindow)
    case noTarget
    case noReply

    init(missingFocus error: AXError) {
        self = error == .cannotComplete ? .noReply : .noTarget
    }

    var window: ForeignWindow? {
        guard case .found(let window) = self else { return nil }
        return window
    }

    func menuHint(appName: String) -> String? {
        guard case .noReply = self else { return nil }
        return "\(appName) didn’t respond. Reopen this menu to retry."
    }
}

enum WindowDetector {

    /// Returns the frontmost window that does NOT belong to this process.
    static func getFrontmostForeignWindow() -> ForeignWindow? {
        guard let frontApp = NSWorkspace.shared.frontmostApplication else { return nil }
        return focusedWindow(of: frontApp)
    }

    /// The focused window of `frontApp`, if it is another app's.
    static func focusedWindow(of frontApp: NSRunningApplication) -> ForeignWindow? {
        lookupFocusedWindow(of: frontApp).window
    }

    static func lookupFocusedWindow(of frontApp: NSRunningApplication) -> FocusedWindowLookup {
        let myPID = ProcessInfo.processInfo.processIdentifier
        guard frontApp.processIdentifier != myPID else { return .noTarget }

        let ownerName = frontApp.localizedName ?? "Unknown"
        guard Edition.current.usesAccessibility else {
            guard let list = onScreenWindows(),
                  let window = frontmostWindow(ownerPID: frontApp.processIdentifier, ownerName: ownerName,
                                               in: list) else { return .noTarget }
            return .found(window)
        }

        // AX calls run on the main thread. Keep the timeout short for hung apps.
        let axApp = AXUIElementCreateApplication(frontApp.processIdentifier)
        AXUIElementSetMessagingTimeout(axApp, 0.25)
        var axWindowRef: AnyObject?
        let result = AXUIElementCopyAttributeValue(axApp, kAXFocusedWindowAttribute as CFString, &axWindowRef)
        guard result == .success, let axWindow = WindowLevelManager.element(from: axWindowRef) else {
            return FocusedWindowLookup(missingFocus: result)
        }

        AXUIElementSetMessagingTimeout(axWindow, 0.25)
        let axWindowID = WindowLevelManager.windowID(of: axWindow)
        var axTitle: String?
        var axBounds: CGRect?
        // If AX named an exact window, a different window is never a substitute.
        if axWindowID == nil {
            var titleRef: AnyObject?
            if AXUIElementCopyAttributeValue(axWindow, kAXTitleAttribute as CFString, &titleRef) == .success {
                axTitle = titleRef as? String
            }
            var posRef: AnyObject?
            var sizeRef: AnyObject?
            if AXUIElementCopyAttributeValue(axWindow, kAXPositionAttribute as CFString, &posRef) == .success,
               AXUIElementCopyAttributeValue(axWindow, kAXSizeAttribute as CFString, &sizeRef) == .success,
               let pos = WindowLevelManager.point(from: posRef),
               let size = WindowLevelManager.size(from: sizeRef) {
                axBounds = CGRect(origin: pos, size: size)
            }
        }

        guard let list = onScreenWindows(),
              let window = matchFocusedWindow(id: axWindowID, title: axTitle, bounds: axBounds,
                                              ownerPID: frontApp.processIdentifier, ownerName: ownerName,
                                              in: list) else { return .noTarget }
        return .found(window)
    }

    private static func onScreenWindows() -> [[String: Any]]? {
        CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]]
    }

    /// The app's ordinary (layer 0) windows in the list, front to back, with
    /// their bounds and opacity.
    nonisolated private static func ordinaryWindows(ownerPID: pid_t, ownerName: String, in list: [[String: Any]])
        -> [(window: ForeignWindow, bounds: CGRect?, alpha: Double)] {
        list.compactMap { entry in
            guard entry[kCGWindowOwnerPID as String] as? pid_t == ownerPID,
                  entry[kCGWindowLayer as String] as? Int == 0,
                  let windowID = entry[kCGWindowNumber as String] as? CGWindowID else { return nil }
            let name = entry[kCGWindowName as String] as? String ?? ""
            let rect = (entry[kCGWindowBounds as String] as? NSDictionary)
                .flatMap { CGRect(dictionaryRepresentation: $0 as CFDictionary) }
            return (ForeignWindow(windowID: windowID, ownerPID: ownerPID, ownerName: ownerName, windowTitle: name),
                    rect, entry[kCGWindowAlpha as String] as? Double ?? 1)
        }
    }

    nonisolated static func matchFocusedWindow(id: CGWindowID?, title: String?, bounds: CGRect?,
                                               ownerPID: pid_t, ownerName: String,
                                               in list: [[String: Any]]) -> ForeignWindow? {
        let candidates = ordinaryWindows(ownerPID: ownerPID, ownerName: ownerName, in: list)
            .filter { id == nil || $0.window.windowID == id }
        if id != nil { return candidates.first?.window }

        let titleMatches = candidates.filter { !$0.window.windowTitle.isEmpty && $0.window.windowTitle == title }
        guard let bounds else { return titleMatches.count == 1 ? titleMatches.first?.window : nil }

        // Geometry can distinguish duplicate titles. When it disagrees with
        // a title match, wait for the next request instead of picking a side.
        let matches = (titleMatches.isEmpty ? candidates : titleMatches).filter {
            guard let rect = $0.bounds else { return false }
            return abs(rect.minX - bounds.minX) < 2 && abs(rect.minY - bounds.minY) < 2
                && abs(rect.width - bounds.width) < 2 && abs(rect.height - bounds.height) < 2
        }
        return matches.count == 1 ? matches.first?.window : nil
    }

    /// The app's front ordinary window, for when its focused window cannot be
    /// asked for. The on-screen list runs front to back, and the window an
    /// app has focused is its front one, with two kinds of exception skipped:
    /// a window drawn fully transparent, which some apps keep on screen to
    /// catch events, and one too small to be a document, such as a toolbar
    /// palette or a drag image.
    nonisolated static func frontmostWindow(ownerPID: pid_t, ownerName: String,
                                            in list: [[String: Any]]) -> ForeignWindow? {
        ordinaryWindows(ownerPID: ownerPID, ownerName: ownerName, in: list).first {
            guard $0.alpha > 0, let rect = $0.bounds else { return false }
            return rect.width >= minimumWindowSide && rect.height >= minimumWindowSide
        }?.window
    }

    /// Smaller than this on either side is not a window anyone means to perch.
    nonisolated static let minimumWindowSide: CGFloat = 50

    /// Minimized windows can still be in the all-windows inventory when an
    /// individual lookup returns nothing. Use the same inventory for every pin
    /// in a pruning pass so absence means the same thing for all of them.
    static func windowInventory() -> [[String: Any]]? {
        CGWindowListCopyWindowInfo([.optionAll, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]]
    }

    static func windowExists(_ windowID: UInt32, ownerPID: pid_t) -> Bool? {
        windowInventory().map { containsWindow(windowID, ownerPID: ownerPID, in: $0) }
    }

    nonisolated static func containsWindow(_ windowID: UInt32, ownerPID: pid_t, in list: [[String: Any]]) -> Bool {
        list.contains {
            ($0[kCGWindowNumber as String] as? UInt32) == windowID
                && ($0[kCGWindowOwnerPID as String] as? pid_t) == ownerPID
        }
    }

}
