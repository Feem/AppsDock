import Darwin
import Foundation

enum GroupBuilder {
    private static let baseID = "local.appsdock.grid"

    private enum Failure: LocalizedError {
        case invalidSource, invalidLocation, alreadyExists, signing(String)

        var errorDescription: String? {
            switch self {
            case .invalidSource: return "AppsDock 应用包不完整，无法创建分组。"
            case .invalidLocation: return "请在 AppsDock 应用包之外选择一个以 .app 结尾的文件名。"
            case .alreadyExists: return "该位置已有同名项目。请换一个名称或保存位置。"
            case .signing(let reason): return "分组签名或验证失败。\n\(reason)"
            }
        }
    }

    static func create(at destination: URL, source: URL = Bundle.main.bundleURL) throws -> URL {
        let fm = FileManager.default
        let name = destination.deletingPathExtension().lastPathComponent
        guard destination.isFileURL, destination.pathExtension.lowercased() == "app",
              !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw Failure.invalidLocation
        }
        guard source.isFileURL else { throw Failure.invalidSource }
        let root = source.resolvingSymlinksInPath()
        let parent = destination.deletingLastPathComponent().resolvingSymlinksInPath()
        var relationship: FileManager.URLRelationship = .other
        try fm.getRelationship(&relationship, ofDirectoryAt: root, toItemAt: parent)
        guard relationship == .other else { throw Failure.invalidLocation }
        let target = parent.appendingPathComponent(destination.lastPathComponent, isDirectory: false)
        guard !fm.fileExists(atPath: target.path) else { throw Failure.alreadyExists }

        let contents = root.appendingPathComponent("Contents", isDirectory: true)
        let executable = "MacOS/AppsDock"
        let icon = "Resources/AppsDock.icns"
        for path in ["Contents", "Contents/MacOS", "Contents/Resources"] {
            let url = root.appendingPathComponent(path, isDirectory: true)
            guard try url.resourceValues(forKeys: [.fileResourceTypeKey]).fileResourceType == .directory
            else { throw Failure.invalidSource }
        }
        for path in ["Info.plist", executable, icon] {
            let url = contents.appendingPathComponent(path, isDirectory: false)
            guard try url.resourceValues(forKeys: [.fileResourceTypeKey]).fileResourceType == .regular
            else { throw Failure.invalidSource }
        }
        let data = try Data(contentsOf: contents.appendingPathComponent("Info.plist"))
        guard var info = try PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
              info["CFBundleExecutable"] as? String == "AppsDock",
              let id = info["CFBundleIdentifier"] as? String, isAppsDock(id) else {
            throw Failure.invalidSource
        }
        let uuid = UUID().uuidString
        let newID = baseID + ".group." + uuid
        info["CFBundleIdentifier"] = newID
        info["CFBundleName"] = name
        info["CFBundleDisplayName"] = name

        // Sign a private, same-volume copy. Never sign the source or an existing destination.
        let temporary = parent.appendingPathComponent(".AppsDock-" + uuid, isDirectory: true)
        try fm.createDirectory(at: temporary, withIntermediateDirectories: false,
                               attributes: [.posixPermissions: 0o700])
        defer { try? fm.removeItem(at: temporary) }
        let app = temporary.appendingPathComponent("AppsDock.app", isDirectory: true)
        let output = app.appendingPathComponent("Contents", isDirectory: true)
        for path in [executable, icon] {
            let copy = output.appendingPathComponent(path, isDirectory: false)
            try fm.createDirectory(at: copy.deletingLastPathComponent(), withIntermediateDirectories: true)
            try fm.copyItem(at: contents.appendingPathComponent(path), to: copy)
        }
        let plist = try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0)
        try plist.write(to: output.appendingPathComponent("Info.plist"))
        // codesign can sign even an empty file as a generic resource.
        guard fm.isExecutableFile(atPath: output.appendingPathComponent(executable).path),
              Bundle(url: app)?.executableArchitectures?.isEmpty == false else {
            throw Failure.invalidSource
        }
        try codesign(["--force", "--sign", "-", "--timestamp=none", app.path])
        try codesign(["--verify", "--strict", "-R=identifier \"\(newID)\"", app.path])

        // Another process might create the requested name while we are signing.
        guard renamex_np(app.path, target.path, UInt32(RENAME_EXCL)) == 0 else {
            let code = errno
            if code == EEXIST { throw Failure.alreadyExists }
            throw POSIXError(POSIXErrorCode(rawValue: code) ?? .EIO)
        }
        return destination
    }

    private static func isAppsDock(_ id: String) -> Bool {
        if id == baseID { return true }
        let prefix = baseID + ".group."
        return id.hasPrefix(prefix) && UUID(uuidString: String(id.dropFirst(prefix.count))) != nil
    }

    private static func codesign(_ arguments: [String]) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/codesign")
        process.arguments = arguments
        let errors = Pipe()
        process.standardError = errors
        try process.run()
        let detail = errors.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else {
            throw Failure.signing(String(decoding: detail, as: UTF8.self))
        }
    }
}
