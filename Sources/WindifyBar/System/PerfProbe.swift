import AppKit
import ScreenCaptureKit
import WindifyBarKit

/// `WindifyBar --perf`: asks the running copy to time its live thumbnails
/// and prints the numbers. The running copy does the work, because it holds
/// the Screen Recording permission and the real windows.
enum PerfProbe {
    static let request = Notification.Name("com.verswfi.windifybar.perf")
    static let path = "/tmp/WindifyBar-perf.txt"
    /// How long the live part runs, so `top` can watch from outside.
    static let liveSeconds = 10.0

    /// The terminal side: ask, wait, print.
    static func run() {
        setvbuf(stdout, nil, _IOLBF, 0)
        try? FileManager.default.removeItem(atPath: path)
        DistributedNotificationCenter.default().postNotificationName(request, object: nil, userInfo: nil, deliverImmediately: true)
        for _ in 0..<600 where !FileManager.default.fileExists(atPath: path) { Thread.sleep(forTimeInterval: 0.1) }
        guard let text = try? String(contentsOfFile: path, encoding: .utf8) else {
            print("No running WindifyBar answered")
            exit(2)
        }
        print(text)
        exit(0)
    }

    /// The app side.
    static func measure(model: TaskbarModel, thumbnails: Thumbnails, start: StartController) async {
        var lines: [String] = []
        func finish() { try? lines.joined(separator: "\n").write(toFile: path, atomically: true, encoding: .utf8) }
        await measureStart(start, into: &lines)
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

    /// Start: how long its two sources take, what they found, and how long opening blocks the main thread.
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
        guard !start.isOpen, let display = NSScreen.screens.first?.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber else { return }
        // Opens Start for a moment, as a click on the Start button does.
        var opened: [Double] = []
        for _ in 0..<3 {
            began = CACurrentMediaTime()
            start.open(on: display.uint32Value)
            await Task.yield()
            await withCheckedContinuation { continuation in
                // The next turn of the run loop comes after Core Animation's commit: the first frame.
                DispatchQueue.main.async { continuation.resume() }
            }
            opened.append((CACurrentMediaTime() - began) * 1000)
            try? await Task.sleep(for: .milliseconds(400))
            start.close()
            try? await Task.sleep(for: .milliseconds(300))
        }
        lines.append("Start, click to first frame: \(describe(opened)) ms")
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
