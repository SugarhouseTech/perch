import AppKit
import Testing
@testable import Perch

@Suite struct BadgeAppearanceTests {
    @Test func existingUsersKeepColorAndTheFadeChoiceIsIndependent() throws {
        let name = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        #expect(BadgeAppearance.stored(in: defaults) == BadgeAppearance(color: true, fadeInactive: false))
        defaults.set(true, forKey: BadgeAppearance.fadeKey)
        defaults.set(false, forKey: BadgeAppearance.colorKey)
        #expect(BadgeAppearance.stored(in: defaults) == BadgeAppearance(color: false, fadeInactive: true))
        defaults.set(true, forKey: BadgeAppearance.colorKey)
        #expect(BadgeAppearance.stored(in: defaults).fadeInactive)
    }

    @Test(arguments: [true, false], [true, false])
    func focusAndColor(color: Bool, fade: Bool) {
        let style = BadgeAppearance(color: color, fadeInactive: fade)
        #expect(style.usesColor(perched: false, active: true) == color)
        #expect(style.usesColor(perched: true, active: true) == color)
        #expect(style.usesColor(perched: true, active: false) == (color && !fade))
        #expect(style.needsFocus(showsFocused: true, showsPinned: false, hasPins: false))
        #expect(!style.needsFocus(showsFocused: false, showsPinned: true, hasPins: false))
        #expect(!style.needsFocus(showsFocused: false, showsPinned: false, hasPins: true))
        #expect(style.needsFocus(showsFocused: false, showsPinned: true, hasPins: true) == (color && fade))
    }

    @MainActor @Test(arguments: ["BadgeFlying", "BadgePerched"], ["", "@2x"])
    func bothAppearancesPreserveSizeAndTransparency(name: String, suffix: String) throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
        let data = try Data(contentsOf: root.appendingPathComponent("Resources/\(name)\(suffix).png"))
        let source = try #require(NSBitmapImageRep(data: data))
        let original = NSImage(size: NSSize(width: 22, height: 22))
        original.addRepresentation(source)
        for dark in [false, true] {
            for color in [false, true] {
                let image = BadgeArtwork.variant(of: original, perched: name == "BadgePerched", dark: dark, color: color)
                let rep = try #require(image.representations.first as? NSBitmapImageRep)
                #expect(rep.pixelsWide == source.pixelsWide)
                #expect(rep.pixelsHigh == source.pixelsHigh)
                #expect(image.size == original.size)
                var hasColor = false, changed = false, alphaPreserved = true
                for y in 0..<rep.pixelsHigh {
                    for x in 0..<rep.pixelsWide {
                        guard let pixel = rep.colorAt(x: x, y: y), let before = source.colorAt(x: x, y: y) else {
                            Issue.record("Missing pixel")
                            return
                        }
                        if abs(pixel.alphaComponent - before.alphaComponent) > 0.005 { alphaPreserved = false }
                        if pixel.alphaComponent < 0.5 { continue }
                        if abs(pixel.redComponent - pixel.greenComponent) > 0.01 ||
                            abs(pixel.greenComponent - pixel.blueComponent) > 0.01 { hasColor = true }
                        if abs(pixel.redComponent - before.redComponent) > 0.05 { changed = true }
                    }
                }
                #expect(hasColor == color)
                #expect(changed == (dark || !color))
                #expect(alphaPreserved)
            }
        }
    }
}
