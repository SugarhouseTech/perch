import AppKit
import Testing
@testable import Perch

@Suite @MainActor struct MenuBarGlyphTests {
    private func artwork(_ name: String, scale: Int) throws -> NSImage {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
        let suffix = scale == 2 ? "@2x" : ""
        let data = try Data(contentsOf: root.appendingPathComponent("Resources/\(name)\(suffix).png"))
        let rep = try #require(NSBitmapImageRep(data: data))
        let image = NSImage(size: NSSize(width: 22, height: 22))
        rep.size = image.size
        image.addRepresentation(rep)
        return image
    }

    private func render(scale: Int, inPill: Bool, draw: (NSRect) -> Void) throws -> NSBitmapImageRep {
        // The oval is capped at 20 points high on a standard menu bar.
        let canvas = inPill ? NSSize(width: 32, height: 20) : NSSize(width: 22, height: 22)
        let rep = try #require(NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(canvas.width) * scale,
            pixelsHigh: Int(canvas.height) * scale, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
            isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
        rep.size = canvas
        let previous = NSGraphicsContext.current
        defer { NSGraphicsContext.current = previous }
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        draw(NSRect(origin: NSPoint(x: inPill ? 6 : 0, y: 0), size: MenuBarGlyph.size(inPill: inPill)))
        return rep
    }

    @Test(arguments: ["BadgeFlying", "BadgePerched"], [1, 2])
    func statusIconUsesTheTitleBarArtwork(name: String, scale: Int) throws {
        let bird = try artwork(name, scale: scale)
        #expect(MenuBarGlyph.size(inPill: false) == bird.size)
        #expect(MenuBarGlyph.size(inPill: true) == NSSize(width: 20, height: 20))
        for inPill in [false, true] {
            try checkArtwork(bird, scale: scale, inPill: inPill)
        }
    }

    private func checkArtwork(_ bird: NSImage, scale: Int, inPill: Bool) throws {
        let glyph = MenuBarGlyph(light: bird, dark: bird)
        let inset = inPill ? 6 : 0
        let plain = try render(scale: scale, inPill: inPill) { glyph.draw(in: $0, warning: false) }
        let expected = try render(scale: scale, inPill: inPill) { rect in
            bird.draw(in: rect, from: .zero, operation: .sourceOver, fraction: 1,
                      respectFlipped: true, hints: [.interpolation: NSImageInterpolation.high.rawValue])
        }
        #expect(plain.colorAt(x: (inset + 10) * scale, y: 10 * scale)?.alphaComponent == 1)
        #expect(plain.colorAt(x: 0, y: 0)?.alphaComponent == 0)
        let pixels = try #require(expected.tiffRepresentation)
        #expect(plain.tiffRepresentation == pixels)

        let warning = try render(scale: scale, inPill: inPill) { glyph.draw(in: $0, warning: true) }
        let dot = try #require(warning.colorAt(x: (inset + 3) * scale, y: 3 * scale)?.usingColorSpace(.sRGB))
        #expect(dot.redComponent > 0.8 && dot.greenComponent < 0.5)
        let face = (inset + 14) * scale
        #expect(warning.colorAt(x: face, y: 10 * scale) == plain.colorAt(x: face, y: 10 * scale))
    }
}
