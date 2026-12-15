import AppKit

enum FolderBadge {
    static let thumbnails = "appsdock.thumbnails"

    /// The drawing handler is resolution independent, including on a Retina Dock.
    static func image(items: [NSImage], symbol: String? = nil, size: CGFloat = 512) -> NSImage {
        let icons = Array(items.prefix(4))
        let glyph = (symbol == thumbnails ? nil : symbol).flatMap { NSImage(systemSymbolName: $0, accessibilityDescription: nil) }?
            .withSymbolConfiguration(NSImage.SymbolConfiguration(pointSize: 256, weight: .medium)
                .applying(.init(paletteColors: [.white])))
        return NSImage(size: NSSize(width: size, height: size), flipped: false) { _ in
            guard let ctx = NSGraphicsContext.current?.cgContext else { return false }
            ctx.saveGState()
            defer { ctx.restoreGState() }
            ctx.scaleBy(x: size / 1024, y: size / 1024)
            ctx.interpolationQuality = .high
            drawFolder(ctx)
            if let glyph = glyph {
                let scale = 446 / max(glyph.size.width, glyph.size.height, 1)
                let w = glyph.size.width * scale, h = glyph.size.height * scale
                shadow(ctx, rise: 10, blur: 18, alpha: 0.32)
                glyph.draw(in: CGRect(x: 512 - w / 2, y: 438 - h / 2, width: w, height: h))
            } else {
                for i in 0..<4 {
                    let x = 362 + CGFloat(i % 2) * 300
                    let y = 587 - CGFloat(i / 2) * 300
                    if icons.isEmpty {
                        ctx.saveGState()
                        ctx.translateBy(x: x - 128, y: y - 128)
                        drawTile(i, ctx)
                        ctx.restoreGState()
                    } else if i < icons.count {
                        // macOS application icons include a transparent margin.
                        icons[i].draw(in: CGRect(x: x - 154, y: y - 154, width: 308, height: 308))
                    } else {
                        ctx.saveGState()
                        ctx.translateBy(x: x - 122, y: y - 122)
                        ctx.addPath(squircle(width: 244))
                        ctx.setFillColor(color(0x0c456c, alpha: 0.11))
                        ctx.fillPath()
                        ctx.restoreGState()
                    }
                }
            }
            return true
        }
    }

    private static func color(_ rgb: Int, alpha: CGFloat = 1) -> CGColor {
        CGColor(srgbRed: CGFloat(rgb >> 16) / 255, green: CGFloat(rgb >> 8 & 255) / 255,
                blue: CGFloat(rgb & 255) / 255, alpha: alpha)
    }

    private static func shadow(_ c: CGContext, rise: CGFloat, blur: CGFloat, alpha: CGFloat) {
        let factor = abs(c.convertToDeviceSpace(CGSize(width: 0, height: 1)).height)
        c.setShadow(offset: CGSize(width: 0, height: -rise * factor), blur: blur * factor,
                    color: color(0x00233d, alpha: alpha))
    }

    private static func squircle(width: CGFloat) -> CGPath {
        let path = CGMutablePath()
        let s = width / 100
        var t = CGAffineTransform(scaleX: s, y: s)
        path.move(to: CGPoint(x: 35, y: 0), transform: t)
        for _ in 0..<4 {
            path.addLine(to: CGPoint(x: 65, y: 0), transform: t)
            path.addCurve(to: CGPoint(x: 93, y: 7), control1: CGPoint(x: 82, y: 0),
                          control2: CGPoint(x: 88, y: 2), transform: t)
            path.addCurve(to: CGPoint(x: 100, y: 35), control1: CGPoint(x: 98, y: 12),
                          control2: CGPoint(x: 100, y: 18), transform: t)
            t = t.translatedBy(x: 100, y: 0).rotated(by: .pi / 2)
        }
        path.closeSubpath()
        return path
    }

    private static func paint(_ path: CGPath, in c: CGContext, colors: [Int], rise: CGFloat,
                              blur: CGFloat, alpha: CGFloat, rim: CGFloat) {
        c.saveGState()
        shadow(c, rise: rise, blur: blur, alpha: alpha)
        c.addPath(path)
        c.setFillColor(color(colors.last!))
        c.fillPath()
        c.restoreGState()
        let bounds = path.boundingBoxOfPath
        c.saveGState()
        c.addPath(path)
        c.clip()
        let gradient = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
                                  colors: colors.map { color($0) } as CFArray, locations: nil)!
        c.drawLinearGradient(gradient, start: CGPoint(x: bounds.minX, y: bounds.maxY),
                             end: CGPoint(x: bounds.maxX, y: bounds.minY), options: [])
        c.addPath(path)
        c.setLineWidth(rim * 2)
        c.setStrokeColor(color(0xffffff, alpha: 0.36))
        c.strokePath()
        c.restoreGState()
    }

    private static func drawFolder(_ c: CGContext) {
        c.saveGState()
        c.translateBy(x: 100, y: 100)
        let body = squircle(width: 824)
        paint(body, in: c, colors: [0x52ecda, 0x049cb4, 0x085486], rise: 17, blur: 30, alpha: 0.38, rim: 5)
        c.addPath(body)
        c.clip()
        let sheet = CGPath(roundedRect: CGRect(x: 58, y: 315, width: 708, height: 415),
                           cornerWidth: 95, cornerHeight: 95, transform: nil)
        paint(sheet, in: c, colors: [0xffffff, 0xa1eeff], rise: 4, blur: 18, alpha: 0.22, rim: 3)
        let flap = CGMutablePath()
        flap.move(to: CGPoint(x: -8, y: 510))
        flap.addCurve(to: CGPoint(x: 205, y: 756), control1: CGPoint(x: -8, y: 708),
                      control2: CGPoint(x: 18, y: 756))
        flap.addLine(to: CGPoint(x: 280, y: 756))
        flap.addCurve(to: CGPoint(x: 506, y: 662), control1: CGPoint(x: 408, y: 756),
                      control2: CGPoint(x: 378, y: 662))
        flap.addLine(to: CGPoint(x: 638, y: 662))
        flap.addCurve(to: CGPoint(x: 832, y: 466), control1: CGPoint(x: 795, y: 662),
                      control2: CGPoint(x: 832, y: 637))
        flap.addLine(to: CGPoint(x: 832, y: -8))
        flap.addLine(to: CGPoint(x: -8, y: -8))
        flap.closeSubpath()
        paint(flap, in: c, colors: [0xa5fff1, 0x55d4e7, 0x197acb], rise: 4, blur: 36, alpha: 0.40, rim: 5)
        c.restoreGState()
    }

    private static func drawTile(_ index: Int, _ c: CGContext) {
        let palettes = [[0x46c5ff, 0x1064eb, 0x163fc5], [0xffe86b, 0xff9c18, 0xf25e13],
                        [0xcd9fff, 0x985aff, 0x5728bd], [0xff8587, 0xff3b63, 0xce1254]]
        paint(squircle(width: 256), in: c, colors: palettes[index], rise: 8, blur: 15, alpha: 0.38, rim: 3)
        c.translateBy(x: 128, y: 128)
        c.setFillColor(color(0xffffff))
        c.setStrokeColor(color(0xffffff))
        c.setLineCap(.round)
        switch index {
        case 0: // Paper plane
            c.addLines(between: [CGPoint(x: -92, y: 9), CGPoint(x: 84, y: 83), CGPoint(x: 30, y: -91),
                                 CGPoint(x: -10, y: -23), CGPoint(x: 48, y: 49), CGPoint(x: -28, y: -7)])
            c.closePath()
            c.setLineJoin(.round)
            c.setLineWidth(7)
            c.drawPath(using: .fillStroke)
        case 1: // Sun
            c.fillEllipse(in: CGRect(x: -48, y: -48, width: 96, height: 96))
            c.setLineWidth(15)
            for _ in 0..<8 {
                c.move(to: CGPoint(x: 0, y: 72))
                c.addLine(to: CGPoint(x: 0, y: 90))
                c.strokePath()
                c.rotate(by: .pi / 4)
            }
        case 2: // Pencil
            c.rotate(by: -.pi / 4)
            c.addPath(CGPath(roundedRect: CGRect(x: -27, y: 68, width: 54, height: 28),
                             cornerWidth: 8, cornerHeight: 8, transform: nil))
            c.fillPath()
            c.fill(CGRect(x: -27, y: -49, width: 54, height: 105))
            c.addLines(between: [CGPoint(x: -26, y: -60), CGPoint(x: 26, y: -60), CGPoint(x: 0, y: -100)])
            c.fillPath()
        default: // Music
            c.addLines(between: [CGPoint(x: -43, y: 60), CGPoint(x: 70, y: 84), CGPoint(x: 70, y: 47),
                                 CGPoint(x: -43, y: 23)])
            c.fillPath()
            for p in [CGPoint(x: -43, y: -65), CGPoint(x: 51, y: -45)] {
                c.fill(CGRect(x: p.x, y: p.y, width: 19, height: 125))
                c.fillEllipse(in: CGRect(x: p.x - 43, y: p.y - 25, width: 62, height: 51))
            }
        }
    }
}
