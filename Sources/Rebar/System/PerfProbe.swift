import AppKit
import ScreenCaptureKit
import RebarKit

/// `Rebar --perf`: asks the running copy to time its live thumbnails
/// and prints the numbers. The running copy does the work, because it holds
/// the Screen Recording permission and the real windows.
enum PerfProbe {
    static let request = Notification.Name("com.verswfi.rebar.perf")
    static let path = URL.cachesDirectory.appending(path: "Rebar/perf.txt").path(percentEncoded: false)
    /// Sent along by `Rebar --perf start`: time Start only.
    nonisolated static let startOnly = "start"
    /// Sent along by `Rebar --perf windows`: time the window scans only.
    nonisolated static let windowsOnly = "windows"
    /// Sent along by `Rebar --perf menu`: time the menus only.
    nonisolated static let menuOnly = "menu"
    /// Sent along by `Rebar --perf switcher`: time the window switcher only.
    nonisolated static let switcherOnly = "switcher"
    /// How long the live part runs, so `top` can watch from outside.
    static let liveSeconds = 10.0

    /// The terminal side: ask, wait, print.
    static func run() {
        setvbuf(stdout, nil, _IOLBF, 0)
        try? FileManager.default.removeItem(atPath: path)
        let only = CommandLine.arguments.contains("start") ? startOnly
            : CommandLine.arguments.contains("windows") ? windowsOnly
            : CommandLine.arguments.contains("menu") ? menuOnly
            : CommandLine.arguments.contains("switcher") ? switcherOnly : nil
        DistributedNotificationCenter.default().postNotificationName(request, object: only, userInfo: nil, deliverImmediately: true)
        for _ in 0..<600 where !FileManager.default.fileExists(atPath: path) { Thread.sleep(forTimeInterval: 0.1) }
        guard let text = try? String(contentsOfFile: path, encoding: .utf8) else {
            print("No running Rebar answered")
            exit(2)
        }
        try? FileManager.default.removeItem(atPath: path)
        print(text)
        exit(0)
    }

    /// The app side.
    static func measure(model: TaskbarModel, thumbnails: Thumbnails, start: StartController, startOnly: Bool) async {
        var lines: [String] = []
        func finish() { WindowDump.writePrivate(lines.joined(separator: "\n"), to: path) }
        await measureStart(start, into: &lines)
        if startOnly { return finish() }
        guard Thumbnails.isAllowed else {
            lines.append("Screen Recording is not allowed: no thumbnails are captured")
            return finish()
        }
        let entries = model.entries.filter { !$0.windows.isEmpty }
        let open = entries.flatMap(\.windows).filter { !$0.isMinimized }
        guard let busiest = entries.max(by: { $0.windows.count { !$0.isMinimized } < $1.windows.count { !$0.isMinimized } }),
              let largest = open.max(by: { $0.frame.width * $0.frame.height < $1.frame.width * $1.frame.height }) else {
            lines.append("No open windows to measure")
            return finish()
        }
        let stalls = StallMonitor()
        stalls.start()

        // 0. The window server's list of windows, which every capture starts from.
        var list: [Double] = []
        var count = 0
        for _ in 0..<5 {
            let start = CACurrentMediaTime()
            count = (try? await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: false))?.windows.count ?? 0
            list.append((CACurrentMediaTime() - start) * 1000)
        }
        lines.append("window list, \(count) windows: \(describe(list)) ms")

        // 1. Opening the picker for the app with the most windows: the first pictures.
        let shown = busiest.windows.filter { !$0.isMinimized }
        var first: [Double] = []
        for _ in 0..<5 {
            let start = CACurrentMediaTime()
            _ = await Thumbnails.capture(shown.map(\.id), maxHeight: Win11.thumbHeight * 2)
            first.append((CACurrentMediaTime() - start) * 1000)
        }
        lines.append("first pictures, \(shown.count) windows: \(describe(first)) ms")

        // 2. Every open window at once: the worst picker.
        var all: [Double] = []
        for _ in 0..<3 {
            let start = CACurrentMediaTime()
            _ = await Thumbnails.capture(open.map(\.id), maxHeight: Win11.thumbHeight * 2)
            all.append((CACurrentMediaTime() - start) * 1000)
        }
        lines.append("first pictures, \(open.count) windows: \(describe(all)) ms")

        // 3. Peek: the largest window at full size.
        var peek: [Double] = []
        for _ in 0..<3 {
            let start = CACurrentMediaTime()
            _ = await Thumbnails.fullSize(largest.id)
            peek.append((CACurrentMediaTime() - start) * 1000)
        }
        lines.append("peek, \(Int(largest.frame.width))x\(Int(largest.frame.height)) pt: \(describe(peek)) ms")

        // 4. The picker left open: what refreshing costs this process.
        let cpuBefore = cpuSeconds()
        let ticksBefore = thumbnails.refreshes
        thumbnails.show(shown)
        try? await Task.sleep(for: .seconds(liveSeconds))
        thumbnails.stop()
        let cpu = (cpuSeconds() - cpuBefore) / liveSeconds * 100
        lines.append(String(format: "open picker, %d windows, %.0f s: %.1f%% CPU, %d refreshes", shown.count, liveSeconds, cpu,
                            thumbnails.refreshes - ticksBefore))

        lines.append("resized window fills its picture: \(await resizedWindowFills() ? "yes" : "NO")")

        let worst = stalls.stop()
        lines.append(String(format: "main thread: longest block %.0f ms, %d over 50 ms", worst.longest, worst.over))
        finish()
    }

    /// Start: how long its two sources take, what they found, and how long
    /// opening it, changing its view, and scrolling it keep the main thread.
    private static func measureStart(_ controller: StartController, into lines: inout [String]) async {
        let start = controller.start
        var began = CACurrentMediaTime()
        let apps = await start.source.apps()
        lines.append(String(format: "Start, every app: %d apps in %d categories, %.0f ms", apps.count, AppLibrary.groups(apps).count,
                            (CACurrentMediaTime() - began) * 1000))
        began = CACurrentMediaTime()
        let files = await start.source.recentFiles()
        let kinds = Dictionary(grouping: files) { ($0.path as NSString).pathExtension.lowercased() }.mapValues(\.count)
        lines.append(String(format: "Start, recent files: %d listed of \(RecentQuery.lastCount) from Spotlight, %.0f ms, kinds %@", files.count, (CACurrentMediaTime() - began) * 1000,
                            kinds.map { "\($0.key.isEmpty ? "none" : $0.key) \($0.value)" }.sorted().joined(separator: ", ")))

        // What the views ask the model for each time they are drawn.
        func each(_ work: () -> Void) -> Double {
            let began = CACurrentMediaTime()
            for _ in 0..<20 { work() }
            return (CACurrentMediaTime() - began) * 1000 / 20
        }
        lines.append(String(format: "Start, asked per draw: pinned %.2f ms, categories %.2f ms, letters %.2f ms, recommended %.2f ms",
                            each { _ = start.shownPinned }, each { _ = start.groups }, each { _ = start.sections },
                            each { _ = start.recommended }))

        guard !start.isOpen, let display = NSScreen.screens.first?.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber else { return }
        let view = start.view
        defer {
            start.close()
            if start.view != view { start.view = view }
        }
        // Opens Start as a click on the Start button does. The first open is the cold one.
        var opened: [(frame: Double, block: Double)] = []
        for _ in 0..<6 {
            // Long enough for the panel to have left the screen, also after a run just before this one.
            try? await Task.sleep(for: .milliseconds(300))
            opened.append(await timed(until: { controller.panel.isVisible }) { start.open(on: display.uint32Value) })
            start.close()
        }
        try? await Task.sleep(for: .milliseconds(300))
        lines.append(String(format: "Start, click to first frame: first %.0f ms (blocks %.0f), then %@", opened[0].frame, opened[0].block,
                            describe(Array(opened.dropFirst()))))

        // Open and left alone: nothing should keep working.
        _ = await timed(until: { controller.panel.isVisible }) { start.open(on: display.uint32Value) }
        let cpuBefore = cpuSeconds()
        try? await Task.sleep(for: .seconds(3))
        lines.append(String(format: "Start, open and idle, 3 s: %.1f%% CPU", (cpuSeconds() - cpuBefore) / 3 * 100))

        for next in [StartModel.AllView.grid, .list, .category, .grid, .list, .category] {
            let time = await timed { start.view = next }
            lines.append("Start, All as \(next.title): \(describe([time]))")
        }
        if let largest = start.groups.max(by: { $0.apps.count < $1.apps.count }) {
            let into = await timed { start.openCategory = largest.name }
            let back = await timed { start.openCategory = nil }
            lines.append("Start, category of \(largest.apps.count) apps: open \(describe([into])), back \(describe([back]))")
        }
        for next in [StartModel.AllView.grid, .list] {
            _ = await timed { start.view = next }
            let jump = await timed { start.scroll(to: .all) }
            let scrolled = await scroll(controller.panel)
            lines.append("Start, All as \(next.title): jump to All \(describe([jump])), scroll to the end \(scrolled)")
            _ = await timed { start.scroll(to: .top) }
        }
    }

    /// `--perf menu`: the taskbar menu and the jump list of the app with the
    /// most windows, opened as a right-click does. The first open is the cold one.
    static func measureMenus(_ menus: MenuController, model: TaskbarModel, bar: TaskbarController) async {
        var lines: [String] = []
        defer { WindowDump.writePrivate(lines.joined(separator: "\n"), to: path) }
        guard let panel = bar.mainPanel else {
            lines.append("No taskbar to open a menu on")
            return
        }
        menus.close()
        let frame = panel.frame
        var taskbar: [(frame: Double, block: Double)] = []
        for _ in 0..<6 {
            try? await Task.sleep(for: .milliseconds(300))
            taskbar.append(await timed(until: { menus.panel.isVisible }) {
                menus.open(.taskbar(model.mainDisplay), centeredOn: frame.midX, above: frame)
            })
            menus.close()
        }
        lines.append(String(format: "Taskbar menu, right-click to first frame: first %.0f ms (blocks %.0f), then %@",
                            taskbar[0].frame, taskbar[0].block, describe(Array(taskbar.dropFirst()))))
        guard let busiest = model.entries.max(by: { $0.windows.count < $1.windows.count }) else { return }
        var jump: [(frame: Double, block: Double)] = []
        for _ in 0..<6 {
            try? await Task.sleep(for: .milliseconds(300))
            jump.append(await timed(until: { menus.panel.isVisible }) {
                menus.open(.app(busiest.id, model.mainDisplay), centeredOn: frame.midX, above: frame)
            })
            menus.close()
        }
        lines.append(String(format: "Jump list, %d windows, right-click to first frame: first %.0f ms (blocks %.0f), then %@",
                            busiest.windows.count, jump[0].frame, jump[0].block, describe(Array(jump.dropFirst()))))
    }

    /// `--perf switcher`: cold and warm open-to-first-frame timing for the window switcher.
    static func measureSwitcher(_ controller: SwitcherController, model: TaskbarModel) async {
        var lines: [String] = []
        defer { WindowDump.writePrivate(lines.joined(separator: "\n"), to: path) }
        let windows = model.switcherWindows
        guard !windows.isEmpty else {
            lines.append("No open windows to measure the window switcher")
            return
        }
        controller.switcher.cancel()
        var opens: [(frame: Double, block: Double)] = []
        for _ in 0..<6 {
            try? await Task.sleep(for: .milliseconds(250))
            opens.append(await timed(until: { controller.panel.isVisible }) {
                controller.switcher.showImmediately()
            })
            controller.switcher.cancel()
        }
        lines.append(String(format: "Window switcher, %d windows, open to first frame: first %.0f ms (blocks %.0f), then %@",
                            windows.count, opens[0].frame, opens[0].block, describe(Array(opens.dropFirst()))))
    }

    /// Runs `action`, and gives how long until the first frame with `ready`
    /// true was committed, and the longest the main thread was kept in the
    /// 400 ms after.
    private static func timed(until ready: @escaping () -> Bool = { true }, _ action: () -> Void) async -> (frame: Double, block: Double) {
        let stalls = StallMonitor()
        stalls.start()
        let began = CACurrentMediaTime()
        action()
        await frame(when: ready)
        let frame = (CACurrentMediaTime() - began) * 1000
        try? await Task.sleep(for: .milliseconds(400))
        return (frame, stalls.stop().longest)
    }

    /// Waits for the end of the first turn of the main thread in which
    /// `ready` holds. Core Animation has committed that turn's frame by then.
    private static func frame(when ready: @escaping () -> Bool) async {
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            let observer = CFRunLoopObserverCreateWithHandler(nil, CFRunLoopActivity.beforeWaiting.rawValue, true, CFIndex.max) { observer, _ in
                guard ready() else { return }
                CFRunLoopRemoveObserver(CFRunLoopGetMain(), observer, .commonModes)
                continuation.resume()
            }
            CFRunLoopAddObserver(CFRunLoopGetMain(), observer, .commonModes)
        }
    }

    /// Scrolls Start's page to its end in 60 steps, as a fast scroll does, and gives the slowest steps.
    private static func scroll(_ panel: NSPanel) async -> String {
        func find(_ view: NSView) -> NSScrollView? {
            if let scroll = view as? NSScrollView { return scroll }
            for child in view.subviews { if let found = find(child) { return found } }
            return nil
        }
        guard let content = panel.contentView, let scroll = find(content), let document = scroll.documentView else { return "no scroll view" }
        let stalls = StallMonitor()
        stalls.start()
        let from = scroll.contentView.bounds.origin.y
        var steps: [Double] = []
        for step in 1...60 {
            // The page grows as rows arrive, so the end is read again each step.
            let end = max(document.frame.height - scroll.contentView.bounds.height, from)
            let began = CACurrentMediaTime()
            scroll.contentView.scroll(to: CGPoint(x: 0, y: from + (end - from) * CGFloat(step) / 60))
            scroll.reflectScrolledClipView(scroll.contentView)
            await frame(when: { true })
            steps.append((CACurrentMediaTime() - began) * 1000)
            try? await Task.sleep(for: .milliseconds(16))
        }
        let worst = stalls.stop()
        return String(format: "%.0f pt, step median %.1f ms, worst %.0f ms, longest block %.0f ms", document.frame.height,
                      steps.sorted()[steps.count / 2], steps.max() ?? 0, worst.longest)
    }

    private static func describe(_ times: [(frame: Double, block: Double)]) -> String {
        let frames = times.map(\.frame).sorted()
        if times.count == 1 { return String(format: "frame %.0f ms, blocks %.0f ms", frames[0], times[0].block) }
        return String(format: "frame median %.0f ms, worst %.0f ms, blocks %.0f ms", frames[frames.count / 2], frames.last ?? 0,
                      times.map(\.block).max() ?? 0)
    }

    /// Window handles are kept between captures. This checks that a kept
    /// handle still gives the whole window after the window changed size.
    private static func resizedWindowFills() async -> Bool {
        let window = NSWindow(contentRect: CGRect(x: 40, y: 200, width: 300, height: 200), styleMask: .borderless,
                              backing: .buffered, defer: false)
        window.backgroundColor = .red
        window.orderFrontRegardless()
        defer { window.orderOut(nil) }
        let id = UInt32(window.windowNumber)
        try? await Task.sleep(for: .milliseconds(300))
        guard await Thumbnails.capture([id], maxHeight: nil)[id] != nil else { return false }
        window.setFrame(CGRect(x: 40, y: 200, width: 600, height: 200), display: true)
        try? await Task.sleep(for: .milliseconds(300))
        guard let image = await Thumbnails.capture([id], maxHeight: nil)[id],
              image.width == Int(600 * window.backingScaleFactor) else { return false }
        // The right end is the part a stale handle would miss.
        guard let edge = image.cropping(to: CGRect(x: image.width - 20, y: image.height / 2, width: 1, height: 1)),
              let context = CGContext(data: nil, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                                      space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
        context.draw(edge, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        guard let pixel = context.data?.assumingMemoryBound(to: UInt8.self) else { return false }
        return pixel[0] > 180 && pixel[1] < 90 && pixel[2] < 90 && pixel[3] > 200
    }

    private static func describe(_ times: [Double]) -> String {
        let sorted = times.sorted()
        return String(format: "median %.0f, worst %.0f", sorted[sorted.count / 2], sorted.last ?? 0)
    }

    /// `Rebar --perf windows`: what a window scan costs the main thread and
    /// in all, and how the main thread keeps up while scans run as usual.
    static func measureWindows(_ live: LiveWindows) async {
        var lines: [String] = []
        let stalls = StallMonitor()
        stalls.start()
        var main: [Double] = [], total: [Double] = []
        for _ in 0..<20 {
            let times = await live.timedScan()
            main.append(times.main)
            total.append(times.total)
            try? await Task.sleep(for: .milliseconds(100))
        }
        lines.append(String(format: "scan, main thread: median %.1f, worst %.1f ms", main.sorted()[10], main.max() ?? 0))
        lines.append(String(format: "scan, round trip: median %.1f, worst %.1f ms", total.sorted()[10], total.max() ?? 0))
        let cpu = cpuSeconds()
        try? await Task.sleep(for: .seconds(liveSeconds))
        lines.append(String(format: "idle %.0f s with scans: CPU %.1f%%", liveSeconds, (cpuSeconds() - cpu) / liveSeconds * 100))
        let blocks = stalls.stop()
        lines.append(String(format: "longest main-thread block %.0f ms, %d over 50 ms", blocks.longest, blocks.over))
        WindowDump.writePrivate(lines.joined(separator: "\n"), to: path)
    }

    /// User and system CPU time this process has used.
    private static func cpuSeconds() -> Double {
        var usage = rusage()
        getrusage(RUSAGE_SELF, &usage)
        return Double(usage.ru_utime.tv_sec) + Double(usage.ru_utime.tv_usec) / 1e6
            + Double(usage.ru_stime.tv_sec) + Double(usage.ru_stime.tv_usec) / 1e6
    }
}

/// Pings the main thread every 5 ms from another thread and notes how late it answers.
nonisolated final class StallMonitor: @unchecked Sendable {
    private let lock = NSLock()
    private var longest = 0.0
    private var over = 0
    private var running = false

    func start() {
        lock.withLock { running = true }
        Thread.detachNewThread { [self] in
            while lock.withLock({ running }) {
                let asked = CACurrentMediaTime()
                let answered = DispatchSemaphore(value: 0)
                DispatchQueue.main.async { answered.signal() }
                answered.wait()
                let late = (CACurrentMediaTime() - asked) * 1000
                lock.withLock {
                    longest = max(longest, late)
                    if late > 50 { over += 1 }
                }
                Thread.sleep(forTimeInterval: 0.005)
            }
        }
    }

    func stop() -> (longest: Double, over: Int) {
        lock.withLock {
            running = false
            return (longest, over)
        }
    }
}
