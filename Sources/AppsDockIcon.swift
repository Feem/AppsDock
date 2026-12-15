import AppKit

/// A transparent, resolution-independent shell. AppKit's drawing coordinates
/// point up. The lid, interior, base and catch share the same opening angle.
enum AppsDockIcon {
    static func image(opening: CGFloat = 0, size: CGFloat = 512) -> NSImage {
        NSImage(size: NSSize(width: size, height: size), flipped: false) { bounds in
            guard let context = NSGraphicsContext.current?.cgContext else { return false }
            draw(in: context, rect: bounds, opening: opening)
            return true
        }
    }

    private static let ink = 0x19262c
    private static let white = 0xffffff
    private static func color(_ hex: Int, _ alpha: CGFloat = 1) -> CGColor {
        CGColor(srgbRed: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255,
                blue: CGFloat(hex & 255) / 255, alpha: alpha)
    }

    static func draw(in c: CGContext, rect: CGRect, opening: CGFloat) {
        c.saveGState()
        defer { c.restoreGState() }
        let side = min(rect.width, rect.height)
        let pixels = abs(c.convertToDeviceSpace(CGSize(width: side, height: 0)).width)
        let p = min(1, max(0, opening))
        let lift = p
        let stroke: CGFloat = (pixels < 28 ? 42 : 30) - (pixels < 28 ? 7 : 15) * lift
        c.translateBy(x: rect.midX, y: rect.midY)
        c.scaleBy(x: side/1024, y: side/1024)
        c.setLineJoin(.round)
        c.setLineCap(.round)
        c.setShouldAntialias(true)

        let tiny = pixels < 28
        let radius = 412 - (tiny ? 74 : 112) * lift
        let lidY = (tiny ? 92 : 122) * lift
        let rimY = (tiny ? -92 : -122) * lift
        let bottomDepth = 89 * lift
        let lidDepth = (tiny ? 121 : 179) * lift
        let lidHeight = radius
        let baseHeight = radius
        let base = shell(x: radius, height: -baseHeight, y: rimY)
        let top = shell(x: radius, height: lidHeight, y: lidY)

        // The cool reflected crescent is clipped to the bottom shell.
        fill(base, c, [0xfafcfe, 0xffffff, 0xe8edf2],
             from: CGPoint(x: 80, y: rimY), to: CGPoint(x: -170, y: rimY - baseHeight))
        c.saveGState()
        c.addPath(base)
        c.clip()
        c.translateBy(x: 0, y: rimY)
        c.scaleBy(x: radius/412, y: baseHeight/412)
        let crescent = CGMutablePath()
        crescent.move(to: CGPoint(x: -326, y: 20))
        crescent.addCurve(to: CGPoint(x: 300, y: -263), control1: CGPoint(x: -291, y: -235),
                          control2: CGPoint(x: 73, y: -425))
        crescent.addLine(to: CGPoint(x: 430, y: -441))
        crescent.addLine(to: CGPoint(x: -440, y: -441))
        crescent.addLine(to: CGPoint(x: -440, y: 20))
        crescent.closeSubpath()
        c.setFillColor(color(0xb9c4ce, 0.78))
        c.addPath(crescent)
        c.fillPath()
        c.restoreGState()
        edge(base, c, width: stroke)

        fill(top, c, [0xff4434, 0xf02316, 0xd81016],
             from: CGPoint(x: 120, y: lidY + lidHeight), to: CGPoint(x: -125, y: lidY))
        c.saveGState()
        c.addPath(top)
        c.clip()
        c.translateBy(x: 0, y: lidY)
        c.scaleBy(x: radius/412, y: lidHeight/412)
        let sideShade = CGMutablePath()
        sideShade.move(to: CGPoint(x: -329, y: -10))
        sideShade.addQuadCurve(to: CGPoint(x: -211, y: 361), control: CGPoint(x: -347, y: 221))
        sideShade.addLine(to: CGPoint(x: -453, y: 400))
        sideShade.addLine(to: CGPoint(x: -453, y: -10))
        c.setFillColor(color(0xa00919, 0.42))
        c.addPath(sideShade)
        c.fillPath()
        c.setStrokeColor(color(white, 0.98 - 0.14 * lift))
        c.setLineWidth((pixels < 40 ? 46 : 36) + lift * 17)
        c.move(to: CGPoint(x: 110 + 71*lift, y: 326 + 6*lift))
        c.addCurve(to: CGPoint(x: 290 - 53*lift, y: 185 + 102*lift),
                   control1: CGPoint(x: 194 + 6*lift, y: 301 + 19*lift),
                   control2: CGPoint(x: 255 - 31*lift, y: 246 + 58*lift))
        c.strokePath()
        if pixels >= 26 {
            c.setFillColor(color(white, 1 - lift))
            c.fillEllipse(in: CGRect(x: 291, y: 107, width: 40, height: 40))
        }
        c.restoreGState()
        edge(top, c, width: stroke)

        let latchRadius = (pixels < 28 ? 161.0 : 154.0) - 74 * lift
        if lift > 0.001 {
            // The lid rolls back around the rear hinge. The two halves have
            // different pitch, and each catch travels with its front rim.
            interior(c, x: radius, y: lidY, depth: lidDepth, stroke: stroke, top: true)
            interior(c, x: radius, y: rimY, depth: bottomDepth, stroke: stroke, top: false)
            let light = min(1, max(0, (lift - 0.15) / 0.85))
            if light > 0 {
                c.saveGState()
                c.setAlpha(light)
                c.scaleBy(x: light, y: light)
                energy(c)
                c.restoreGState()
            }
            latch(c, radius: latchRadius, y: lidY + lidDepth, active: lift)
        }
        latch(c, radius: latchRadius, y: rimY - bottomDepth, active: lift)
    }

    private static func shell(x: CGFloat, height: CGFloat, y: CGFloat) -> CGPath {
        let path = CGMutablePath()
        let k: CGFloat = 0.55228475
        path.move(to: CGPoint(x: -x, y: y))
        path.addCurve(to: CGPoint(x: 0, y: y + height), control1: CGPoint(x: -x, y: y + k * height),
                      control2: CGPoint(x: -k*x, y: y + height))
        path.addCurve(to: CGPoint(x: x, y: y), control1: CGPoint(x: k*x, y: y + height),
                      control2: CGPoint(x: x, y: y + k*height))
        path.closeSubpath()
        return path
    }

    private static func edge(_ shape: CGPath, _ c: CGContext, width: CGFloat) {
        c.setStrokeColor(color(ink))
        c.setLineWidth(width)
        c.addPath(shape)
        c.strokePath()
    }

    private static func fill(_ shape: CGPath, _ c: CGContext, _ stops: [Int], from: CGPoint, to: CGPoint) {
        c.saveGState()
        c.addPath(shape)
        c.clip()
        let gradient = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
                                  colors: stops.map { color($0) } as CFArray, locations: nil)!
        c.drawLinearGradient(gradient, start: from, end: to, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        c.restoreGState()
    }

    private static func interior(_ c: CGContext, x: CGFloat, y: CGFloat,
                                 depth: CGFloat, stroke: CGFloat, top: Bool) {
        let rect = CGRect(x: -x, y: y-depth, width: x*2, height: depth*2)
        let rim = CGPath(ellipseIn: rect, transform: nil)
        let frontY = y + (top ? depth : -depth)
        fill(rim, c, top ? [0x9c8892, 0xe3d5de, 0xffedce] : [0xb39581, 0xf9e3bb, 0xfff9ee],
             from: CGPoint(x: 0, y: y + depth), to: CGPoint(x: 0, y: y-depth))
        edge(rim, c, width: max(stroke * 0.8, 9))
        // The outer lip curves over the warm inner lining.
        let front = CGMutablePath()
        let curve = (frontY-y) * 0.552285
        front.move(to: CGPoint(x: -x, y: y))
        front.addCurve(to: CGPoint(x: 0, y: frontY), control1: CGPoint(x: -x, y: y + curve),
                       control2: CGPoint(x: -x*0.552285, y: frontY))
        front.addCurve(to: CGPoint(x: x, y: y), control1: CGPoint(x: x*0.552285, y: frontY),
                       control2: CGPoint(x: x, y: y + curve))
        edge(front, c, width: 29)
    }

    private static func energy(_ c: CGContext) {
        let glow = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
            colors: [color(white), color(0xfffee0, 0.98), color(0xffdf61, 0.83),
                     color(0xffc237, 0.32), color(0xffc237, 0)] as CFArray,
            locations: [0, 0.2, 0.45, 0.72, 1])!
        let center = CGPoint(x: 0, y: 29)
        c.drawRadialGradient(glow, startCenter: center, startRadius: 0,
                             endCenter: center, endRadius: 270, options: [])
        for (x, y, r) in [(0.0, 29.0, 145.0), (-157, 114, 34), (156, 8, 49), (-103, -76, 21)] {
            c.saveGState()
            c.translateBy(x: x, y: y)
            let star = CGMutablePath()
            star.move(to: CGPoint(x: 0, y: r))
            for point in [CGPoint(x: r*0.79, y: 0), CGPoint(x: 0, y: -r),
                          CGPoint(x: -r*0.79, y: 0), CGPoint(x: 0, y: r)] {
                star.addQuadCurve(to: point, control: .zero)
            }
            c.setShadow(offset: .zero, blur: max(1, c.convertToDeviceSpace(CGSize(width: 13, height: 0)).width),
                        color: color(0xffbb12, 0.92))
            c.addPath(star)
            c.setFillColor(color(white))
            c.setStrokeColor(color(0xfff6b2))
            c.setLineWidth(6)
            c.drawPath(using: .fillStroke)
            c.restoreGState()
        }
    }

    private static func latch(_ c: CGContext, radius: CGFloat, y: CGFloat, active: CGFloat) {
        for (fraction, hex) in [(1.0, ink), (0.74, 0xf8fcff), (0.56, ink), (0.44, white)] {
            let r = (fraction + (fraction == 0.44 ? 0.03 * active : 0)) * radius
            c.setFillColor(color(hex))
            c.fillEllipse(in: CGRect(x: -r, y: y - r, width: r * 2, height: r * 2))
        }
    }
}
