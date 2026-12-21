import CoreGraphics
import Testing
@testable import RebarKit

@Suite("WindowOrder")
struct WindowOrderTests {
    private func win(_ id: UInt32, bundle: String = "com.apple.Safari", profile: String? = nil,
                     minimized: Bool = false) -> WindowInfo {
        WindowInfo(id: id, pid: 1, bundleID: bundle, title: "W\(id)",
                   frame: CGRect(x: 0, y: 0, width: 800, height: 600),
                   isMinimized: minimized, profile: profile)
    }

    @Test("Initial windows sort by ascending CGWindowID (creation order)")
    func initialCreationOrder() {
        var order = WindowOrder()
        let scanned = [win(23), win(21), win(22)]
        order.update(with: scanned)
        #expect(order.ordered(scanned, for: "com.apple.Safari").map(\.id) == [21, 22, 23])
    }

    @Test("Focus changes and minimize/restore do not reshuffle thumbnails")
    func stableAcrossFocusAndMinimize() {
        var order = WindowOrder()
        let initial = [win(21), win(22), win(23)]
        order.update(with: initial)

        // Window 23 brought to front, window 22 minimized.
        let reshuffled = [win(23), win(21), win(22, minimized: true)]
        order.update(with: reshuffled)
        #expect(order.ordered(reshuffled, for: "com.apple.Safari").map(\.id) == [21, 22, 23])

        // Window 22 restored and focused.
        let restored = [win(22), win(23), win(21)]
        order.update(with: restored)
        #expect(order.ordered(restored, for: "com.apple.Safari").map(\.id) == [21, 22, 23])
    }

    @Test("New windows append at the right in ascending ID order; closed windows leave")
    func appendAndRemove() {
        var order = WindowOrder()
        order.update(with: [win(21), win(22), win(23)])

        // Close 22 and open 25 and 24 in the same scan.
        let next = [win(25), win(23), win(24), win(21)]
        order.update(with: next)
        #expect(order.ordered(next, for: "com.apple.Safari").map(\.id) == [21, 23, 24, 25])
    }

    @Test("Secondary display subset keeps stable relative order without duplicating IDs")
    func secondaryDisplaySubset() {
        var order = WindowOrder()
        order.update(with: [win(23), win(21), win(22)])

        // Secondary display holds windows 23 and 22 (scanned front-to-back as [23, 22]).
        let subset = [win(23), win(22)]
        #expect(order.ordered(subset, for: "com.apple.Safari").map(\.id) == [22, 23])
    }

    @Test("Browser profiles keep independent window orders")
    func browserProfilesIndependent() {
        var order = WindowOrder()
        let workID = AppEntry.iconID(bundleID: "com.microsoft.edgemac", profile: "Work")
        let personalID = AppEntry.iconID(bundleID: "com.microsoft.edgemac", profile: "Personal")
        let list = [
            win(62, bundle: "com.microsoft.edgemac", profile: "Work"),
            win(61, bundle: "com.microsoft.edgemac", profile: "Work"),
            win(64, bundle: "com.microsoft.edgemac", profile: "Personal"),
            win(63, bundle: "com.microsoft.edgemac", profile: "Personal"),
        ]
        order.update(with: list)
        #expect(order.ordered(list.filter { $0.iconID == workID }, for: workID).map(\.id) == [61, 62])
        #expect(order.ordered(list.filter { $0.iconID == personalID }, for: personalID).map(\.id) == [63, 64])
    }

    @Test("AppEntry.windows stays front-to-back for Command-click cycling and active profile")
    func appEntryRemainsFrontToBack() {
        let windows = [win(23), win(21), win(22)]
        let entries = Taskbar.entries(order: ["com.apple.Safari"], pinned: [], windows: windows, activeBundleID: "com.apple.Safari")
        #expect(entries.first?.windows.map(\.id) == [23, 21, 22])
        #expect(Click.cycleTarget(entries[0]) == 22)
    }
}
