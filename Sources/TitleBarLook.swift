import CoreGraphics
import ScreenCaptureKit

/// Captures the top strip of a window for the store build to read
/// (`TitleBarPixels`), with the Screen Recording permission it already has
/// for perched windows.
///
/// The capture is of that one window, so nothing overlapping it, Perch's own
/// buttons included, gets in the way. It is read once and dropped: never
/// kept, written anywhere or sent, and only the spot found is logged.
enum TitleBarLook {

    /// The window's top strip at one pixel to a point, or nil if
    /// ScreenCaptureKit cannot find or capture it.
    static func capture(windowID: CGWindowID, pid: pid_t, size: CGSize) async -> TitleBarPixels? {
        // A refusal can arrive even when preflight still reports access.
        guard SetupWindow.isScreenRecordingGranted else { return nil }
        do {
            return try await read(windowID: windowID, pid: pid, size: size)
        } catch {
            if isScreenCaptureUserDeclined(error) { PerchPermissionActions.captureDenied() }
            return nil
        }
    }

    private static func read(windowID: CGWindowID, pid: pid_t, size: CGSize) async throws -> TitleBarPixels? {
        let width = Int(size.width.rounded(.down))
        let height = Int(min(TitleBarPixels.height, size.height).rounded(.down))
        guard width > 0, height > 0 else { return nil }
        // A badge is only placed on a window on screen, so the shorter list does.
        let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
        guard let window = content.windows.first(where: {
            $0.windowID == windowID && $0.owningApplication?.processID == pid
        }) else { return nil }
        let config = SCStreamConfiguration()
        // For a single window, in points from its top-left corner. Without its
        // shadow, the capture lines up with the window's frame.
        config.sourceRect = CGRect(x: 0, y: 0, width: CGFloat(width), height: CGFloat(height))
        config.ignoreShadowsSingleWindow = true
        config.width = width
        config.height = height
        config.showsCursor = false
        let image = try await SCScreenshotManager.captureImage(
            contentFilter: SCContentFilter(desktopIndependentWindow: window), configuration: config)
        return TitleBarPixels(image, width: width, height: height)
    }
}
