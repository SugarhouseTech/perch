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
let size = NSSize(width: 368, height: 146)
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
            for (index, robin) in [flying, perched].enumerated() {
                let x = 12 + CGFloat(index) * 60
                robin.draw(in: NSRect(x: x, y: y + 10, width: 54, height: 54), warning: false)
                // Title bar, menu bar, permission warning, and menu item.
                for (column, side) in [22, statusSide, statusSide, 16].enumerated() {
                    let left = 155 + CGFloat(column) * 56 - side / 2
                    let bottom = y + 51 - CGFloat(index) * 30 - side / 2
                    robin.draw(in: NSRect(x: left, y: bottom, width: side, height: side),
                               warning: column == 2)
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
