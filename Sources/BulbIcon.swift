import AppKit

/// The menu bar bulb: SF Symbols' `lightbulb` (off) and `lightbulb.max.fill`
/// (on, with glow rays), shrunk to sit level with Wi-Fi and battery.
///
/// Under the glass both symbols have one bar and a rounded cap. The outlined
/// one also closes the glass with a thick bottom edge, which reads as a third
/// line, so that edge is cut out. It is found by scanning the rendered symbol
/// rather than hard-coded, so this follows the installed SF Symbols.
enum BulbIcon {
    enum Style { case off, on, unavailable }

    /// Kirtan settled on 14.5pt after trying 12 and 13.5.
    static let pointSize: CGFloat = 14.5

    private static let off = removingPiece(2, from: symbol("lightbulb"))   // cap, bar, glass edge…
    private static let on = symbol("lightbulb.max.fill")

    /// Both states share one canvas so the status item doesn't change width
    /// when the light flips.
    private static let canvas = NSSize(width: max(off.size.width, on.size.width),
                                       height: max(off.size.height, on.size.height))

    /// The on bulb sits on the canvas floor with its rays filling the top. The
    /// off bulb has no rays, so on the floor it looked low; it is lifted until
    /// its own outline is centred instead.
    private static let offLift: CGFloat = {
        let pieces = horizontalPieces(of: off)
        guard let bottom = pieces.first?.bottom, let top = pieces.last?.top else { return 0 }
        return max(0, (canvas.height / 2 - (bottom + top) / 2).rounded())
    }()

    static func image(_ style: Style) -> NSImage {
        let body = style == .on ? on : off
        let origin = NSPoint(x: ((canvas.width - body.size.width) / 2).rounded(),
                             y: style == .on ? 0 : offLift)
        let image = NSImage(size: canvas, flipped: false) { _ in
            body.draw(at: origin, from: .zero, operation: .sourceOver, fraction: 1)
            if style == .unavailable { slash(across: NSRect(origin: origin, size: body.size)) }
            return true
        }
        image.isTemplate = true
        return image
    }

    private static func symbol(_ name: String) -> NSImage {
        let config = NSImage.SymbolConfiguration(pointSize: pointSize, weight: .regular)
        return NSImage(systemSymbolName: name, accessibilityDescription: nil)?.withSymbolConfiguration(config)
            ?? NSImage(size: NSSize(width: 10, height: 16))
    }

    /// Cuts out the `index`th horizontal piece (counting up from the bottom
    /// along the centre line) and drops everything above it to close the gap.
    private static func removingPiece(_ index: Int, from symbol: NSImage) -> NSImage {
        let pieces = horizontalPieces(of: symbol)
        guard pieces.count > index else { return symbol }
        let margin: CGFloat = 0.1   // clear the anti-aliased edge rows too
        let lower = pieces[index].bottom - margin, upper = pieces[index].top + margin
        let removed = upper - lower
        let size = symbol.size

        return NSImage(size: NSSize(width: size.width, height: size.height - removed), flipped: false) { _ in
            NSGraphicsContext.saveGraphicsState()
            NSRect(x: 0, y: 0, width: size.width, height: lower).clip()
            symbol.draw(at: .zero, from: .zero, operation: .sourceOver, fraction: 1)
            NSGraphicsContext.restoreGraphicsState()

            NSGraphicsContext.saveGraphicsState()
            NSRect(x: 0, y: lower, width: size.width, height: size.height).clip()
            symbol.draw(at: NSPoint(x: 0, y: -removed), from: .zero, operation: .sourceOver, fraction: 1)
            NSGraphicsContext.restoreGraphicsState()
            return true
        }
    }

    /// Ink runs down the symbol's centre column, bottom first, in points.
    private static func horizontalPieces(of symbol: NSImage) -> [(bottom: CGFloat, top: CGFloat)] {
        let scale: CGFloat = 16
        let w = Int(symbol.size.width * scale), h = Int(symbol.size.height * scale)
        guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: w, pixelsHigh: h,
                                         bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                         colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else { return [] }
        rep.size = symbol.size
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        symbol.draw(in: NSRect(origin: .zero, size: symbol.size))
        NSGraphicsContext.restoreGraphicsState()

        var pieces: [(bottom: CGFloat, top: CGFloat)] = []
        var start: Int?
        for y in 0..<h {
            let inked = (rep.colorAt(x: w / 2, y: h - 1 - y)?.alphaComponent ?? 0) > 0.5
            if inked, start == nil { start = y }
            if !inked, let s = start {
                pieces.append((CGFloat(s) / scale, CGFloat(y) / scale))
                start = nil
            }
        }
        return pieces
    }

    /// Diagonal strike with a transparent gap either side so it reads at menu bar size.
    private static func slash(across rect: NSRect) {
        let path = NSBezierPath()
        path.move(to: NSPoint(x: rect.minX + 1, y: rect.maxY - 1))
        path.line(to: NSPoint(x: rect.maxX - 1, y: rect.minY + 1))
        path.lineCapStyle = .round
        let context = NSGraphicsContext.current
        context?.compositingOperation = .destinationOut
        path.lineWidth = 3.2
        path.stroke()
        context?.compositingOperation = .sourceOver
        path.lineWidth = 1.2
        path.stroke()
    }
}
