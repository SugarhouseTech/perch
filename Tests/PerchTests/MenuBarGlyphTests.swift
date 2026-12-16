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

    private func render(scale: Int, draw: (NSRect) -> Void) throws -> NSBitmapImageRep {
        // Offset the icon as it is inside the optional menu bar oval.
        let rep = try #require(NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 30 * scale,
            pixelsHigh: 22 * scale, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
            isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
        rep.size = NSSize(width: 30, height: 22)
        let previous = NSGraphicsContext.current
        defer { NSGraphicsContext.current = previous }
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        draw(NSRect(origin: NSPoint(x: 6, y: 2), size: MenuBarGlyph.size))
        return rep
    }

    @Test(arguments: ["BadgeFlying", "BadgePerched"], [1, 2])
    func statusIconUsesTheTitleBarArtwork(name: String, scale: Int) throws {
        let bird = try artwork(name, scale: scale)
        let glyph = MenuBarGlyph(light: bird, dark: bird)
        let plain = try render(scale: scale) { glyph.draw(in: $0, warning: false) }
        let expected = try render(scale: scale) { rect in
            bird.draw(in: rect, from: .zero, operation: .sourceOver, fraction: 1,
                      respectFlipped: true, hints: [.interpolation: NSImageInterpolation.high.rawValue])
        }
        #expect(plain.colorAt(x: 15 * scale, y: 11 * scale)?.alphaComponent == 1)
        #expect(plain.colorAt(x: 2 * scale, y: 11 * scale)?.alphaComponent == 0)
        let pixels = try #require(expected.tiffRepresentation)
        #expect(plain.tiffRepresentation == pixels)

        let warning = try render(scale: scale) { glyph.draw(in: $0, warning: true) }
        let dot = try #require(warning.colorAt(x: 9 * scale, y: 5 * scale)?.usingColorSpace(.sRGB))
        #expect(dot.redComponent > 0.8 && dot.greenComponent < 0.5)
        #expect(warning.colorAt(x: 19 * scale, y: 10 * scale) == plain.colorAt(x: 19 * scale, y: 10 * scale))
    }
}
