import CoreGraphics
import Testing
@testable import RebarKit

private let place = CGRect(x: 637, y: 128, width: 1728, height: 1036)
private let oldPlace = place.offsetBy(dx: 60, dy: 0)

private func window(_ id: UInt32, _ title: String, at frame: CGRect = place, minimized: Bool = true) -> WindowInfo {
    WindowInfo(id: id, pid: 7, bundleID: "com.mitchellh.ghostty", title: title, frame: frame, isMinimized: minimized)
}

/// One window with three tabs, minimized, as Accessibility lists it. The last
/// tab was not shown since the window moved.
private let tabbed = [window(1, "build"), window(2, "server"), window(3, "notes", at: oldPlace)]
private let titles: [UInt32: [String]] = [1: ["build", "server", "notes"]]

@Test("A window with tabs stays one window when it is minimized, and for as long as it is")
func tabsOfMinimizedWindow() {
    #expect(WindowTabs.background(in: tabbed, titles: titles, before: .init(open: [1])) == [2, 3])
    #expect(WindowTabs.background(in: tabbed, titles: titles, before: .init(minimized: [1], tabs: [2, 3])) == [2, 3])
}

@Test("A minimized window with tabs is one window also when Rebar starts later")
func tabsWhenRebarStarts() {
    #expect(WindowTabs.background(in: tabbed, titles: titles, before: .init()) == [2, 3])
}

@Test("A tab whose title changes while it is read is still a tab")
func tabsWithChangingTitles() {
    let renamed = [window(1, "build"), window(2, "deploy"), window(3, "notes")]
    #expect(WindowTabs.background(in: renamed, titles: titles, before: .init(open: [1])) == [2, 3])
    #expect(WindowTabs.background(in: renamed, titles: titles, before: .init(minimized: [1], tabs: [2, 3])) == [2, 3])
    // Rebar just started: a spinner in front of the title makes no difference.
    let spinning = [window(1, "✳ build"), window(2, "⠂ server"), window(3, "notes")]
    #expect(WindowTabs.background(in: spinning, titles: [1: ["⠐ build", "✳ server", "notes"]], before: .init()) == [2, 3])
    #expect(WindowTabs.plain("✳ ~/projects") == "~/projects")
}

@Test("The tab shown before, when another was selected right before minimizing, is still a tab")
func tabsAfterQuickSwitch() {
    #expect(WindowTabs.background(in: tabbed, titles: titles, before: .init(open: [2])) == [2, 3])
}

@Test("Separate minimized windows of the same size stay separate")
func separateWindowsAtOnePlace() {
    let windows = [window(1, "a"), window(2, "b")]
    #expect(WindowTabs.background(in: windows, titles: [:], before: .init(open: [1, 2])).isEmpty)
    #expect(WindowTabs.background(in: windows, titles: [:], before: .init()).isEmpty)
}

@Test("A separate window keeps its thumbnail beside a minimized window with tabs")
func separateWindowBesideTabs() {
    let loose = window(9, "logs"), namesake = window(9, "server", at: place.offsetBy(dx: 5, dy: 5))
    #expect(WindowTabs.background(in: tabbed + [loose], titles: titles, before: .init(open: [1, 9])) == [2, 3])
    #expect(WindowTabs.background(in: [loose] + tabbed, titles: titles, before: .init()) == [2, 3])
    // Even with the title of a tab, as two shells in one folder have.
    #expect(WindowTabs.background(in: [namesake] + tabbed, titles: titles, before: .init(open: [1, 9])) == [2, 3])
    #expect(WindowTabs.background(in: [namesake] + tabbed, titles: titles, before: .init(open: [1], minimized: [9])) == [2, 3])
    // Minimized after the window with tabs, or first seen while that one is minimized.
    #expect(WindowTabs.background(in: tabbed + [namesake], titles: titles, before: .init(open: [9], minimized: [1], tabs: [2, 3])) == [2, 3])
    #expect(WindowTabs.background(in: tabbed + [namesake], titles: titles, before: .init(minimized: [1], tabs: [2, 3])) == [2, 3])
}

@Test("A browser's web pages are tabs in one window: its other windows stay")
func webPagesAreNoWindows() {
    let browser = [window(1, "build"), window(9, "server")]
    #expect(WindowTabs.background(in: browser, titles: titles, before: .init(open: [1, 9])).isEmpty)
    #expect(WindowTabs.background(in: browser, titles: titles, before: .init(open: [1], minimized: [9])).isEmpty)
    #expect(WindowTabs.background(in: browser, titles: titles, before: .init(open: [9], minimized: [1])).isEmpty)
}

@Test("Open windows are never tabs")
func tabsOnlyWhenMinimized() {
    let open = [window(1, "build", minimized: false), window(2, "server", minimized: false)]
    #expect(WindowTabs.background(in: open, titles: titles, before: .init()).isEmpty)
    #expect(WindowTabs.background(in: [open[0], tabbed[1]], titles: titles, before: .init()).isEmpty)
    #expect(WindowTabs.background(in: [tabbed[0], open[1]], titles: titles, before: .init(open: [1])).isEmpty)
}

@Test("Two minimized windows with tabs stay two windows")
func twoTabbedWindows() {
    let all = tabbed + [window(11, "mail"), window(12, "music")]
    let both: [UInt32: [String]] = [1: ["build", "server", "notes"], 11: ["mail", "music"]]
    for before in [WindowTabs.Seen(), .init(open: [1, 11]), .init(open: [11], minimized: [1], tabs: [2, 3]),
                   .init(minimized: [1, 11], tabs: [2, 3, 12])] {
        #expect(WindowTabs.background(in: all, titles: both, before: before) == [2, 3, 12])
    }
}
