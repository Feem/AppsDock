import AppKit
import UniformTypeIdentifiers

extension AppsDock {
    @discardableResult
    func command(_ menu: NSMenu, _ title: String, _ action: Selector,
                 key: String = "", data: Any? = nil, icon: String? = nil, checked: Bool = false) -> NSMenuItem {
        let item = menu.addItem(withTitle: title, action: action, keyEquivalent: key)
        item.target = self
        item.representedObject = data
        if let icon { item.image = NSImage(systemSymbolName: icon, accessibilityDescription: nil) }
        if checked { item.state = .on }
        return item
    }

    func submenu(_ parent: NSMenu, _ title: String, _ icon: String? = nil) -> NSMenu {
        let item = parent.addItem(withTitle: title, action: nil, keyEquivalent: "")
        if let icon { item.image = NSImage(systemSymbolName: icon, accessibilityDescription: nil) }
        let menu = NSMenu(title: title)
        item.submenu = menu
        return menu
    }
    func installMenu() {
        let root = NSMenu()
        let app = submenu(root, appName)
        command(app, "显示分组", #selector(present), key: "1")
        command(app, "新建独立分组…", #selector(create), key: "n")
        command(app, "添加项目…", #selector(choose), key: "o")
        command(app, "重命名分组…", #selector(rename), key: "r")
        app.addItem(.separator())
        command(app, "关闭面板", #selector(closePanel), key: "w")
        command(app, "退出 \(appName)", #selector(quit), key: "q")
        let editing = submenu(root, "编辑")
        for (title, action, key) in [("撤销", "undo:", "z"), ("剪切", "cut:", "x"), ("复制", "copy:", "c"),
                                     ("粘贴", "paste:", "v"), ("全选", "selectAll:", "a")] {
            editing.addItem(withTitle: title, action: NSSelectorFromString(action), keyEquivalent: key)
        }
        NSApp.mainMenu = root
    }
    func applicationDockMenu(_ sender: NSApplication) -> NSMenu? {
        let menu = NSMenu()
        command(menu, "显示“\(state.title)”", #selector(present))
        command(menu, "添加项目…", #selector(choose))
        command(menu, "新建独立分组…", #selector(create))
        if !state.paths.isEmpty {
            menu.addItem(.separator())
            for path in state.paths.prefix(12) {
                let url = URL(fileURLWithPath: path)
                let item = command(menu, url.appsDockName, #selector(openItem(_:)), data: url)
                item.image = url.appsDockIcon.copy() as? NSImage
                item.image?.size = NSSize(width: 16, height: 16)
            }
        }
        return menu
    }
    func itemMenu(_ tile: ItemTile) -> NSMenu {
        let menu = NSMenu()
        command(menu, "打开", #selector(openItem(_:)), data: tile.url, icon: "arrow.up.forward.app")
        command(menu, "快速查看", #selector(previewItem(_:)), data: tile.url, icon: "eye")
        command(menu, "在访达中显示", #selector(revealItem(_:)), data: tile.url, icon: "magnifyingglass")
        if history.isEmpty {
            menu.addItem(.separator())
            let pages = pagination
            if pages.pageCount > 1 {
                let capacity = pages.capacity
                if pages.page > 0 {
                    command(menu, "移到上一页", #selector(moveItem(_:)), data: [tile.index, tile.index - capacity])
                }
                if pages.page + 1 < pages.pageCount {
                    command(menu, "移到下一页", #selector(moveItem(_:)), data: [tile.index, min(tile.index + capacity, state.paths.count - 1)])
                }
            }
            command(menu, "从分组移除", #selector(remove(_:)), data: tile.index, icon: "minus.circle")
        }
        return menu
    }
    @objc func openItem(_ sender: NSMenuItem) {
        if let url = sender.representedObject as? URL {
            if !panel.isVisible { show() }
            launch(url)
        }
    }
    @objc func revealItem(_ sender: NSMenuItem) {
        if let url = sender.representedObject as? URL {
            hide()
            NSWorkspace.shared.activateFileViewerSelecting([url])
        }
    }
    @objc func previewItem(_ sender: NSMenuItem) {
        if let url = sender.representedObject as? URL { quickLook(url) }
    }
    @objc func remove(_ sender: NSMenuItem) {
        if let index = sender.representedObject as? Int { edit { $0.remove(at: index) } }
    }
    @objc func moveItem(_ sender: NSMenuItem) {
        if let pair = sender.representedObject as? [Int], pair.count == 2 {
            page = pair[1] / pagination.capacity
            edit { $0.reorder(from: pair[0], to: pair[1]) }
        }
    }
    @objc func present() { show() }
    @objc func closePanel() { hide() }
    @objc func quit() { NSApp.terminate(nil) }
    @objc func options(_ button: NSButton) {
        let menu = NSMenu()
        command(menu, "添加项目…", #selector(choose), key: "o", icon: "plus")
        command(menu, "重命名分组…", #selector(rename), key: "r", icon: "pencil")
        command(menu, "新建独立分组…", #selector(create), key: "n", icon: "square.stack.3d.up")
        if let current = history.last?.folder {
            command(menu, "在访达中显示当前文件夹", #selector(revealItem(_:)), data: current, icon: "folder")
        }
        menu.addItem(.separator())
        let grid = submenu(menu, "布局", "square.grid.3x3")
        command(grid, "列表", #selector(density(_:)), data: -1, checked: state.list)
        grid.addItem(.separator())
        for side in [0, 2, 3, 4] {
            command(grid, side == 0 ? "自动" : "\(side) × \(side)", #selector(density(_:)), data: side, checked: !state.list && state.density == side)
        }
        let theme = submenu(menu, "外观", "circle.lefthalf.filled")
        for (label, mode) in [("跟随系统", "system"), ("浅色", "light"), ("深色", "dark")] {
            command(theme, label, #selector(changeTheme(_:)), data: mode, checked: state.theme == mode)
        }
        let iconMenu = submenu(menu, "程序坞图标", "square.on.square")
        command(iconMenu, "精灵球（随面板开合）", #selector(icon(_:)), checked: state.symbol == nil)
        command(iconMenu, "项目缩略图", #selector(icon(_:)), data: FolderBadge.thumbnails, checked: state.symbol == FolderBadge.thumbnails)
        iconMenu.addItem(.separator())
        for (label, value) in [("工作", "briefcase.fill"), ("开发", "terminal.fill"), ("收藏", "star.fill"),
                               ("游戏", "gamecontroller.fill"), ("阅读", "book.fill"), ("音乐", "music.note"),
                               ("照片", "photo.fill"), ("个人", "person.fill")] {
            command(iconMenu, label, #selector(icon(_:)), data: value, icon: value, checked: state.symbol == value)
        }
        let offset = submenu(menu, "与程序坞的间距", "arrow.up.and.down")
        for gap in [0, 10, 20, 40, 64] {
            command(offset, "\(gap) 点", #selector(spacing(_:)), data: gap, checked: state.gap == gap)
        }
        command(menu, "在访达中打开子文件夹", #selector(toggleFinder), checked: state.openFoldersInFinder)
        menu.addItem(.separator())
        command(menu, "使用提示", #selector(tips), icon: "questionmark.circle")
        command(menu, "退出 \(appName)", #selector(quit), key: "q", icon: "power")
        menu.popUp(positioning: nil, at: CGPoint(x: button.bounds.maxX, y: button.bounds.minY), in: button)
    }
    @objc func density(_ item: NSMenuItem) {
        guard let side = item.representedObject as? Int else { return }
        let start = pagination.range.lowerBound, total = items.count
        let capacity = Pagination(count: total, density: side, page: 0, list: side == -1).capacity
        page = start / capacity
        edit {
            $0.list = side == -1
            if side >= 0 { $0.density = side }
        }
    }
    @objc func changeTheme(_ item: NSMenuItem) {
        if let value = item.representedObject as? String { edit { $0.theme = value } }
    }
    @objc func icon(_ item: NSMenuItem) { edit { $0.symbol = item.representedObject as? String } }
    @objc func spacing(_ item: NSMenuItem) {
        if let gap = item.representedObject as? Int { edit { $0.gap = gap } }
    }
    @objc func toggleFinder() { edit { $0.openFoldersInFinder.toggle() } }

    func dialog<T>(_ body: () -> T) -> T {
        let previous = modal
        modal = true
        let level = panel.level
        panel.level = .normal
        NSApp.activate()
        defer {
            modal = previous
            panel.level = level
            if !previous && panel.isVisible { panel.makeKeyAndOrderFront(nil); panel.makeFirstResponder(panel) }
        }
        return body()
    }
    func alert(_ title: String, _ detail: String) {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = detail
        alert.addButton(withTitle: "好")
        _ = dialog { alert.runModal() }
    }
    @objc func tips() {
        alert("AppsDock", """
        拖入应用、文件或文件夹，或点左上角的加号。拖动图标可排序，右键移除只会删除快捷方式。

        把文件拖到应用图标上，用该应用打开。指向项目按空格可预览，用左右方向键或触控板翻页。

        双击标题可改名。新建独立分组会生成另一个应用，右键它的程序坞图标，选择“选项 → 在程序坞中保留”即可固定。
        """)
    }
    @objc func choose() {
        let picker = NSOpenPanel()
        picker.title = "添加到“\(state.title)”"
        picker.prompt = "添加"
        picker.directoryURL = URL(fileURLWithPath: "/Applications", isDirectory: true)
        picker.canChooseDirectories = true
        picker.canChooseFiles = true
        picker.treatsFilePackagesAsDirectories = false
        picker.allowsMultipleSelection = true
        if dialog({ picker.runModal() }) == .OK {
            add(picker.urls)
            if !panel.isVisible { show() }
        }
    }
    @objc func rename() {
        let alert = NSAlert()
        alert.messageText = "重命名分组"
        alert.informativeText = "更改面板标题。程序坞显示应用的名称。"
        let field = NSTextField(string: state.title)
        field.frame = NSRect(x: 0, y: 0, width: 270, height: 26)
        alert.accessoryView = field
        alert.window.initialFirstResponder = field
        alert.addButton(withTitle: "保存")
        alert.addButton(withTitle: "取消")
        guard dialog({ alert.runModal() }) == .alertFirstButtonReturn else { return }
        let text = field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        if !text.isEmpty { edit { $0.title = text } }
    }
    @objc func create() {
        let save = NSSavePanel()
        save.title = "新建独立分组"
        save.message = "保存为独立的 AppsDock 应用，每个分组都有自己的程序坞图标和项目。"
        save.allowedContentTypes = [.applicationBundle]
        save.nameFieldStringValue = "新分组.app"
        save.canCreateDirectories = true
        save.directoryURL = Bundle.main.bundleURL.deletingLastPathComponent()
        guard dialog({ save.runModal() }) == .OK, let target = save.url else { return }
        do {
            let result = try GroupBuilder.create(at: target)
            NSWorkspace.shared.openApplication(at: result, configuration: NSWorkspace.OpenConfiguration()) { [weak self] _, error in
                if let error { DispatchQueue.main.async { self?.alert("已保存分组，打开失败", error.localizedDescription) } }
            }
        } catch { alert("未能创建独立分组", error.localizedDescription) }
    }
}
