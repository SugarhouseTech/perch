import AppKit

/// Keep both appearances ready so AppKit can draw the title bar artwork
/// against the menu bar's current background without touching the cache.
nonisolated struct MenuBarGlyph: Sendable {
    // The 22-point artwork already has a clear edge. The optional oval
    // reserves two more points of the standard menu bar's height.
    static func size(inPill: Bool) -> NSSize {
        let side: CGFloat = inPill ? 20 : 22
        return NSSize(width: side, height: side)
    }

    let light: NSImage
    let dark: NSImage

    @MainActor static func statusIcon(perched: Bool, reduceTransparency: Bool) -> Self {
        robin(perched: perched, translucentDisc: !perched && !reduceTransparency)
    }

    @MainActor static func robin(perched: Bool, translucentDisc: Bool = false) -> Self {
        // Keep the menu accessible even in a bare build without resources.
        let light = BadgeArtwork.image(perched: perched, dark: false, color: true, translucentDisc: translucentDisc)
            ?? NSApplication.shared.applicationIconImage ?? NSImage(size: size(inPill: false))
        let dark = BadgeArtwork.image(perched: perched, dark: true, color: true, translucentDisc: translucentDisc) ?? light
        return Self(light: light, dark: dark)
    }

    func draw(in rect: NSRect, warning: Bool) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        let isDark = NSAppearance.currentDrawing().bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        // The cut around the dot should clear only the disc, leaving the
        // optional gray oval and the menu bar beneath it intact.
        if warning { ctx.beginTransparencyLayer(auxiliaryInfo: nil) }
        (isDark ? dark : light).draw(in: rect, from: .zero, operation: .sourceOver, fraction: 1,
                                      respectFlipped: true, hints: [.interpolation: NSImageInterpolation.high.rawValue])
        if warning {
            Self.drawWarningDot(in: ctx, rect: rect)
            ctx.endTransparencyLayer()
        }
    }

    /// Both robins face right. Keep the permission dot clear of their faces.
    private static func drawWarningDot(in ctx: CGContext, rect: NSRect) {
        let radius = rect.width * 0.16
        let gap = rect.width * 0.07   // the cut-out ring that sets it apart
        let center = CGPoint(x: rect.minX + radius, y: rect.maxY - radius)
        ctx.saveGState()
        ctx.setBlendMode(.clear)
        ctx.fillEllipse(in: CGRect(x: center.x - radius - gap, y: center.y - radius - gap,
                                   width: (radius + gap) * 2, height: (radius + gap) * 2))
        ctx.setBlendMode(.normal)
        ctx.setFillColor(NSColor.systemRed.cgColor)
        ctx.fillEllipse(in: CGRect(x: center.x - radius, y: center.y - radius,
                                   width: radius * 2, height: radius * 2))
        ctx.restoreGState()
    }
}
