import AppKit
import CoreGraphics

enum StatusBarIcon {
    enum Device {
        case keyboard
        case mouse
    }

    struct RenderKey: Equatable {
        enum Appearance: Equatable {
            case noReading
            case normal(Int)
            case lowBattery(Int)
            case charging(Int)
            case full

            var isTemplate: Bool {
                switch self {
                case .noReading, .normal: return true
                case .lowBattery, .charging, .full: return false
                }
            }
        }

        let device: Device
        let appearance: Appearance

        init(device: Device, reading: BatteryReading?, isCurrent: Bool = true) {
            self.device = device
            guard let reading else {
                self.appearance = .noReading
                return
            }
            let percent = max(0, min(100, reading.percent))
            if isCurrent && reading.charge == .full {
                self.appearance = .full
            } else if isCurrent && reading.charge == .charging {
                self.appearance = .charging(percent)
            } else if percent <= 20 {
                self.appearance = .lowBattery(percent)
            } else {
                self.appearance = .normal(percent)
            }
        }
    }

    struct CombinedRenderKey: Equatable {
        let keyboard: RenderKey
        let mouse: RenderKey

        var isTemplate: Bool {
            keyboard.appearance.isTemplate && mouse.appearance.isTemplate
        }
    }

    private static let canvasSize = NSSize(width: 18, height: 18)
    private static let iconSpacing: CGFloat = 8
    private static let combinedHorizontalPadding: CGFloat = 2
    private static let combinedCanvasSize = NSSize(width: canvasSize.width * 2 + iconSpacing, height: canvasSize.height)
    static let combinedStatusItemLength: CGFloat = combinedCanvasSize.width + combinedHorizontalPadding * 2
    private static let center = CGPoint(x: 9, y: 9)
    private static let ringRadius: CGFloat = 7.75
    private static let ringLineWidth: CGFloat = 1.85

    private struct Style {
        let ringColor: NSColor
        let trackAlpha: CGFloat
        let glyphColor: NSColor
        let boltColor: NSColor?
        let percent: Int?
        let isDimmed: Bool
    }

    static func render(device: Device, reading: BatteryReading?, isCurrent: Bool = true) -> NSImage {
        render(for: RenderKey(device: device, reading: reading, isCurrent: isCurrent))
    }

    static func render(for key: RenderKey) -> NSImage {
        let useTemplateColors = key.appearance.isTemplate
        let image = NSImage(size: canvasSize, flipped: false) { _ in
            drawIcon(for: key, offsetX: 0, useTemplateColors: useTemplateColors)
            return true
        }
        image.isTemplate = useTemplateColors
        return image
    }

    static func renderCombined(for key: CombinedRenderKey) -> NSImage {
        let useTemplateColors = key.isTemplate
        let image = NSImage(size: combinedCanvasSize, flipped: false) { _ in
            drawIcon(for: key.keyboard, offsetX: 0, useTemplateColors: useTemplateColors)
            drawIcon(for: key.mouse, offsetX: canvasSize.width + iconSpacing, useTemplateColors: useTemplateColors)
            return true
        }
        image.isTemplate = useTemplateColors
        return image
    }

    private static func drawIcon(for key: RenderKey, offsetX: CGFloat, useTemplateColors: Bool) {
        let context = NSGraphicsContext.current
        context?.saveGraphicsState()
        context?.cgContext.translateBy(x: offsetX, y: 0)
        let style = style(for: key.appearance, useTemplateColors: useTemplateColors)
        drawRing(percent: style.percent, color: style.ringColor, trackAlpha: style.trackAlpha)
        drawDeviceGlyph(key.device, color: style.glyphColor, isDimmed: style.isDimmed)
        if let boltColor = style.boltColor {
            drawChargingBolt(color: boltColor)
        }
        context?.restoreGraphicsState()
    }

    private static func style(for appearance: RenderKey.Appearance, useTemplateColors: Bool) -> Style {
        let monochrome: NSColor = useTemplateColors ? .black : .labelColor
        switch appearance {
        case .noReading:
            return Style(
                ringColor: monochrome,
                trackAlpha: 0.22,
                glyphColor: monochrome,
                boltColor: nil,
                percent: nil,
                isDimmed: true
            )
        case .normal(let percent):
            return Style(
                ringColor: monochrome,
                trackAlpha: 0.22,
                glyphColor: monochrome,
                boltColor: nil,
                percent: percent,
                isDimmed: false
            )
        case .lowBattery(let percent):
            return Style(
                ringColor: .systemRed,
                trackAlpha: 0.26,
                glyphColor: .labelColor,
                boltColor: nil,
                percent: percent,
                isDimmed: false
            )
        case .charging(let percent):
            return Style(
                ringColor: .systemGreen,
                trackAlpha: 0.26,
                glyphColor: .labelColor,
                boltColor: .systemGreen,
                percent: percent,
                isDimmed: false
            )
        case .full:
            return Style(
                ringColor: .systemGreen,
                trackAlpha: 0.26,
                glyphColor: .systemGreen,
                boltColor: .systemGreen,
                percent: 100,
                isDimmed: false
            )
        }
    }

    private static func drawRing(percent: Int?, color: NSColor, trackAlpha: CGFloat) {
        let ringRect = CGRect(
            x: center.x - ringRadius,
            y: center.y - ringRadius,
            width: ringRadius * 2,
            height: ringRadius * 2
        )

        let trackPath = NSBezierPath(ovalIn: ringRect)
        trackPath.lineWidth = ringLineWidth
        color.withAlphaComponent(trackAlpha).setStroke()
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
        color.setStroke()
        progressPath.stroke()
    }

    private static func drawDeviceGlyph(_ device: Device, color: NSColor, isDimmed: Bool) {
        let glyphColor = color.withAlphaComponent(isDimmed ? 0.45 : 1.0)
        glyphColor.setStroke()
        glyphColor.setFill()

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

    private static func drawChargingBolt(color: NSColor) {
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

        color.setFill()
        bolt.fill()
    }
}
