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

    @Test("Moving a thumbnail reorders the icon's windows and survives focus changes")
    func moveWithinIcon() {
        var order = WindowOrder()
        let windows = [win(21), win(22), win(23), win(24)]
        order.update(with: windows)
        order.move(24, in: "com.apple.Safari", among: [21, 22, 23, 24], to: 1)
        #expect(order.ordered(windows, for: "com.apple.Safari").map(\.id) == [21, 24, 22, 23])

        // Focus reshuffle leaves the manually dragged order intact.
        order.update(with: [win(22), win(23), win(21), win(24)])
        #expect(order.ordered(windows, for: "com.apple.Safari").map(\.id) == [21, 24, 22, 23])
    }

    @Test("Moving a thumbnail on a secondary display reorders only that display's subset")
    func moveWithinSecondarySubset() {
        var order = WindowOrder()
        let all = [win(21), win(22), win(23), win(24)]
        order.update(with: all)
        // Secondary display holds 22 and 24; drag 24 before 22.
        order.move(24, in: "com.apple.Safari", among: [22, 24], to: 0)
        // 21 and 23 keep their slots; 24 and 22 swap their slots.
        #expect(order.ordered(all, for: "com.apple.Safari").map(\.id) == [21, 24, 23, 22])
        #expect(order.ordered([win(22), win(24)], for: "com.apple.Safari").map(\.id) == [24, 22])
    }

    @Test("ThumbnailLayout matches Windows 11 defaults at 100% and scales cleanly at 75%-200%")
    func thumbnailLayoutScaling() {
        let normal = ThumbnailLayout.compute(count: 3, maxWidth: 1416, scale: 1.0)
        #expect(normal.cardWidth == 208)
        #expect(normal.thumbHeight == 116)
        #expect(normal.panelSize == CGSize(width: 640, height: 180))

        let large = ThumbnailLayout.compute(count: 3, maxWidth: 1416, scale: 1.5)
        #expect(large.cardWidth == 312)
        #expect(large.thumbHeight == 174)
        #expect(large.panelSize == CGSize(width: 952, height: 238))

        let compact = ThumbnailLayout.compute(count: 3, maxWidth: 1416, scale: 0.75)
        #expect(compact.cardWidth == 156)
        #expect(compact.thumbHeight == 87)
        #expect(compact.panelSize == CGSize(width: 484, height: 151))
    }

    @Test("ThumbnailLayout clamps card width when many windows exceed maxWidth")
    func thumbnailLayoutClampsWhenCrowded() {
        let crowded = ThumbnailLayout.compute(count: 10, maxWidth: 1416, scale: 2.0)
        #expect(crowded.cardWidth == 140)
        #expect(crowded.panelSize.width <= 1416)

        let extreme = ThumbnailLayout.compute(count: 20, maxWidth: 1416, scale: 2.0)
        #expect(extreme.cardWidth == 120)
        #expect(extreme.panelSize.width == 1416)
    }
}
