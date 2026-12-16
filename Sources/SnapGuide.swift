import AppKit

/// A faint line out from both sides of a dragged perch button as it snaps
/// to a height, so the snap reads as meant rather than as the button
/// sticking. It fades a moment later, whatever it was drawn over.
enum SnapGuide {

    /// Clear space between the button and each line.
    nonisolated static let gap: CGFloat = 4
    /// Each line's length, as a multiple of the button's size.
    nonisolated static let reach: CGFloat = 6
    /// How long the guide stays after a snap before fading.
    static let holds: TimeInterval = 0.75
    static let fades: TimeInterval = 0.25

    /// Where the guide goes around a button with this frame: a strip one
    /// point tall through its middle, `reach` button-widths out on each side.
    nonisolated static func frame(around button: CGRect) -> CGRect {
        let arm = gap + button.width * reach
        return CGRect(x: button.minX - arm, y: button.midY.rounded(.down), width: button.width + arm * 2, height: 1)
    }

    private static var panel: NSPanel?
    private static var pendingFade: DispatchWorkItem?

    /// Show the guide around a button that has just snapped to a line, just
    /// below the button's own window.
    static func snapped(around button: NSRect, level: NSWindow.Level, below windowNumber: Int) {
        let p = panel ?? makePanel()
        panel = p
        (p.contentView as? GuideView)?.buttonWidth = button.width
        p.setFrame(frame(around: button), display: true)
        p.level = level
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0
            p.animator().alphaValue = 1
        }
        p.order(.below, relativeTo: windowNumber)
        pendingFade?.cancel()
        let fade = DispatchWorkItem {
            NSAnimationContext.runAnimationGroup({ ctx in
                ctx.duration = fades
                p.animator().alphaValue = 0
            }, completionHandler: {
                // A snap since then has brought it back: leave it showing.
                MainActor.assumeIsolated { if p.alphaValue == 0 { p.orderOut(nil) } }
            })
        }
        pendingFade = fade
        DispatchQueue.main.asyncAfter(deadline: .now() + holds, execute: fade)
    }

    /// Keep a showing guide with a button sliding along the line it snapped to.
    static func follow(_ button: NSRect) {
        guard let panel, panel.isVisible else { return }
        panel.setFrame(frame(around: button), display: false)
    }

    private static func makePanel() -> NSPanel {
        let p = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                        backing: .buffered, defer: true)
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = false
        p.ignoresMouseEvents = true
        p.hidesOnDeactivate = false
        p.isReleasedWhenClosed = false
        p.collectionBehavior = [.fullScreenAuxiliary, .transient, .ignoresCycle]
        p.setAccessibilityElement(false)
        p.contentView = GuideView()
        return p
    }
}

/// Two lines, the robin's orange, strongest beside the button and fading to
/// nothing at their outer ends.
private final class GuideView: NSView {
    var buttonWidth: CGFloat = 0 { didSet { needsDisplay = true } }

    override func draw(_ dirtyRect: NSRect) {
        let length = buttonWidth * SnapGuide.reach
        let colour = NSColor(srgbRed: 0.949, green: 0.420, blue: 0.122, alpha: 1)
        guard length > 0, let gradient = NSGradient(starting: colour.withAlphaComponent(0.8),
                                                    ending: colour.withAlphaComponent(0)) else { return }
        // Each strongest at its end beside the button.
        gradient.draw(in: NSRect(x: 0, y: 0, width: length, height: bounds.height), angle: 180)
        gradient.draw(in: NSRect(x: bounds.width - length, y: 0, width: length, height: bounds.height), angle: 0)
    }
}
