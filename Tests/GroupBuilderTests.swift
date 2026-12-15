import Foundation

@main
struct GroupBuilderTests {
    static let fm = FileManager.default

    static func main() throws {
        let temp = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? fm.removeItem(at: temp) }
        let source = temp.appendingPathComponent("AppsDock.app")
        let executable = source.appendingPathComponent("Contents/MacOS/AppsDock")
        let icon = source.appendingPathComponent("Contents/Resources/AppsDock.icns")
        let infoFile = source.appendingPathComponent("Contents/Info.plist")
        try fm.createDirectory(at: executable.deletingLastPathComponent(), withIntermediateDirectories: true)
        try fm.createDirectory(at: icon.deletingLastPathComponent(), withIntermediateDirectories: true)
        // This test binary doubles as the self-contained Swift fixture. No app is launched.
        try fm.copyItem(at: URL(fileURLWithPath: CommandLine.arguments[0]), to: executable)
        let original = try Data(contentsOf: executable)
        try Data([105, 99, 110, 115, 0, 0, 0, 8]).write(to: icon)
        try Data("private".utf8).write(to: source.appendingPathComponent("Contents/Resources/extra.txt"))
        var info: [String: String] = ["CFBundleExecutable": "AppsDock", "CFBundlePackageType": "APPL",
                                     "CFBundleIdentifier": "local.appsdock.grid", "CFBundleName": "AppsDock",
                                     "CFBundleVersion": "1", "LSMinimumSystemVersion": "14.0",
                                     "CFBundleIconFile": "AppsDock.icns"]
        let encoder = PropertyListEncoder()
        try encoder.encode(info).write(to: infoFile)
        let title = "工作 & 笔记 (A)"
        let first = temp.appendingPathComponent(title + ".app")
        let result = try GroupBuilder.create(at: first, source: source)
        precondition(result == first)
        let firstID = try verify(first, title: title)
        let second = temp.appendingPathComponent("设计.app")
        _ = try GroupBuilder.create(at: second, source: first)
        let secondID = try verify(second, title: "设计")
        precondition(firstID != secondID)
        let sourceAfter = try Data(contentsOf: executable)
        let infoAfter = try readInfo(source)
        precondition(sourceAfter == original && infoAfter == info)

        try reject(first, source: source)
        let existingID = try verify(first, title: title)
        precondition(existingID == firstID)
        try reject(temp.appendingPathComponent("bad.txt"), source: source)
        try reject(source.appendingPathComponent("Contents/Nested.app"), source: source)
        let badTarget = temp.appendingPathComponent("Rejected.app")
        for id in ["local.appsdock.grid.group.bad", "local.appsdock.grid2", "foreign.test"] {
            info["CFBundleIdentifier"] = id
            try encoder.encode(info).write(to: infoFile)
            try reject(badTarget, source: source)
        }
        info["CFBundleIdentifier"] = "local.appsdock.grid"
        try encoder.encode(info).write(to: infoFile)
        try fm.removeItem(at: icon)
        try fm.createSymbolicLink(at: icon, withDestinationURL: infoFile)
        try reject(badTarget, source: source)
        try fm.removeItem(at: icon)
        try Data("icon".utf8).write(to: icon)
        try Data().write(to: executable)
        try reject(badTarget, source: source)
        let finalFiles = try fm.contentsOfDirectory(atPath: temp.path)
        precondition(Set(finalFiles) == Set([source, first, second].map { $0.lastPathComponent }))
        print("Group builder tests passed")
    }

    static func reject(_ destination: URL, source: URL) throws {
        let before = fm.fileExists(atPath: destination.path)
        do {
            _ = try GroupBuilder.create(at: destination, source: source)
            preconditionFailure("Unexpected creation at \(destination.path)")
        } catch {
            precondition(fm.fileExists(atPath: destination.path) == before)
        }
    }

    static func readInfo(_ app: URL) throws -> [String: String] {
        let data = try Data(contentsOf: app.appendingPathComponent("Contents/Info.plist"))
        return try PropertyListDecoder().decode([String: String].self, from: data)
    }

    static func verify(_ app: URL, title: String) throws -> String {
        let info = try readInfo(app)
        precondition(info["CFBundleName"] == title && info["CFBundleDisplayName"] == title)
        precondition(info["LSMinimumSystemVersion"] == "14.0")
        let prefix = "local.appsdock.grid.group."
        let id = info["CFBundleIdentifier"]!
        precondition(id.hasPrefix(prefix) && UUID(uuidString: String(id.dropFirst(prefix.count))) != nil)
        let resources = try fm.contentsOfDirectory(atPath: app.appendingPathComponent("Contents/Resources").path)
        precondition(resources == ["AppsDock.icns"])
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/codesign")
        process.arguments = ["--verify", "--strict", "-R=identifier \"\(id)\"", app.path]
        try process.run()
        process.waitUntilExit()
        precondition(process.terminationStatus == 0)
        return id
    }
}
