import AppKit
import ImageIO
import UniformTypeIdentifiers

/// Standalone demonstration of the same vector frames used by the Dock.
@main
enum Preview {
    static func main() throws {
        let file = URL(fileURLWithPath: CommandLine.arguments[1])
        let count = 17
        guard let destination = CGImageDestinationCreateWithURL(file as CFURL,
                UTType.gif.identifier as CFString, count, nil) else { throw CocoaError(.fileWriteUnknown) }
        CGImageDestinationSetProperties(destination,
            [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFLoopCount: 0]] as CFDictionary)
        let area = CGRect(x: 0, y: 0, width: 224, height: 224)
        for i in 0..<count {
            let t = CGFloat(i <= 10 ? Double(i)/10 : Double(count - i)/7)
            let frame = NSImage(size: area.size, flipped: false) { bounds in
                guard let c = NSGraphicsContext.current?.cgContext else { return false }
                // Use a solid backing in the demonstration so the translucent
                // light survives the one-bit transparency of a GIF file.
                c.setFillColor(CGColor(srgbRed: 0.125, green: 0.174, blue: 0.23, alpha: 1))
                c.fill(bounds)
                AppsDockIcon.draw(in: c, rect: bounds, opening: t*t*(3-2*t))
                return true
            }
            guard let cg = frame.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
                throw CocoaError(.fileWriteUnknown)
            }
            let delay: Double = i == 0 || i == 10 ? 1.15 : 0.03
            CGImageDestinationAddImage(destination, cg,
                 [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFDelayTime: delay]] as CFDictionary)
        }
        guard CGImageDestinationFinalize(destination),
              let reader = CGImageSourceCreateWithURL(file as CFURL, nil),
              CGImageSourceGetCount(reader) == count else { throw CocoaError(.fileWriteUnknown) }
        print("Verified", count, "frames")
    }
}
