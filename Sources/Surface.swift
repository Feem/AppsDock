import AppKit

/// Anchor to the pointer on the screen that received the Dock click. The
/// visible frame excludes the menu bar and (when visible) the Dock.
struct Anchor {
    let screen: CGRect
    let usable: CGRect
    let point: CGPoint
    let orientation: String
    let tileSize: CGFloat

    static func current() -> Anchor {
        let mouse = NSEvent.mouseLocation
        let display = NSScreen.screens.first { $0.frame.contains(mouse) } ?? NSScreen.main
        let area = display?.frame ?? CGRect(x: 0, y: 0, width: 1280, height: 800)
        let dock = UserDefaults.standard.persistentDomain(forName: "com.apple.dock")
        return Anchor(screen: area, usable: display?.visibleFrame ?? area, point: mouse,
                      orientation: dock?["orientation"] as? String ?? "bottom",
                      tileSize: (dock?["tilesize"] as? NSNumber)?.doubleValue ?? 48)
    }

    func frame(for size: CGSize, gap: Int) -> CGRect {
        let offset = CGFloat(gap)
        let x = point.x, y = point.y
        let dx = min(160, max(40, tileSize + 12))
        let lowerEdge = max(usable.minY, screen.minY + (usable.minY - screen.minY < 5 ? dx : 0))
        let leftEdge = max(usable.minX, screen.minX + (usable.minX - screen.minX < 5 ? dx : 0))
        let rightEdge = min(usable.maxX, screen.maxX - (screen.maxX - usable.maxX < 5 ? dx : 0))
        var origin = CGPoint(x: usable.midX - size.width / 2, y: usable.midY - size.height / 2)
        if orientation == "left", x < leftEdge + 42 {
            origin = CGPoint(x: leftEdge + offset, y: y - size.height / 2)
        } else if orientation == "right", x > rightEdge - 42 {
            origin = CGPoint(x: rightEdge - offset - size.width, y: y - size.height / 2)
        } else if orientation == "bottom", y < lowerEdge + 42 {
            origin = CGPoint(x: x - size.width / 2, y: lowerEdge + offset)
        }
        origin.x = max(usable.minX + 6, min(usable.maxX - size.width - 6, origin.x)).rounded()
        origin.y = max(usable.minY + 6, min(usable.maxY - size.height - 6, origin.y)).rounded()
        return CGRect(origin: origin, size: size)
    }
}

final class ShelfPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
    var handleKey: ((NSEvent) -> Bool)?
    override func keyDown(with event: NSEvent) {
        if handleKey?(event) != true { super.keyDown(with: event) }
    }
}

final class TitleLabel: NSTextField {
    var onRename: (() -> Void)?
    override func mouseDown(with event: NSEvent) {
        if event.clickCount == 2 { onRename?() }
    }
}

final class CircleButton: NSButton {
    var over = false { didSet { needsDisplay = true } }
    init(_ frame: NSRect, symbol: String, help: String, target: AnyObject, action: Selector) {
        super.init(frame: frame)
        self.target = target
        self.action = action
        toolTip = help
        setAccessibilityLabel(help)
        isBordered = false
        focusRingType = .none
        title = ""
        image = NSImage(systemSymbolName: symbol, accessibilityDescription: help)?
            .withSymbolConfiguration(.init(pointSize: 14, weight: .semibold))
        imagePosition = .imageOnly
        contentTintColor = .labelColor
        addTrackingArea(NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeInActiveApp],
                                      owner: self, userInfo: nil))
    }
    required init?(coder: NSCoder) { fatalError() }
    override func draw(_ dirtyRect: NSRect) {
        NSColor.labelColor.withAlphaComponent(isHighlighted ? 0.17 : (over ? 0.11 : 0.055)).setFill()
        NSBezierPath(ovalIn: bounds.insetBy(dx: 1, dy: 1)).fill()
        super.draw(dirtyRect)
    }
    override func mouseEntered(with event: NSEvent) { over = true }
    override func mouseExited(with event: NSEvent) { over = false }
}

extension URL {
    var isApp: Bool { pathExtension.lowercased() == "app" && NSWorkspace.shared.isFilePackage(atPath: path) }
    var appsDockName: String {
        let display = FileManager.default.displayName(atPath: path)
        return display.lowercased().hasSuffix(".app") ? String(display.dropLast(4)) : display
    }
    var appsDockIcon: NSImage { NSWorkspace.shared.icon(forFile: path) }
}

final class ItemTile: NSButton, NSDraggingSource {
    static let reorderType = NSPasteboard.PasteboardType("local.appsdock.grid.position")
    let url: URL
    let index: Int
    let reorderable: Bool
    let missing: Bool
    private var start: CGPoint?
    private var hovering = false { didSet { needsDisplay = true } }
    var isDropTarget = false { didSet { needsDisplay = true } }
    var context: ((ItemTile) -> NSMenu)?
    var list = false
    var iconBox: CGRect {
        if list { return CGRect(x: 8, y: 4, width: 35, height: 35) }
        let side = min(bounds.width - 18, bounds.height - 27) + (isDropTarget || hovering ? 5 : 0)
        return CGRect(x: (bounds.width - side) / 2, y: 22 + (bounds.height - 22 - side) / 2,
                      width: side, height: side).integral
    }

    init(frame: CGRect, url: URL, index: Int, reorderable: Bool) {
        self.url = url
        self.index = index
        self.reorderable = reorderable
        missing = !FileManager.default.fileExists(atPath: url.path)
        super.init(frame: frame)
        title = url.appsDockName
        image = url.appsDockIcon
        isBordered = false
        toolTip = missing ? "找不到原项目，右键可移除快捷方式\n\(url.path)" : url.path
        setAccessibilityLabel(title)
        focusRingType = .none
        addTrackingArea(NSTrackingArea(rect: bounds, options: [.activeInActiveApp, .mouseEnteredAndExited],
                                      owner: self, userInfo: nil))
    }
    required init?(coder: NSCoder) { fatalError() }
    override var isFlipped: Bool { false }
    override func mouseEntered(with event: NSEvent) { hovering = true }
    override func mouseExited(with event: NSEvent) { hovering = false }
    override func menu(for event: NSEvent) -> NSMenu? { context?(self) }
    override func draw(_ dirtyRect: NSRect) {
        if hovering || isDropTarget || isHighlighted {
            let tint: NSColor = isDropTarget ? .controlAccentColor : .labelColor
            tint.withAlphaComponent(isDropTarget ? 0.2 : (isHighlighted ? 0.13 : 0.07)).setFill()
            NSBezierPath(roundedRect: bounds, xRadius: 15, yRadius: 15).fill()
        }
        NSGraphicsContext.current?.imageInterpolation = .high
        image?.draw(in: iconBox, from: .zero, operation: .sourceOver, fraction: missing ? 0.4 : 1)
        let style = NSMutableParagraphStyle()
        style.alignment = list ? .left : .center
        style.lineBreakMode = .byTruncatingMiddle
        let labelBox = list ? CGRect(x: 54, y: 13, width: bounds.width - 62, height: 18)
                            : CGRect(x: 3, y: 4, width: bounds.width - 6, height: 17)
        (title as NSString).draw(in: labelBox,
                                  withAttributes: [.font: NSFont.systemFont(ofSize: list ? 13 : 12, weight: .medium),
                                                   .foregroundColor: missing ? NSColor.systemRed : .labelColor,
                                                   .paragraphStyle: style])
    }
    override func mouseDown(with event: NSEvent) {
        if event.modifierFlags.contains(.control), let menu = context?(self) {
            NSMenu.popUpContextMenu(menu, with: event, for: self)
            return
        }
        start = event.locationInWindow
        isHighlighted = true
        needsDisplay = true
    }
    override func mouseUp(with event: NSEvent) {
        let click = start != nil && bounds.contains(convert(event.locationInWindow, from: nil))
        start = nil
        isHighlighted = false
        needsDisplay = true
        if click { sendAction(action, to: target) }
    }
    override func mouseDragged(with event: NSEvent) {
        guard let down = start, reorderable,
              hypot(event.locationInWindow.x - down.x, event.locationInWindow.y - down.y) >= 4 else { return }
        start = nil
        isHighlighted = false
        hovering = false
        let data = NSPasteboardItem()
        data.setString(String(index), forType: Self.reorderType)
        let drag = NSDraggingItem(pasteboardWriter: data)
        drag.setDraggingFrame(iconBox, contents: image)
        beginDraggingSession(with: [drag], event: event, source: self)
    }
    func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation {
        context == .withinApplication ? .move : []
    }
}

/// One drop receiver covers the whole panel, including the gaps between cells.
final class Surface: NSVisualEffectView {
    private static let radius: CGFloat = 27

    // The window server draws behind-window blur and its shadow separately
    // from the layer. Give both the same outline as our content and border.
    private static let materialMask: NSImage = {
        let r = Surface.radius
        let size = NSSize(width: 2 * r + 1, height: 2 * r + 1)
        let image = NSImage(size: size, flipped: false) { rect in
            NSColor.black.setFill()
            NSBezierPath(roundedRect: rect, xRadius: r, yRadius: r).fill()
            return true
        }
        image.capInsets = NSEdgeInsets(top: r, left: r, bottom: r, right: r)
        image.resizingMode = .stretch
        return image
    }()

    var onPage: ((Int) -> Void)?
    var onAdd: (([URL]) -> Void)?
    var onOpenWith: (([URL], URL) -> Void)?
    var onMove: ((Int, Int) -> Void)?
    var nested = false
    private var distance: CGFloat = 0
    private var lastScroll: TimeInterval = 0
    private var turned = false
    private var highlighted: ItemTile?
    var tiles: [ItemTile] { subviews.compactMap { $0 as? ItemTile } }

    override init(frame: CGRect) {
        super.init(frame: frame)
        material = .popover
        blendingMode = .behindWindow
        state = .active
        wantsLayer = true
        maskImage = Self.materialMask
        layer?.cornerRadius = Self.radius
        layer?.cornerCurve = .circular
        layer?.masksToBounds = true
        registerForDraggedTypes([.fileURL, ItemTile.reorderType])
        markDrop(nil, active: false)
    }
    required init?(coder: NSCoder) { fatalError() }
    func tile(at point: CGPoint) -> ItemTile? {
        let p = convert(point, from: nil)
        return tiles.first { $0.frame.contains(p) }
    }
    override func scrollWheel(with event: NSEvent) {
        guard event.momentumPhase.isEmpty else { return }
        let precise = event.hasPreciseScrollingDeltas
        let x = event.scrollingDeltaX, y = event.scrollingDeltaY
        if event.phase.contains(.began) || event.timestamp - lastScroll > (precise ? 0.28 : 0.14) {
            turned = false
            distance = 0
        }
        lastScroll = event.timestamp
        guard !turned else { return }
        distance += abs(x) > abs(y) ? x : y
        if abs(distance) >= (precise ? 30 : 1) {
            onPage?(distance < 0 ? 1 : -1)
            turned = true
        }
    }
    private func markDrop(_ tile: ItemTile?, active: Bool) {
        highlighted?.isDropTarget = false
        highlighted = tile
        tile?.isDropTarget = true
        layer?.borderWidth = active ? 2 : 1
        layer?.borderColor = (active ? NSColor.controlAccentColor : NSColor.white.withAlphaComponent(0.24)).cgColor
    }
    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation { draggingUpdated(sender) }
    override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation {
        let target = tile(at: sender.draggingLocation)
        if let source = sender.draggingSource as? ItemTile {
            let canMove = !nested && target != nil && target !== source
            markDrop(canMove ? target : nil, active: false)
            return canMove ? .move : []
        }
        guard sender.draggingPasteboard.availableType(from: [.fileURL]) != nil else { return [] }
        let app = target?.url.isApp == true ? target : nil
        markDrop(app, active: app == nil && !nested)
        return nested && app == nil ? [] : .copy
    }
    override func draggingExited(_ sender: NSDraggingInfo?) { markDrop(nil, active: false) }
    override func draggingEnded(_ sender: NSDraggingInfo) { markDrop(nil, active: false) }
    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        let target = tile(at: sender.draggingLocation)
        defer { markDrop(nil, active: false) }
        if let source = sender.draggingSource as? ItemTile {
            guard let target, !nested, source !== target else { return false }
            onMove?(source.index, target.index)
            return true
        }
        guard let urls = sender.draggingPasteboard.readObjects(forClasses: [NSURL.self],
                options: [.urlReadingFileURLsOnly: true]) as? [URL], !urls.isEmpty else { return false }
        if let target, target.url.isApp {
            onOpenWith?(urls, target.url)
        } else if !nested {
            onAdd?(urls)
        } else { return false }
        return true
    }
}
