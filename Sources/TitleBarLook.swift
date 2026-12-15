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
        let width = Int(size.width.rounded(.down))
        let height = Int(min(TitleBarPixels.height, size.height).rounded(.down))
        // Listing windows can prompt on every focus change before consent.
        guard width > 0, height > 0, CGPreflightScreenCaptureAccess(),
              // A badge is only placed on a window on screen, so the shorter list does.
              let content = try? await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true),
              let window = content.windows.first(where: {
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
        guard let image = try? await SCScreenshotManager.captureImage(
            contentFilter: SCContentFilter(desktopIndependentWindow: window), configuration: config) else { return nil }
        return TitleBarPixels(image, width: width, height: height)
    }
}
