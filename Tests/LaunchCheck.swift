import AppKit

// Only test a new instance of our own build. Do not close a user's existing window.
@main
struct LaunchCheck {
    static func main() throws {
        let bundle = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true).standardizedFileURL
        guard let id = Bundle(url: bundle)?.bundleIdentifier, id == "local.appsdock.grid" else { exit(2) }
        let running = { NSRunningApplication.runningApplications(withBundleIdentifier: id) }
        guard running().isEmpty else { print("Skipped: already running"); exit(2) }

        func wait(_ until: () -> Bool) -> Bool {
            let end = Date().addingTimeInterval(5)
            while Date() < end {
                RunLoop.current.run(until: Date().addingTimeInterval(0.15))
                if until() { return true }
            }
            return false
        }
        func openBundle() throws {
            let p = Process()
            p.executableURL = URL(fileURLWithPath: "/usr/bin/open")
            p.arguments = [bundle.path]
            try p.run()
            p.waitUntilExit()
            guard p.terminationStatus == 0 else { throw CocoaError(.executableLoad) }
        }
        try openBundle()
        guard wait({ running().first?.isFinishedLaunching == true }),
              let app = running().first, app.bundleURL?.standardizedFileURL == bundle else {
            throw CocoaError(.executableNotLoadable)
        }
        defer { _ = app.terminate() }
        func visible() -> Bool {
            let windows = CGWindowListCopyWindowInfo(.optionOnScreenOnly, kCGNullWindowID) as? [[String:Any]] ?? []
            return windows.contains { w in
                guard w[kCGWindowOwnerPID as String] as? pid_t == app.processIdentifier,
                      let bounds = w[kCGWindowBounds as String] as? [String:Double],
                      let width = bounds["Width"], let height = bounds["Height"] else { return false }
                return width >= 290 && height >= 150
            }
        }
        guard wait(visible) else { print("No visible panel"); exit(1) }
        print("LaunchServices opened AppsDock with a visible panel")
        RunLoop.current.run(until: Date().addingTimeInterval(0.55))
        try openBundle()
        let hidden = wait { !visible() }
        print("Second open hides panel:", hidden)
        RunLoop.current.run(until: Date().addingTimeInterval(0.5))
        try openBundle()
        let reopened = wait(visible)
        print("Third open restores panel:", reopened)
        if !hidden || !reopened { _ = app.terminate(); exit(1) }
    }
}
