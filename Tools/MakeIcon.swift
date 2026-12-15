import AppKit

@main
enum MakeIcon {
    // Each ICNS chunk carries a four-character code and its own big-endian length.
    private static func chunk(_ code: String, _ payload: Data) -> Data {
        var length = UInt32(payload.count + 8).bigEndian
        return Data(code.utf8) + withUnsafeBytes(of: &length) { Data($0) } + payload
    }

    static func main() throws {
        guard CommandLine.arguments.count == 2 else {
            throw CocoaError(.fileWriteInvalidFileName)
        }
        let output = URL(fileURLWithPath: CommandLine.arguments[1])
        let bundle = output.pathExtension == "icns"
        if !bundle {
            try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        }
        var payload = Data()
        let formats = [(16, "ic04", "ic11"), (32, "ic05", "ic12"), (128, "ic07", "ic13"),
                       (256, "ic08", "ic14"), (512, "ic09", "ic10")]
        for (points, standard, retina) in formats {
            for scale in 1...2 {
                let icon = AppsDockIcon.image(size: CGFloat(points * scale))
                guard let raster = icon.tiffRepresentation, let bitmap = NSBitmapImageRep(data: raster),
                      bitmap.pixelsWide == points * scale, bitmap.pixelsHigh == points * scale,
                      let data = bitmap.representation(using: .png, properties: [:]) else {
                    throw CocoaError(.fileWriteUnknown)
                }
                if bundle {
                    payload.append(chunk(scale == 2 ? retina : standard, data))
                } else {
                    let name = "icon_\(points)x\(points)" + (scale == 2 ? "@2x" : "") + ".png"
                    try data.write(to: output.appendingPathComponent(name))
                }
            }
        }
        if bundle {
            try chunk("icns", payload).write(to: output, options: .atomic)
        }
    }
}
