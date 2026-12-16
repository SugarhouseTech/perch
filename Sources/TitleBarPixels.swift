import CoreGraphics

/// A window's title bar as the store build sees it: a capture of the window's
/// top strip, one pixel to a point.
///
/// Inside the App Sandbox an app cannot be asked what lies along its title
/// bar (see `Edition`), but with Screen Recording its window can be looked
/// at. Text, icons and controls are drawn with edges; the background between
/// them, whatever its colour, is flat. So a point is taken where it differs
/// from its neighbour, and the same search the full build runs over the
/// app's answers runs over these columns instead (`TitleBarSlotFinder.lookedEntry`).
nonisolated struct TitleBarPixels {
    /// How much of the window's top is captured: the tallest unified toolbar
    /// and a little more.
    static let height: CGFloat = 56
    /// The difference in any channel, out of 255, that makes an edge. A
    /// window's inactive traffic lights, the faintest thing worth seeing,
    /// differ from their background by about 50.
    static let threshold = 24
    /// Columns either side of an edge also counted as taken, so a search
    /// sampling every few points cannot step over a thin stroke, and an
    /// anti-aliased glyph's fading edge is not covered.
    static let margin = 2

    let width: Int
    let height: Int
    /// Red, green, blue and alpha for each pixel, row by row from the top.
    let rgba: [UInt8]

    init(width: Int, height: Int, rgba: [UInt8]) {
        let whole = width > 0 && height > 0 && rgba.count >= width * height * 4
        self.width = whole ? width : 0
        self.height = whole ? height : 0
        self.rgba = rgba
    }

    /// A capture drawn at `width` by `height` pixels, one to a point,
    /// whatever its own scale, or nil if it cannot be drawn.
    init?(_ image: CGImage, width: Int, height: Int) {
        guard width > 0, height > 0 else { return nil }
        var rgba = [UInt8](repeating: 0, count: width * height * 4)
        let drawn = rgba.withUnsafeMutableBytes { buffer -> Bool in
            guard let ctx = CGContext(data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8,
                                      bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            ctx.interpolationQuality = .medium
            ctx.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        guard drawn else { return nil }
        self.init(width: width, height: height, rgba: rgba)
    }

    /// Whether the pixel differs from the one to its left or above it.
    /// Pixels outside the window, such as those past its rounded corners,
    /// are transparent and never count.
    func isEdge(x: Int, y: Int) -> Bool {
        guard x > 0, y > 0, x < width, y < height else { return false }
        let i = (y * width + x) * 4
        guard rgba[i + 3] == 255 else { return false }
        return differs(i, i - 4) || differs(i, i - width * 4)
    }

    private func differs(_ a: Int, _ b: Int) -> Bool {
        guard rgba[b + 3] == 255 else { return false }
        return max(abs(Int(rgba[a]) - Int(rgba[b])),
                   abs(Int(rgba[a + 1]) - Int(rgba[b + 1])),
                   abs(Int(rgba[a + 2]) - Int(rgba[b + 2]))) > Self.threshold
    }

    /// The window's traffic lights: their middle line, from the window's top,
    /// and where the last of them ends, from its left. Nil when nothing near
    /// the top-left corner looks like them, as in a window that hides them.
    ///
    /// The lights are the first thing drawn near the corner, so their rows
    /// are the first run of rows with edges there, and they end where those
    /// rows' edges, read from the left, stop coming close together.
    var trafficLights: (midY: CGFloat, maxX: CGFloat)? {
        guard height > 2 else { return nil }
        let corner = 4..<Int(TitleBarSlot.leftExclusion)
        var rows: [Int] = []
        for y in 2..<min(height, 48) where corner.contains(where: { isEdge(x: $0, y: y) }) {
            if let last = rows.last, y - last > 3 { break }
            rows.append(y)
        }
        guard let first = rows.first, let last = rows.last else { return nil }
        let columns = (0..<min(width, 160)).filter { x in rows.contains { isEdge(x: x, y: $0) } }
        // The lights start within a plain or toolbar window's inset of the corner.
        guard let start = columns.first, start < 30 else { return nil }
        var end = start
        for x in columns where x > end {
            guard x - end <= 12 else { break }
            end = x
        }
        return (CGFloat(first + last) / 2, CGFloat(end))
    }

    private func buttonRows(top: CGFloat, side: CGFloat) -> Range<Int> {
        let low = max(1, Int(top) - 2)
        return low..<max(low, min(height, Int(top + side) + 2))
    }

    /// Exclude the margin added around each edge so a button can sit flush
    /// beside a control. Clip to the capture before testing for overlap.
    static func interior(at x: CGFloat, side: CGFloat, width: Int) -> Range<Int> {
        let low = max(0, Int(x.rounded()) + margin)
        let high = min(width, Int((x + side).rounded()) - margin)
        return low..<max(low, high)
    }

    /// Checking a settled button only needs its footprint. An edge would
    /// mark every column within `margin` of it in the full search below.
    func coversEdge(at x: CGFloat, top: CGFloat, side: CGFloat) -> Bool {
        let inside = Self.interior(at: x, side: side, width: width)
        guard !inside.isEmpty else { return false }
        let columns = max(0, inside.lowerBound - Self.margin)..<min(width, inside.upperBound + Self.margin)
        let rows = buttonRows(top: top, side: side)
        return columns.contains { x in rows.contains { isEdge(x: x, y: $0) } }
    }

    /// For each column, whether a button `side` tall with its top edge `top`
    /// below the window's would cover something there, a couple of points
    /// above and below included.
    func busyColumns(top: CGFloat, side: CGFloat) -> [Bool] {
        let rows = buttonRows(top: top, side: side)
        var busy = [Bool](repeating: false, count: width)
        for x in 0..<width where rows.contains(where: { isEdge(x: x, y: $0) }) {
            for near in max(0, x - Self.margin)...min(width - 1, x + Self.margin) { busy[near] = true }
        }
        return busy
    }
}
