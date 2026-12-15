import AppKit

@main
struct IconTests {
    static func main() throws {
        let output = CommandLine.arguments.dropFirst().first.map { URL(fileURLWithPath: $0, isDirectory: true) }
        if let output { try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true) }
        for side in [16, 32, 48, 64, 128, 256, 512, 1024] {
            let closed = try inspect(side: side, opening: 0, output: output)
            _ = try inspect(side: side, opening: 0.5, output: nil)
            let open = try inspect(side: side, opening: 1, output: output)
            var changed = 0
            for i in stride(from: 0, to: closed.count, by: 4) {
                for c in i..<(i + 4) where abs(Int(closed[c]) - Int(open[c])) > 40 {
                    changed += 1
                    break
                }
            }
            precondition(changed > side * side / 10, "Open and closed icons too similar at \(side) px")
        }
        if let output { try compareSmallIcons(in: output) }
        print("Icon tests passed")
    }

    static func inspect(side: Int, opening: CGFloat, output: URL?) throws -> [UInt8] {
        let icon = AppsDockIcon.image(opening: opening, size: CGFloat(side))
        let label = "\(side) px at \(opening)"
        let bitmap = try raster(icon)
        precondition(bitmap.pixelsWide == side && bitmap.pixelsHigh == side && bitmap.hasAlpha, label)
        if let output, side == 256 {
            let file = opening == 0 ? "ball-closed.png" : "ball-open.png"
            try save(bitmap, to: output.appendingPathComponent(file))
        }

        // Inspect premultiplied sRGB so invisible pixels never contribute stray color.
        let count = side * side
        var rgba = [UInt8](repeating: 0, count: count * 4)
        try rgba.withUnsafeMutableBytes { bytes in
            guard let image = bitmap.cgImage, let context = CGContext(
                data: bytes.baseAddress, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4,
                space: CGColorSpace(name: CGColorSpace.sRGB)!,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
            ) else { throw CocoaError(.fileReadCorruptFile) }
            context.draw(image, in: CGRect(x: 0, y: 0, width: side, height: side))
        }
        var red = 0, white = 0, dark = 0, gold = 0, edgeAlpha = 0
        for y in 0..<side {
            let dy = min(y, side - 1 - y)
            for x in 0..<side {
                let dx = min(x, side - 1 - x)
                let i = (y * side + x) * 4
                let a = Int(rgba[i + 3])
                if max(dx, dy) < side / 10 { precondition(a == 0, "Opaque corner at \(label)") }
                if min(dx, dy) == 0 { edgeAlpha += a }
                guard a >= 220 else { continue }
                let r = Int(rgba[i]), g = Int(rgba[i + 1]), b = Int(rgba[i + 2])
                if r > 145 && r > max(g, b) + 70 { red += 1 }
                if min(r, g, b) > 185 { white += 1 }
                if max(r, g, b) < 110 { dark += 1 }
                if r > 235 && g > 185 && b < 170 { gold += 1 }
            }
        }
        precondition(edgeAlpha < 12 * (4 * side - 4), "Clipped or dirty edge at \(label)")
        precondition(min(red, white, dark) > count / 60, "Missing red, white or ink at \(label)")
        if side >= 64 {
            if opening == 1 { precondition(gold > count / 80, "Missing golden light") }
            if opening == 0 { precondition(gold == 0, "Light visible on closed shell") }
        }
        return rgba
    }

    // Each background shows the closed row above the open row, at actual Dock sizes.
    static func compareSmallIcons(in output: URL) throws {
        let sheet = NSImage(size: CGSize(width: 480, height: 176), flipped: false) { _ in
            for (column, gray) in [CGFloat(0.94), CGFloat(0.11)].enumerated() {
                NSColor(srgbRed: gray, green: gray, blue: gray, alpha: 1).setFill()
                NSRect(x: column * 240, y: 0, width: 240, height: 176).fill()
                var x = CGFloat(column * 240 + 16)
                for size in [CGFloat(16), 32, 48, 64] {
                    for opening in [CGFloat(0), 1] {
                        let icon = AppsDockIcon.image(opening: opening, size: size)
                        icon.draw(at: CGPoint(x: x, y: 132 - opening * 88 - size/2), from: .zero,
                                  operation: .sourceOver, fraction: 1)
                    }
                    x += size + 16
                }
            }
            return true
        }
        try save(raster(sheet), to: output.appendingPathComponent("ball-small.png"))
    }

    static func raster(_ image: NSImage) throws -> NSBitmapImageRep {
        guard let data = image.tiffRepresentation, let bitmap = NSBitmapImageRep(data: data) else {
            throw CocoaError(.fileReadCorruptFile)
        }
        return bitmap
    }

    static func save(_ image: NSBitmapImageRep, to url: URL) throws {
        guard let data = image.representation(using: .png, properties: [:]) else { throw CocoaError(.fileWriteUnknown) }
        try data.write(to: url, options: .atomic)
    }
}
