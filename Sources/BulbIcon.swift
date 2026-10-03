import AppKit

/// The menu bar bulb, drawn by hand. SF Symbols' lightbulb stands taller than
/// the Wi-Fi and battery icons, and outlined it shows three bars at the base
/// (the glass edge plus two). This one leaves the glass open at the neck so
/// both states have exactly two bars, and "on" adds glow rays.
enum BulbIcon {
    enum Style { case off, on, unavailable }

    static let size = NSSize(width: 18, height: 16)

    private static let line: CGFloat = 1.25
    private static let center = NSPoint(x: 9, y: 8.8)
    private static let radius: CGFloat = 4.0
    private static let neckY: CGFloat = 4.6
    private static let neckHalf: CGFloat = 1.8

    static func image(_ style: Style) -> NSImage {
        let image = NSImage(size: size, flipped: false) { _ in
            NSColor.black.set()
            switch style {
            case .on:
                glass(closed: true).fill()
                bars()
                rays()
            case .off:
                outline()
                bars()
            case .unavailable:
                outline()
                bars()
                slash()
            }
            return true
        }
        image.isTemplate = true
        return image
    }

    /// Globe plus tapered neck. Open, it is a U with no line across the neck.
    private static func glass(closed: Bool) -> NSBezierPath {
        // The globe meets the neck at 215° and 325°; the clockwise tangent
        // there is (sin, -cos) = (∓0.574, 0.819), which the curves match.
        func point(_ degrees: CGFloat) -> NSPoint {
            let a = degrees * .pi / 180
            return NSPoint(x: center.x + radius * cos(a), y: center.y + radius * sin(a))
        }
        let left = point(215), right = point(325)
        let neckLeft = NSPoint(x: center.x - neckHalf, y: neckY)
        let neckRight = NSPoint(x: center.x + neckHalf, y: neckY)
        let k: CGFloat = 1.1

        let path = NSBezierPath()
        path.move(to: neckLeft)
        path.curve(to: left,
                   controlPoint1: NSPoint(x: neckLeft.x, y: neckLeft.y + 0.9),
                   controlPoint2: NSPoint(x: left.x + 0.574 * k, y: left.y - 0.819 * k))
        path.appendArc(withCenter: center, radius: radius, startAngle: 215, endAngle: 325, clockwise: true)
        path.curve(to: neckRight,
                   controlPoint1: NSPoint(x: right.x - 0.574 * k, y: right.y - 0.819 * k),
                   controlPoint2: NSPoint(x: neckRight.x, y: neckRight.y + 0.9))
        if closed { path.close() }
        return path
    }

    /// Stroke kept inside the silhouette, so off and on are the same size and
    /// the open ends are cut flat at the neck.
    private static func outline() {
        NSGraphicsContext.saveGraphicsState()
        glass(closed: true).addClip()
        let path = glass(closed: false)
        path.lineWidth = line * 2
        path.lineJoinStyle = .round
        path.stroke()
        NSGraphicsContext.restoreGraphicsState()
    }

    private static func bars() {
        let h: CGFloat = 1.1
        for (y, halfWidth) in [(2.6, neckHalf), (0.9, neckHalf - 0.5)] as [(CGFloat, CGFloat)] {
            NSBezierPath(roundedRect: NSRect(x: center.x - halfWidth, y: y, width: halfWidth * 2, height: h),
                         xRadius: h / 2, yRadius: h / 2).fill()
        }
    }

    private static func rays() {
        for degrees in stride(from: 0.0, through: 180.0, by: 45.0) {
            let a = CGFloat(degrees) * .pi / 180
            let ray = NSBezierPath()
            ray.move(to: NSPoint(x: center.x + 5.4 * cos(a), y: center.y + 5.4 * sin(a)))
            ray.line(to: NSPoint(x: center.x + 6.6 * cos(a), y: center.y + 6.6 * sin(a)))
            ray.lineWidth = line
            ray.lineCapStyle = .round
            ray.stroke()
        }
    }

    /// Diagonal strike with a transparent gap either side so it reads at 16pt.
    private static func slash() {
        let path = NSBezierPath()
        path.move(to: NSPoint(x: 3.5, y: 14.5))
        path.line(to: NSPoint(x: 14.5, y: 1.0))
        path.lineCapStyle = .round
        let context = NSGraphicsContext.current
        context?.compositingOperation = .destinationOut
        path.lineWidth = line + 2
        path.stroke()
        context?.compositingOperation = .sourceOver
        path.lineWidth = line
        path.stroke()
    }
}
