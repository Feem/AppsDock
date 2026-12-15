import AppKit
import Quartz

#if !PANEL_TEST
@main
#endif
final class AppsDock: NSObject, NSApplicationDelegate, NSWindowDelegate {
    static func main() {
        let app = NSApplication.shared
        let delegate = AppsDock()
        app.setActivationPolicy(.regular)
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }

    let panel = ShelfPanel(contentRect: NSRect(x: 0, y: 0, width: 330, height: 344),
                           styleMask: [.borderless], backing: .buffered, defer: false)
    let surface = Surface(frame: .zero)
    let ball = DockBall()
    let appName = Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String ?? "AppsDock"
    let store: CollectionStore
    var state = CollectionState()
    var page = 0
    var history: [(folder: URL, parentPage: Int, children: [URL])] = []
    var items: [URL] { history.last?.children ?? state.paths.map { URL(fileURLWithPath: $0, isDirectory: false) } }
    var pagination: Pagination { Pagination(count: history.last?.children.count ?? state.paths.count, density: state.density, page: page, list: state.list) }
    var anchor = Anchor.current()
    var modal = false
    var preview: ShelfPanel?
    private var didLaunch = false
    private var launchedAt: TimeInterval = 0
    private var pending: [URL] = []

    convenience override init() { self.init(storage: nil) }
    init(storage: URL?) {
        let id = Bundle.main.bundleIdentifier ?? "local.appsdock.grid"
        let folder = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("AppsDock", isDirectory: true)
        store = CollectionStore(file: storage ?? folder.appendingPathComponent(id + ".json"))
        super.init()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        do {
            if let saved = try store.load() { state = saved }
            else if Bundle.main.bundleIdentifier?.hasPrefix("local.appsdock.grid.group.") == true { state.title = appName }
        } catch {
            alert("无法读取分组，已保留原文件", "\(store.file.path)\n\(error.localizedDescription)")
            NSApp.terminate(nil)
            return
        }
        configurePanel()
        installMenu()
        updateIcon()
        launchedAt = ProcessInfo.processInfo.systemUptime
        didLaunch = true
        if !pending.isEmpty { add(pending); pending.removeAll() }
        show()
    }

    func configurePanel() {
        panel.delegate = self
        panel.contentView = surface
        panel.level = .floating
        panel.hidesOnDeactivate = false
        panel.becomesKeyOnlyIfNeeded = false
        panel.isReleasedWhenClosed = false
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.animationBehavior = .utilityWindow
        panel.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary, .transient]
        panel.acceptsMouseMovedEvents = true
        panel.handleKey = { [weak self] in self?.key($0) ?? false }
        surface.onAdd = { [weak self] in self?.add($0) }
        surface.onPage = { [weak self] in self?.turn($0) }
        surface.onMove = { [weak self] from, to in self?.edit { $0.reorder(from: from, to: to) } }
        surface.onOpenWith = { [weak self] urls, app in self?.open(urls, with: app) }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        guard didLaunch, !modal else { return true }
        if panel.isVisible && ProcessInfo.processInfo.systemUptime - launchedAt > 0.12 {
            hide()
        } else if !panel.isVisible { show() }
        return false
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        if didLaunch { add(urls); show() } else { pending += urls }
    }

    func applicationDidResignActive(_ notification: Notification) {
        if !modal { closeShelf() }
    }

    func applicationWillHide(_ notification: Notification) {
        closeShelf()
    }

    func applicationWillTerminate(_ notification: Notification) {
        ball.setOpen(false, animated: false)
    }

    func windowWillClose(_ notification: Notification) {
        if let closing = notification.object as? ShelfPanel, closing === preview {
            preview = nil
            if NSApp.isActive { panel.makeKeyAndOrderFront(nil) }
        }
    }

    func show() {
        anchor = Anchor.current()
        if !history.isEmpty { history.removeAll(); page = 0 }
        render()
        NSApp.activate()
        panel.makeKeyAndOrderFront(nil)
        panel.makeFirstResponder(panel)
        syncBall()
    }

    func hide() {
        closeShelf()
        NSApp.hide(nil)
    }

    private func closeShelf() {
        dismissPreview()
        panel.orderOut(nil)
        syncBall()
    }

    private func syncBall() {
        guard state.symbol == nil else { return }
        ball.setOpen(panel.isVisible, animated: !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)
    }

    func updateIcon() {
        if let symbol = state.symbol {
            ball.detach(from: NSApp.dockTile)
            let icons = state.paths.prefix(4).map { NSWorkspace.shared.icon(forFile: $0) }
            NSApp.applicationIconImage = FolderBadge.image(items: icons, symbol: symbol)
        } else {
            if NSApp.dockTile.contentView !== ball {
                NSApp.applicationIconImage = AppsDockIcon.image()
                ball.attach(to: NSApp.dockTile)
            }
            syncBall()
        }
    }

    func edit(_ change: (inout CollectionState) -> Void) {
        var new = state
        change(&new)
        guard new != state else { return }
        do {
            try store.save(new)
            let redrawIcon = state.symbol != new.symbol || (new.symbol != nil && state.paths.prefix(4) != new.paths.prefix(4))
            state = new
            if redrawIcon { updateIcon() }
            render()
        } catch { alert("未能保存更改", error.localizedDescription) }
    }

    func add(_ urls: [URL]) {
        let inputs = urls.filter { $0.standardizedFileURL != Bundle.main.bundleURL.standardizedFileURL }
        var changed = false
        edit { s in
            guard s.add(inputs) > 0 else { return }
            changed = true
            history.removeAll()
            page = Pagination(count: s.paths.count, density: s.density, page: Int.max, list: s.list).page
        }
        if !changed && !inputs.isEmpty { NSSound.beep() }
    }
    func turn(_ step: Int) {
        let target = page + step
        guard target >= 0, target < pagination.pageCount else { return }
        page = target
        render()
    }
    @objc func back() {
        guard let node = history.popLast() else { return }
        page = node.parentPage
        render()
    }
    func enter(_ url: URL) {
        do {
            let contents = try FileManager.default.contentsOfDirectory(at: url, includingPropertiesForKeys: [.nameKey],
                options: [.skipsHiddenFiles]).sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
            history.append((url, page, contents))
            page = 0
            render()
        } catch { alert("打不开这个文件夹", error.localizedDescription) }
    }

    @objc func launchTile(_ tile: ItemTile) { launch(tile.url) }
    func launch(_ url: URL, finder: Bool = false) {
        let fm = FileManager.default
        var isFolder: ObjCBool = false
        guard fm.fileExists(atPath: url.path, isDirectory: &isFolder) else {
            alert("找不到“\(url.appsDockName)”", "请检查原文件或外接磁盘。也可以右键移除快捷方式，再重新添加。")
            return
        }
        if isFolder.boolValue, !finder, !state.openFoldersInFinder, !NSWorkspace.shared.isFilePackage(atPath: url.path) {
            enter(url)
        } else if NSWorkspace.shared.open(url) { hide() }
        else { alert("无法打开“\(url.appsDockName)”", url.path) }
    }
    func open(_ urls: [URL], with app: URL) {
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = true
        NSWorkspace.shared.open(urls, withApplicationAt: app, configuration: configuration) { [weak self] _, error in
            DispatchQueue.main.async {
                if let error { self?.show(); self?.alert("打开失败", error.localizedDescription) }
                else if self?.panel.isVisible == true { self?.hide() }
            }
        }
    }

    func key(_ event: NSEvent) -> Bool {
        switch event.keyCode {
        case 123: turn(-1)
        case 124: turn(1)
        case 51: back()
        case 53: if history.isEmpty { hide() } else { back() }
        case 49, 36:
            if let tile = surface.tile(at: panel.mouseLocationOutsideOfEventStream) {
                if event.keyCode == 49 { quickLook(tile.url) } else { launch(tile.url) }
            }
        default: return false
        }
        return true
    }
    func dismissPreview() {
        if let old = preview {
            preview = nil
            (old.contentView as? QLPreviewView)?.close()
            old.close()
        }
    }
    func quickLook(_ url: URL) {
        guard FileManager.default.fileExists(atPath: url.path) else { NSSound.beep(); return }
        dismissPreview()
        let rect = CGRect(x: 0, y: 0, width: min(720, anchor.usable.width * 0.75), height: min(560, anchor.usable.height * 0.75))
        let window = ShelfPanel(contentRect: rect, styleMask: [.titled, .closable, .resizable],
                                backing: .buffered, defer: false)
        window.title = url.appsDockName
        window.delegate = self
        window.level = .floating
        window.isReleasedWhenClosed = false
        window.handleKey = { [weak self] event in
            guard [49, 53].contains(event.keyCode) else { return false }
            self?.dismissPreview()
            self?.panel.makeKeyAndOrderFront(nil)
            return true
        }
        guard let view = QLPreviewView(frame: rect, style: .normal) else { return }
        view.autostarts = false
        window.contentView = view
        view.previewItem = url as NSURL
        preview = window
        window.setFrameOrigin(NSPoint(x: anchor.usable.midX - rect.width / 2, y: anchor.usable.midY - rect.height / 2))
        window.makeKeyAndOrderFront(nil)
        window.makeFirstResponder(window)
    }

    func render() {
        let urls = items
        let nested = !history.isEmpty
        let pages = pagination
        page = pages.page
        let side = pages.side
        let cell: CGFloat = side == 2 ? 116 : (side == 3 ? 98 : 88)
        let grid = cell * CGFloat(side)
        let width: CGFloat = state.list && !urls.isEmpty ? 340 : max(306, grid + 32)
        let footer: CGFloat = pages.pageCount > 1 ? 42 : 19
        let contentHeight = state.list ? CGFloat(min(pages.capacity, urls.count)) * 45 : grid
        let height = urls.isEmpty ? (nested ? 198.0 : 264.0) : 61 + contentHeight + footer
        let frame = anchor.frame(for: CGSize(width: width, height: height), gap: state.gap)
        panel.appearance = state.theme == "system" ? nil : NSAppearance(named: state.theme == "dark" ? .darkAqua : .aqua)
        surface.subviews.forEach { $0.removeFromSuperview() }
        panel.setFrame(frame, display: true)
        surface.frame = NSRect(origin: .zero, size: frame.size)
        surface.nested = nested
        let header = TitleLabel(labelWithString: history.last?.folder.appsDockName ?? state.title)
        panel.title = header.stringValue
        header.frame = CGRect(x: 56, y: height - 42, width: width - 112, height: 25)
        header.font = .systemFont(ofSize: 18, weight: .semibold)
        header.alignment = .center
        header.lineBreakMode = .byTruncatingMiddle
        if !nested {
            header.toolTip = "双击重命名"
            header.onRename = { [weak self] in self?.rename() }
        }
        surface.addSubview(header)
        let left = CircleButton(CGRect(x: 16, y: height - 46, width: 32, height: 32),
                                symbol: nested ? "chevron.left" : "plus",
                                help: nested ? "返回上一级" : "添加项目 (⌘O)", target: self,
                                action: nested ? #selector(back) : #selector(choose))
        surface.addSubview(left)
        surface.addSubview(CircleButton(CGRect(x: width - 48, y: height - 46, width: 32, height: 32),
                           symbol: "ellipsis", help: "分组与显示设置", target: self, action: #selector(options(_:))))
        if urls.isEmpty {
            empty(width, nested: nested)
        }
        for index in pages.range {
            let offset = index - pages.range.lowerBound
            let x = (width - grid) / 2 + CGFloat(offset % side) * cell
            let y = footer + CGFloat(side - 1 - offset / side) * cell
            let rect = state.list
                ? CGRect(x: 15, y: height - 61 - CGFloat(offset+1)*45, width: width-30, height: 43)
                : CGRect(x: x + 2, y: y + 2, width: cell - 4, height: cell - 4)
            let tile = ItemTile(frame: rect, url: urls[index], index: index, reorderable: !nested)
            tile.list = state.list
            tile.target = self
            tile.action = #selector(launchTile(_:))
            tile.context = { [weak self] in self?.itemMenu($0) ?? NSMenu() }
            surface.addSubview(tile)
        }
        if pages.pageCount > 1 { pager(width, pages: pages) }
        panel.invalidateShadow()
    }

    private func empty(_ width: CGFloat, nested: Bool) {
        let graphic = NSImageView(frame: CGRect(x: width/2 - 43, y: nested ? 69 : 121, width: 86, height: 86))
        if nested { graphic.image = history.last?.folder.appsDockIcon }
        else if let symbol = state.symbol { graphic.image = FolderBadge.image(items: [], symbol: symbol, size: 128) }
        else { graphic.image = AppsDockIcon.image(opening: 1, size: 128) }
        graphic.imageScaling = .scaleProportionallyUpOrDown
        surface.addSubview(graphic)
        let message = NSTextField(labelWithString: nested ? "文件夹为空" : "从访达拖入应用、文件或文件夹")
        message.textColor = .secondaryLabelColor
        message.alignment = .center
        message.frame = CGRect(x: 10, y: nested ? 36 : 90, width: width - 20, height: 22)
        surface.addSubview(message)
        guard !nested else { return }
        let button = NSButton(title: "添加项目…", target: self, action: #selector(choose))
        button.bezelStyle = .rounded
        button.controlSize = .large
        button.keyEquivalent = "\r"
        button.frame = CGRect(x: width/2 - 62, y: 31, width: 124, height: 40)
        surface.addSubview(button)
    }

    private func pager(_ width: CGFloat, pages: Pagination) {
        let middle = width / 2
        let count = pages.pageCount
        let total = count <= 7 ? CGFloat(count) * 15 : 88
        if count <= 7 {
            for i in 0..<count {
                let dot = NSButton(frame: CGRect(x: middle - total / 2 + CGFloat(i) * 15, y: 15, width: 15, height: 18))
                dot.isBordered = false
                dot.image = NSImage(systemSymbolName: "circle.fill", accessibilityDescription: "第 \(i+1) 页")?
                    .withSymbolConfiguration(.init(pointSize: i == page ? 7 : 6, weight: .regular))
                dot.contentTintColor = i == page ? .labelColor : .tertiaryLabelColor
                dot.imagePosition = .imageOnly
                dot.tag = i
                dot.target = self
                dot.action = #selector(jump(_:))
                surface.addSubview(dot)
            }
        } else {
            let counter = NSTextField(labelWithString: "\(page + 1) / \(count)")
            counter.alignment = .center
            counter.font = .monospacedDigitSystemFont(ofSize: 12, weight: .medium)
            counter.textColor = .secondaryLabelColor
            counter.frame = CGRect(x: middle - total / 2, y: 14, width: total, height: 18)
            surface.addSubview(counter)
        }
        for step in [-1, 1] {
            let x = middle + CGFloat(step) * (total/2 + 25) - 12
            let button = CircleButton(CGRect(x: x, y: 12, width: 24, height: 24),
                symbol: step < 0 ? "chevron.left" : "chevron.right", help: step < 0 ? "上一页" : "下一页",
                target: self, action: #selector(jump(_:)))
            button.tag = page + step
            button.isEnabled = (0..<count).contains(button.tag)
            surface.addSubview(button)
        }
    }
    @objc private func jump(_ sender: NSButton) { turn(sender.tag - page) }
}
