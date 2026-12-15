import AppKit

@main
struct PanelTests {
    static func main() throws {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let host = AppsDock(storage: dir.appendingPathComponent("test.json"))
        host.configurePanel()
        host.installMenu()
        host.render()
        precondition(host.surface.tiles.isEmpty)
        precondition(host.surface.subviews.compactMap { $0 as? NSButton }.contains { $0.action == #selector(AppsDock.choose) })
        let actions = host.surface.subviews.compactMap { $0 as? NSButton }.filter { !$0.title.isEmpty }
        precondition(actions.map(\.title) == ["添加项目…"])
        try snapshot(host, name: "empty")
        let appDir = URL(fileURLWithPath: "/System/Applications", isDirectory: true)
        let apps = ["Calendar", "Notes", "Music", "Maps", "Messages", "Calculator", "Photos", "Books", "Mail", "Clock"]
            .map { appDir.appendingPathComponent($0 + ".app") }
        host.state.density = 3
        host.add(apps)
        precondition(host.page == 1 && host.surface.tiles.count == 1)
        host.turn(-1)
        precondition(host.surface.tiles.count == 9 && host.pagination.pageCount == 2)
        precondition(host.surface.tiles.map(\.url.path) == apps.prefix(9).map(\.path))
        precondition(host.surface.tile(at: NSPoint(x: 61, y: 278))?.index == 0)
        try snapshot(host, name: "grid")
        host.turn(1)
        precondition(host.surface.tiles.count == 1 && host.surface.tiles[0].index == 9)
        host.turn(-1)
        host.surface.onMove?(0, 2)
        precondition(host.state.paths[2] == apps[0].path)
        host.edit { $0.list = true; $0.theme = "dark" }
        precondition(host.surface.tiles.count == 8 && host.surface.tiles.allSatisfy(\.list))
        try snapshot(host, name: "list")
        host.enter(dir)
        precondition(host.history.count == 1 && host.surface.nested)
        host.back()
        precondition(!host.surface.nested && host.page == 0)
        host.add(apps + [dir])
        precondition(host.state.paths.count == 11 && host.state.title == "常用" && host.state.list)
        let before = try host.store.load()
        precondition(before == host.state)
        for orientation in ["bottom", "left", "right"] {
            for x in [-1440.0, -750, -2] {
                let point = CGPoint(x: x, y: 10)
                let frame = CGRect(x: -1440, y: 0, width: 1440, height: 900)
                let a = Anchor(screen: frame, usable: frame, point: point, orientation: orientation, tileSize: 60)
                let result = a.frame(for: host.panel.frame.size, gap: 15)
                precondition(frame.contains(result))
                if orientation == "bottom" { precondition(result.minY >= 72) }
                if orientation == "left" && x == -1440 { precondition(result.minX >= -1368) }
                if orientation == "right" && x == -2 { precondition(result.maxX <= -72) }
            }
        }
        verifyBall(host)
        print("Panel smoke tests passed")
    }

    static func verifyBall(_ host: AppsDock) {
        func run(_ length: Double) {
            RunLoop.main.run(until: Date().addingTimeInterval(length))
        }
        let ball = host.ball
        precondition(host.surface.maskImage?.capInsets.top == 27)
        host.updateIcon()
        precondition(NSApp.dockTile.contentView === ball && ball.opening == 0)
        host.show()
        run(0.4)
        precondition(host.panel.isVisible && ball.opening == 1)
        host.edit { $0.symbol = FolderBadge.thumbnails }
        precondition(NSApp.dockTile.contentView !== ball)
        host.edit { $0.symbol = nil }
        run(0.4)
        precondition(NSApp.dockTile.contentView === ball && ball.opening == 1)
        host.applicationDidResignActive(Notification(name: NSApplication.didResignActiveNotification))
        run(0.35)
        precondition(!host.panel.isVisible && ball.opening == 0)
        ball.setOpen(true)
        run(0.10)
        let midway = ball.opening
        precondition(midway > 0 && midway < 1)
        ball.setOpen(false)
        precondition(ball.opening == midway)
        run(0.33)
        precondition(ball.opening == 0)
        ball.setOpen(true, animated: false)
        precondition(ball.opening == 1)
        host.applicationWillTerminate(Notification(name: NSApplication.willTerminateNotification))
        precondition(ball.opening == 0)
        ball.detach(from: NSApp.dockTile)
        print("Dock tile, activation, deactivation, reversal and reduced motion passed")
    }

    static func snapshot(_ host: AppsDock, name: String) throws {
        guard CommandLine.arguments.count == 2 else { return }
        let surface = host.surface
        surface.layoutSubtreeIfNeeded()
        host.panel.displayIfNeeded()
        guard let bitmap = surface.bitmapImageRepForCachingDisplay(in: surface.bounds) else {
            throw CocoaError(.fileWriteUnknown)
        }
        surface.cacheDisplay(in: surface.bounds, to: bitmap)
        let folder = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
        try bitmap.representation(using: .png, properties: [:])!.write(to: folder.appendingPathComponent(name+".png"))
    }
}
