import AppKit
import CoreGraphics

enum StatusBarIcon {
    enum Device {
        case keyboard
        case mouse
    }

    private static let canvasSize = NSSize(width: 18, height: 18)
    private static let center = CGPoint(x: 9, y: 9)
    private static let ringRadius: CGFloat = 7.75
    private static let ringLineWidth: CGFloat = 1.85

    static func render(device: Device, reading: BatteryReading?) -> NSImage {
        let image = NSImage(size: canvasSize, flipped: false) { _ in
            drawRing(percent: reading?.percent)
            drawDeviceGlyph(device, isDimmed: reading == nil)
            if reading?.charge == .charging {
                drawChargingBolt()
            }
            return true
        }
        image.isTemplate = true
        return image
    }

    private static func drawRing(percent: Int?) {
        let ringRect = CGRect(
            x: center.x - ringRadius,
            y: center.y - ringRadius,
            width: ringRadius * 2,
            height: ringRadius * 2
        )

        let trackPath = NSBezierPath(ovalIn: ringRect)
        trackPath.lineWidth = ringLineWidth
        NSColor.black.withAlphaComponent(0.22).setStroke()
        trackPath.stroke()

        guard let percent else { return }
        let clamped = max(0, min(100, percent))
        guard clamped > 0 else { return }

        let progressPath: NSBezierPath
        if clamped >= 100 {
            progressPath = NSBezierPath(ovalIn: ringRect)
        } else {
            progressPath = NSBezierPath()
            let endAngle = 90 - 360 * CGFloat(clamped) / 100
            progressPath.appendArc(
                withCenter: center,
                radius: ringRadius,
                startAngle: 90,
                endAngle: endAngle,
                clockwise: true
            )
            progressPath.lineCapStyle = .round
        }
        progressPath.lineWidth = ringLineWidth
        NSColor.black.setStroke()
        progressPath.stroke()
    }

    private static func drawDeviceGlyph(_ device: Device, isDimmed: Bool) {
        let color = NSColor.black.withAlphaComponent(isDimmed ? 0.45 : 1.0)
        color.setStroke()
        color.setFill()

        switch device {
        case .keyboard:
            let body = NSBezierPath(
                roundedRect: NSRect(x: 4.5, y: 6.1, width: 9.0, height: 5.8),
                xRadius: 1.2,
                yRadius: 1.2
            )
            body.lineWidth = 1.15
            body.stroke()

            let keyRadius: CGFloat = 0.48
            for x in [6.9, 9.0, 11.1] as [CGFloat] {
                let dotRect = NSRect(
                    x: x - keyRadius,
                    y: 9.95 - keyRadius,
                    width: keyRadius * 2,
                    height: keyRadius * 2
                )
                NSBezierPath(ovalIn: dotRect).fill()
            }

            let spacebar = NSBezierPath()
            spacebar.move(to: CGPoint(x: 7.0, y: 7.95))
            spacebar.line(to: CGPoint(x: 11.0, y: 7.95))
            spacebar.lineWidth = 0.95
            spacebar.lineCapStyle = .round
            spacebar.stroke()

        case .mouse:
            let body = NSBezierPath(
                roundedRect: NSRect(x: 6.1, y: 4.5, width: 5.8, height: 9.0),
                xRadius: 2.9,
                yRadius: 2.9
            )
            body.lineWidth = 1.15
            body.stroke()

            let wheel = NSBezierPath()
            wheel.move(to: CGPoint(x: 9.0, y: 9.7))
            wheel.line(to: CGPoint(x: 9.0, y: 11.4))
            wheel.lineWidth = 1.15
            wheel.lineCapStyle = .round
            wheel.stroke()
        }
    }

    private static func drawChargingBolt() {
        let bolt = NSBezierPath()
        bolt.move(to: CGPoint(x: 15.4, y: 6.4))
        bolt.line(to: CGPoint(x: 12.8, y: 3.4))
        bolt.line(to: CGPoint(x: 14.5, y: 3.4))
        bolt.line(to: CGPoint(x: 14.0, y: 0.8))
        bolt.line(to: CGPoint(x: 16.6, y: 3.8))
        bolt.line(to: CGPoint(x: 14.9, y: 3.8))
        bolt.close()

        if let context = NSGraphicsContext.current {
            context.saveGraphicsState()
            context.cgContext.setBlendMode(.clear)
            bolt.lineWidth = 1.8
            bolt.lineJoinStyle = .round
            bolt.lineCapStyle = .round
            NSColor.black.setStroke()
            NSColor.black.setFill()
            bolt.stroke()
            bolt.fill()
            context.restoreGraphicsState()
        }

        NSColor.black.setFill()
        bolt.fill()
    }
}
