import AppKit

nonisolated struct BadgeAppearance: Equatable {
    static let colorKey = "badgeUsesColor"
    static let fadeKey = "badgeFadeInactive"
    static let `default` = Self(color: true, fadeInactive: false)

    let color: Bool
    let fadeInactive: Bool

    static func stored(in defaults: UserDefaults) -> Self {
        Self(color: defaults.object(forKey: colorKey) as? Bool ?? Self.default.color,
             fadeInactive: defaults.object(forKey: fadeKey) as? Bool ?? Self.default.fadeInactive)
    }

    func needsFocus(showsFocused: Bool, showsPinned: Bool, hasPins: Bool) -> Bool {
        showsFocused || (color && fadeInactive && showsPinned && hasPins)
    }

    func usesColor(perched: Bool, active: Bool) -> Bool {
        color && !(perched && fadeInactive && !active)
    }
}

/// Both the overlay and the sample window use the same eight images.
/// Transform each resolution once so a hover or focus change only redraws.
enum BadgeArtwork {
    private struct Key: Hashable {
        let perched: Bool
        let dark: Bool
        let color: Bool
    }
    private static var cache: [Key: NSImage] = [:]

    static func image(perched: Bool, dark: Bool, color: Bool) -> NSImage? {
        let key = Key(perched: perched, dark: dark, color: color)
        if let image = cache[key] { return image }
        let name = perched ? "BadgePerched" : "BadgeFlying"
        guard let original = NSImage(named: name) else { return nil }
        let image = variant(of: original, perched: perched, dark: dark, color: color)
        cache[key] = image
        return image
    }

    static func variant(of original: NSImage, perched: Bool, dark: Bool, color: Bool) -> NSImage {
        guard dark || !color else { return original }
        let image = NSImage(size: original.size)
        for case let source as NSBitmapImageRep in original.representations {
            guard let output = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: source.pixelsWide,
                pixelsHigh: source.pixelsHigh, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
                isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else { continue }
            output.size = original.size
            for y in 0..<source.pixelsHigh {
                for x in 0..<source.pixelsWide {
                    guard let pixel = source.colorAt(x: x, y: y)?.usingColorSpace(.sRGB) else { continue }
                    var r = pixel.redComponent, g = pixel.greenComponent, b = pixel.blueComponent
                    if dark {
                        // The pale flying disc becomes blue-grey. Keep the warm breast
                        // and the sunset ring distinct from the cooler background.
                        let neutral = min(r, g, b)
                        let shade = neutral * (perched ? 0.28 : 0.48)
                        r = max(0, r - shade)
                        g = max(0, g - shade * 0.82)
                        b = max(0, b - shade * 0.65)
                        if perched { r *= 0.91; g *= 0.88 }
                    }
                    if !color {
                        let gray = 0.2126 * r + 0.7152 * g + 0.0722 * b
                        r = gray
                        g = gray
                        b = gray
                    }
                    output.setColor(NSColor(deviceRed: r, green: g, blue: b, alpha: pixel.alphaComponent),
                                    atX: x, y: y)
                }
            }
            image.addRepresentation(output)
        }
        return image.representations.isEmpty ? original : image
    }
}
