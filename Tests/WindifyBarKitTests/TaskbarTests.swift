import CoreGraphics
import Testing
@testable import WindifyBarKit

private func window(_ id: UInt32, _ app: String, minimized: Bool = false) -> WindowInfo {
    WindowInfo(id: id, pid: 1, bundleID: app, isMinimized: minimized)
}

@Test("Three windows of one app make one icon")
func mergesWindows() {
    let windows = [window(1, "a"), window(2, "a"), window(3, "a"), window(4, "b")]
    let entries = Taskbar.entries(pinned: [], firstSeen: ["a", "b"], windows: windows, activeBundleID: "a")
    #expect(entries.map(\.bundleID) == ["a", "b"])
    #expect(entries[0].windows.count == 3)
    #expect(entries[0].isActive && !entries[1].isActive)
}

@Test("An app with no windows has no icon unless it is pinned")
func hidesWindowless() {
    let entries = Taskbar.entries(pinned: ["p"], firstSeen: ["gone"], windows: [window(1, "a")], activeBundleID: "gone")
    #expect(entries.map(\.bundleID) == ["p", "a"])
    #expect(!entries[0].isRunning && entries[0].isPinned)
}

@Test("Pinned apps come first in pin order, then apps in the order they showed a window")
func ordersEntries() {
    let windows = [window(1, "c"), window(2, "b"), window(3, "a")]
    let seen = Taskbar.firstSeen(previous: ["b", "x"], windows: windows)
    #expect(seen == ["b", "c", "a"])
    let entries = Taskbar.entries(pinned: ["a", "z"], firstSeen: seen, windows: windows, activeBundleID: nil)
    #expect(entries.map(\.bundleID) == ["a", "z", "b", "c"])
}

@Test("An app whose only window is minimized still has an icon")
func keepsMinimized() {
    let entries = Taskbar.entries(pinned: [], firstSeen: ["a"], windows: [window(1, "a", minimized: true)], activeBundleID: nil)
    #expect(entries.count == 1 && entries[0].isRunning)
}

@Test("A pinned app shows as launching until its first window appears")
func marksLaunching() {
    let closed = Taskbar.entries(pinned: ["a"], firstSeen: [], windows: [], activeBundleID: nil, launching: ["a"])
    #expect(closed[0].isLaunching)
    let open = Taskbar.entries(pinned: ["a"], firstSeen: [], windows: [window(1, "a")], activeBundleID: nil, launching: ["a"])
    #expect(!open[0].isLaunching)
}

@Test("A click resolves from the app's windows and state")
func resolvesClicks() {
    #expect(Click.resolve(AppEntry(bundleID: "a", isPinned: true)) == .open)
    #expect(Click.resolve(AppEntry(bundleID: "a", windows: [window(7, "a")])) == .focus(7))
    #expect(Click.resolve(AppEntry(bundleID: "a", isActive: true, windows: [window(7, "a")])) == .minimize(7))
    #expect(Click.resolve(AppEntry(bundleID: "a", windows: [window(7, "a", minimized: true)])) == .restore(7))
    #expect(Click.resolve(AppEntry(bundleID: "a", isActive: true, windows: [window(7, "a", minimized: true)])) == .restore(7))
    #expect(Click.resolve(AppEntry(bundleID: "a", isActive: true, windows: [window(7, "a"), window(8, "a")])) == .openPicker)
}

@Test("A window over the taskbar shrinks and keeps its top edge and width")
func shrinksWindow() {
    let frame = CGRect(x: 100, y: 200, width: 800, height: 900)
    #expect(Nudge.shrunk(frame, limit: 1032) == CGRect(x: 100, y: 200, width: 800, height: 832))
    #expect(Nudge.shrunk(CGRect(x: 0, y: 25, width: 800, height: 1007), limit: 1032) == nil)
    #expect(Nudge.shrunk(CGRect(x: 0, y: 1000, width: 800, height: 400), limit: 1032) == nil)
}

@Test("A window that cannot shrink moves up, but not above the menu bar")
func movesWindow() {
    let frame = CGRect(x: 100, y: 600, width: 800, height: 500)
    #expect(Nudge.moved(frame, limit: 1032, top: 25) == CGRect(x: 100, y: 532, width: 800, height: 500))
    let tall = CGRect(x: 0, y: 100, width: 800, height: 1100)
    #expect(Nudge.moved(tall, limit: 1032, top: 25) == CGRect(x: 0, y: 25, width: 800, height: 1100))
    #expect(Nudge.moved(CGRect(x: 0, y: 25, width: 800, height: 1100), limit: 1032, top: 25) == nil)
}

@Test("Command-click walks through an app's windows and wraps")
func cyclesWindows() {
    var order: [UInt32] = [1, 2, 3]
    var visited: [UInt32] = []
    for _ in 0..<4 {
        let entry = AppEntry(bundleID: "a", isActive: true, windows: order.map { window($0, "a") })
        guard let next = Click.cycleTarget(entry) else { break }
        visited.append(next)
        order.removeAll { $0 == next }
        order.insert(next, at: 0)
    }
    #expect(visited == [3, 2, 1, 3])
    #expect(Click.cycleTarget(AppEntry(bundleID: "a", windows: [window(1, "a"), window(2, "a")])) == 1)
}
