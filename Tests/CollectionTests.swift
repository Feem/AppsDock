import Foundation

@main
struct CollectionTests {
    static func main() throws {
        testItems()
        testPagination()
        try testPersistence()
        print("Collection tests passed")
    }

    static func testItems() {
        var state = CollectionState()
        let a = URL(fileURLWithPath: "/Applications/A.app")
        let b = URL(fileURLWithPath: "/Volumes/External/B.txt")
        let c = URL(fileURLWithPath: "/Volumes/External/工作 文档")
        let equivalent = URL(fileURLWithPath: "/Applications/./A.app/")
        let web = URL(string: "https://example.com")!
        precondition(state.add([a, web, b, a, equivalent, c]) == 3)
        precondition(state.add([b, c]) == 0)
        precondition(state.paths == [a.path, b.path, c.path])
        state.reorder(from: 0, to: 2)
        precondition(state.paths == [b.path, c.path, a.path])
        state.reorder(from: 2, to: 0)
        state.reorder(from: -1, to: 0)
        state.reorder(from: 0, to: 3)
        state.remove(at: 3)
        state.remove(at: -1)
        state.remove(at: 1)
        precondition(state.paths == [a.path, c.path])
    }

    static func testPagination() {
        for (count, side) in [(0, 3), (1, 2), (4, 2), (5, 3), (9, 3), (10, 4), (17, 4)] {
            precondition(Pagination(count: count, density: 0, page: 0).side == side)
        }
        for count in 0...100 {
            for density in [-1, 0, 2, 3, 4, 5] {
                let last = Pagination(count: count, density: density, page: .max)
                precondition(last.pageCount >= 1 && last.page == last.pageCount - 1)
                precondition(Pagination(count: count, density: density, page: -1).page == 0)
                var next = 0
                for i in 0..<last.pageCount {
                    let p = Pagination(count: count, density: density, page: i)
                    if (2...4).contains(density) { precondition(p.side == density) }
                    precondition(p.range.lowerBound == next)
                    precondition(p.range.count <= p.side * p.side)
                    if i != last.page { precondition(p.range.count == p.side * p.side) }
                    next = p.range.upperBound
                }
                precondition(next == count)
            }
        }
        precondition(Pagination(count: -1, density: 3, page: 5).range == 0..<0)
        precondition(Pagination(count: .max, density: 3, page: .max).range.upperBound == .max)
    }

    static func testPersistence() throws {
        let fm = FileManager.default
        let folder = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? fm.removeItem(at: folder) }
        let file = folder.appendingPathComponent("groups/one.json")
        let store = CollectionStore(file: file)
        let first = try store.load()
        precondition(first == nil)
        var state = CollectionState(title: "工具", paths: ["/Volumes/Unplugged/文档.txt"],
                                    density: 2, theme: "dark", openFoldersInFinder: true,
                                    gap: 16, symbol: "hammer")
        try store.save(state)
        let saved = try store.load()
        precondition(saved == state)
        state.title = "工作"
        try store.save(state)
        let updated = try store.load()
        precondition(updated == state)
        let old = #"{"paths":["/A","/B","/A","relative"],"unknown":true,"density":8,"theme":"other"}"#
        try Data(old.utf8).write(to: file)
        let migrated = try store.load()
        precondition(migrated == CollectionState(paths: ["/A", "/B"]))
        let malformed = Data(#"{"paths":42}"#.utf8)
        try malformed.write(to: file)
        do {
            _ = try store.load()
            preconditionFailure("Invalid JSON schema accepted")
        } catch is DecodingError {
            let original = try Data(contentsOf: file)
            precondition(original == malformed)
        }
    }
}
