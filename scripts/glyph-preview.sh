#!/bin/sh
# Render the same artwork as the status item without opening a window.
set -eu
cd "$(dirname "$0")/.."
OUT=.build/glyph-preview
mkdir -p "$OUT"
cat > "$OUT/main.swift" <<'EOF'
import AppKit

// A standalone Swift executable has no Resources directory. Register both
// resolutions under the names AppKit would find in a packaged build.
for name in ["BadgeFlying", "BadgePerched"] {
    let image = NSImage(size: NSSize(width: 22, height: 22))
    for suffix in ["", "@2x"] {
        let data = try Data(contentsOf: URL(fileURLWithPath: "Resources/\(name)\(suffix).png"))
        let rep = NSBitmapImageRep(data: data)!
        rep.size = image.size
        image.addRepresentation(rep)
    }
    precondition(image.setName(name))
    precondition(NSImage(named: name) === image)
}

let flying = MenuBarGlyph.robin(perched: false)
let perched = MenuBarGlyph.robin(perched: true)
let statusSide = MenuBarGlyph.size(inPill: false).width
let out = URL(fileURLWithPath: CommandLine.arguments[1])
let size = NSSize(width: 500, height: 146)
for scale in [1, 2] {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size.width) * scale,
                               pixelsHigh: Int(size.height) * scale, bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                               colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    rep.size = size
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    for (row, dark) in [false, true].enumerated() {
        NSAppearance(named: dark ? .darkAqua : .aqua)!.performAsCurrentDrawingAppearance {
            let y = CGFloat(1 - row) * 73
            NSColor(white: dark ? 0.16 : 0.94, alpha: 1).setFill()
            NSRect(x: 0, y: y, width: size.width, height: 73).fill()
            // A colored patch makes the disc's translucent fill visible.
            (dark ? NSColor(calibratedRed: 0.08, green: 0.22, blue: 0.28, alpha: 1)
                  : NSColor(calibratedRed: 0.96, green: 0.84, blue: 0.78, alpha: 1))
                .setFill()
            NSBezierPath(roundedRect: NSRect(x: 184, y: y + 8, width: 224, height: 58),
                         xRadius: 8, yRadius: 8).fill()
            for (index, robin) in [flying, perched].enumerated() {
                let x = 12 + CGFloat(index) * 60
                robin.draw(in: NSRect(x: x, y: y + 10, width: 54, height: 54), warning: false)
                // Title bar, plain and warning menu bar icons, reduced
                // transparency comparisons, and the 16-point menu item.
                let normal = MenuBarGlyph.statusIcon(perched: index == 1, reduceTransparency: false)
                let reduced = MenuBarGlyph.statusIcon(perched: index == 1, reduceTransparency: true)
                let samples: [(MenuBarGlyph, CGFloat, Bool)] = [
                    (robin, 22, false), (normal, statusSide, false), (normal, statusSide, true),
                    (reduced, statusSide, false), (reduced, statusSide, true), (robin, 16, false)
                ]
                for (column, sample) in samples.enumerated() {
                    let (glyph, side, warning) = sample
                    let left = 155 + CGFloat(column) * 56 - side / 2
                    let bottom = y + 51 - CGFloat(index) * 30 - side / 2
                    let rect = NSRect(x: left, y: bottom, width: side, height: side)
                    glyph.draw(in: rect, warning: warning)
                }
            }
        }
    }
    let filename = scale == 1 ? "glyphs.png" : "glyphs@2x.png"
    try rep.representation(using: .png, properties: [:])!.write(to: out.appendingPathComponent(filename))
    print("Wrote \(out.path)/\(filename)")
}
EOF
swiftc -swift-version 6 -default-isolation MainActor Sources/BadgeArtwork.swift \
    Sources/MenuBarGlyph.swift "$OUT/main.swift" -o "$OUT/render"
"$OUT/render" "$OUT"
