import AppKit

/// The Dock renders its own view. Request new frames only while the lid moves.
final class DockBall: NSView {
    private(set) var opening: CGFloat = 0
    private(set) var target: CGFloat = 0
    private var timer: Timer?
    private var redraw: (() -> Void)?

    init() {
        super.init(frame: NSRect(x: 0, y: 0, width: 128, height: 128))
    }
    required init?(coder: NSCoder) { fatalError() }

    override func draw(_ dirtyRect: NSRect) {
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        context.clear(bounds)
        AppsDockIcon.draw(in: context, rect: bounds, opening: opening)
    }

    func attach(to tile: NSDockTile) {
        guard tile.contentView !== self else { return }
        frame = NSRect(origin: .zero, size: tile.size)
        tile.contentView = self
        redraw = { [weak tile] in tile?.display() }
        refresh()
    }

    func detach(from tile: NSDockTile) {
        stop()
        if tile.contentView === self { tile.contentView = nil }
        redraw = nil
        opening = 0
        target = 0
    }

    func setOpen(_ open: Bool, animated: Bool = true) {
        let next: CGFloat = open ? 1 : 0
        if target == next, animated { return }
        stop()
        target = next
        let start = opening
        guard animated, start != next else {
            opening = next
            refresh()
            return
        }
        let began = ProcessInfo.processInfo.systemUptime
        let duration = max(0.09, (open ? 0.29 : 0.22) * Double(abs(next - start)))
        let timer = Timer(timeInterval: 1.0 / 45, repeats: true) { [weak self] timer in
            guard let self else { timer.invalidate(); return }
            let elapsed = ProcessInfo.processInfo.systemUptime - began
            let t = CGFloat(min(1, elapsed / duration))
            if t >= 1 {
                self.opening = next
                self.stop()
            } else {
                self.opening = start + (next - start) * t * t * (3 - 2 * t)
            }
            self.refresh()
        }
        self.timer = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    private func refresh() {
        needsDisplay = true
        redraw?()
    }

    private func stop() {
        timer?.invalidate()
        timer = nil
    }
}
