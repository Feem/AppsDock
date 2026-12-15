import Foundation

struct CollectionState: Codable, Equatable {
    var title = "常用"
    var paths: [String] = []
    var density = 0
    var theme = "system"
    var openFoldersInFinder = false
    var gap = 10
    var symbol: String?
    var list = false

    // Keep unavailable paths so a temporarily disconnected volume can return.
    @discardableResult
    mutating func add(_ urls: [URL]) -> Int {
        let previousCount = paths.count
        var seen = Set(paths)
        for url in urls where url.isFileURL {
            let path = url.standardizedFileURL.path
            if path.hasPrefix("/"), seen.insert(path).inserted {
                paths.append(path)
            }
        }
        return paths.count - previousCount
    }

    mutating func reorder(from: Int, to: Int) {
        guard from != to, paths.indices.contains(from), paths.indices.contains(to) else { return }
        let item = paths.remove(at: from)
        paths.insert(item, at: to)
    }

    mutating func remove(at index: Int) {
        guard paths.indices.contains(index) else { return }
        paths.remove(at: index)
    }
}

extension CollectionState {
    // Missing keys inherit defaults. A malformed file should surface an error,
    // especially if the alternative would discard the user's list of items.
    init(from decoder: Decoder) throws {
        self.init()
        let values = try decoder.container(keyedBy: CodingKeys.self)
        if let name = try values.decodeIfPresent(String.self, forKey: .title)?
            .trimmingCharacters(in: .whitespacesAndNewlines), !name.isEmpty {
            title = name
        }
        let storedPaths = try values.decodeIfPresent([String].self, forKey: .paths) ?? []
        add(storedPaths.compactMap { path in
            guard path.hasPrefix("/"), !path.utf8.contains(0) else { return nil }
            return URL(fileURLWithPath: path, isDirectory: false)
        })
        if let size = try values.decodeIfPresent(Int.self, forKey: .density), (2...4).contains(size) {
            density = size
        }
        if let mode = try values.decodeIfPresent(String.self, forKey: .theme),
           ["system", "light", "dark"].contains(mode) {
            theme = mode
        }
        openFoldersInFinder = try values.decodeIfPresent(Bool.self, forKey: .openFoldersInFinder)
            ?? openFoldersInFinder
        if let offset = try values.decodeIfPresent(Int.self, forKey: .gap) {
            gap = min(200, max(0, offset))
        }
        list = try values.decodeIfPresent(Bool.self, forKey: .list) ?? false
        if let icon = try values.decodeIfPresent(String.self, forKey: .symbol), !icon.isEmpty {
            symbol = icon
        }
    }
}

struct CollectionStore {
    let file: URL

    func load() throws -> CollectionState? {
        do {
            return try JSONDecoder().decode(CollectionState.self, from: Data(contentsOf: file))
        } catch CocoaError.fileReadNoSuchFile {
            return nil
        }
    }

    func save(_ state: CollectionState) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        let data = try encoder.encode(state)
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(),
                                                withIntermediateDirectories: true)
        try data.write(to: file, options: .atomic)
    }
}

struct Pagination {
    let side: Int
    let page: Int
    let pageCount: Int
    let range: Range<Int>

    let capacity: Int

    init(count: Int, density: Int, page: Int, list: Bool = false) {
        let total = max(0, count)
        if (2...4).contains(density) {
            side = density
        } else {
            switch total {
            case 1...4: side = 2
            case 10...: side = 4
            default: side = 3
            }
        }
        capacity = list ? 8 : side * side
        pageCount = total == 0 ? 1 : 1 + (total - 1) / capacity
        self.page = min(max(0, page), pageCount - 1)
        let start = self.page * capacity
        range = start..<(start + min(total - start, capacity))
    }
}
