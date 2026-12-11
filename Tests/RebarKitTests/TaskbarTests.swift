import CoreGraphics
import Foundation
import Testing
@testable import RebarKit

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

@Test("A window left on an unplugged display counts as stranded; one whose title bar shows does not")
func findsStrandedWindows() {
    // The internal display alone, 1512 x 982, menu bar 33 pt, taskbar 60 pt.
    let areas = [CGRect(x: 0, y: 33, width: 1512, height: 889)]
    // Where the external display to the right used to be.
    #expect(Stranded.isStranded(CGRect(x: 1800, y: 200, width: 1200, height: 800), areas: areas))
    // Above the internal display, where an external one sat on top of it.
    #expect(Stranded.isStranded(CGRect(x: 100, y: -900, width: 1200, height: 800), areas: areas))
    // Title bar behind the taskbar, the rest below the display.
    #expect(Stranded.isStranded(CGRect(x: 100, y: 930, width: 800, height: 600), areas: areas))
    // Only a sliver of the title bar shows at the right edge.
    #expect(Stranded.isStranded(CGRect(x: 1490, y: 200, width: 800, height: 600), areas: areas))
    // On the display, or hanging off it with enough title bar to drag.
    #expect(!Stranded.isStranded(CGRect(x: 100, y: 33, width: 800, height: 600), areas: areas))
    #expect(!Stranded.isStranded(CGRect(x: 1400, y: 200, width: 800, height: 600), areas: areas))
    #expect(!Stranded.isStranded(CGRect(x: -700, y: 200, width: 800, height: 600), areas: areas))
    // Most of it below the taskbar, but the title bar shows.
    #expect(!Stranded.isStranded(CGRect(x: 100, y: 900, width: 800, height: 600), areas: areas))
    // A window on the second display, while both are connected.
    #expect(!Stranded.isStranded(CGRect(x: 1800, y: 200, width: 1200, height: 800),
                                 areas: areas + [CGRect(x: 1512, y: 25, width: 2560, height: 1355)]))
    // No frame read: left alone.
    #expect(!Stranded.isStranded(.zero, areas: areas))
}

@Test("A stranded window comes back centered on the display, no larger than it")
func placesStrandedWindow() {
    let area = CGRect(x: 0, y: 33, width: 1512, height: 889)
    #expect(Stranded.placed(CGRect(x: 1800, y: 200, width: 1200, height: 800), in: area)
            == CGRect(x: 156, y: 77, width: 1200, height: 800))
    #expect(Stranded.placed(CGRect(x: 1800, y: 0, width: 2560, height: 1400), in: area) == area)
    let second = CGRect(x: 1512, y: 25, width: 2560, height: 1355)
    #expect(Stranded.placed(CGRect(x: 0, y: -900, width: 800, height: 600), in: second)
            == CGRect(x: 2392, y: 402, width: 800, height: 600))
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

private let twoDisplays = [CGRect(x: 0, y: 0, width: 1000, height: 800), CGRect(x: 1000, y: 0, width: 1000, height: 800)]

private func window(_ id: UInt32, _ app: String, x: CGFloat) -> WindowInfo {
    WindowInfo(id: id, pid: 1, bundleID: app, frame: CGRect(x: x, y: 100, width: 400, height: 300))
}

@Test("A window belongs to the display that holds most of its area")
func findsOwner() {
    #expect(Taskbar.owner(of: CGRect(x: 100, y: 0, width: 400, height: 300), displays: twoDisplays) == 0)
    #expect(Taskbar.owner(of: CGRect(x: 900, y: 0, width: 400, height: 300), displays: twoDisplays) == 1)
    #expect(Taskbar.owner(of: CGRect(x: 700, y: 0, width: 400, height: 300), displays: twoDisplays) == 0)
    #expect(Taskbar.owner(of: CGRect(x: 5000, y: 0, width: 400, height: 300), displays: twoDisplays) == nil)
}

@Test("A secondary taskbar shows only apps with a window on its display")
func filtersSecondary() {
    let windows = [window(1, "a", x: 100), window(2, "a", x: 1200), window(3, "b", x: 100), window(4, "c", x: 1300), window(5, "a", x: 300)]
    let seen = Taskbar.firstSeen(previous: [], windows: windows)
    let main = Taskbar.entries(pinned: ["p", "c"], firstSeen: seen, windows: windows, activeBundleID: "a")
    #expect(main.map(\.bundleID) == ["p", "c", "a", "b"])
    let second = Taskbar.secondaryEntries(display: 1, displays: twoDisplays, pinned: ["p", "c"], firstSeen: seen, windows: windows, activeBundleID: "a")
    #expect(second.map(\.bundleID) == ["c", "a"])
    // Two windows on the main display, one on the secondary: a picker there, a plain click here.
    #expect(Click.resolve(main[2]) == .openPicker)
    #expect(second[1].windows.map(\.id) == [2])
    #expect(Click.resolve(second[1]) == .minimize(2))
}

@Test("Dragging an app icon changes the order, and the order survives window changes")
func reorders() {
    let order = ["a", "b", "c", "d"]
    #expect(Taskbar.moved(order, "a", to: 2) == ["b", "c", "a", "d"])
    #expect(Taskbar.moved(order, "d", to: 0) == ["d", "a", "b", "c"])
    #expect(Taskbar.moved(order, "b", to: 99) == ["a", "c", "d", "b"])
    #expect(Taskbar.moved(order, "x", to: 0) == order)
    // "b" closes and is not pinned, "e" opens, pinned "c" stays where it was dragged.
    let next = Taskbar.order(previous: ["d", "c", "a", "b"], pinned: ["c"], windows: [window(1, "a"), window(2, "d"), window(3, "e")])
    #expect(next == ["d", "c", "a", "e"])
    let entries = Taskbar.entries(order: next, pinned: ["c"], windows: [window(1, "a"), window(2, "d"), window(3, "e")], activeBundleID: nil)
    #expect(entries.map(\.bundleID) == ["d", "c", "a", "e"])
    #expect(entries[1].isPinned && !entries[1].isRunning)
}

@Test("An app quits only after its last window has been gone everywhere for three seconds")
func quitsOnLastWindow() {
    func app(had: Bool = true, here: Int = 0, elsewhere: Int = 0, kept: Bool = false, empty: TimeInterval = 3) -> QuitCandidate {
        QuitCandidate(hadWindow: had, windowsHere: here, windowsElsewhere: elsewhere, isKept: kept, emptyFor: empty)
    }
    #expect(QuitRule.shouldQuit(app()))
    #expect(!QuitRule.shouldQuit(app(empty: 2.9)))
    #expect(!QuitRule.shouldQuit(app(had: false)))
    #expect(!QuitRule.shouldQuit(app(here: 1)))
    #expect(!QuitRule.shouldQuit(app(elsewhere: 1)))
    #expect(!QuitRule.shouldQuit(app(kept: true)))
}

@Test("A new or changed badge on an app in the background asks for attention")
func detectsAttention() {
    #expect(Attention.wants(old: nil, new: "1", isActive: false))
    #expect(Attention.wants(old: "1", new: "2", isActive: false))
    #expect(!Attention.wants(old: "2", new: "2", isActive: false))
    #expect(!Attention.wants(old: nil, new: "1", isActive: true))
    #expect(!Attention.wants(old: "1", new: nil, isActive: false))
    #expect(!Attention.wants(old: "1", new: "", isActive: false))
}

@Test("A minimized app keeps its app icon, even when its window turns into a dialog")
func keepsMinimizedWindows() {
    #expect(WindowRule.counts(subrole: WindowRule.standard, isMinimized: false, countedBefore: false))
    #expect(WindowRule.counts(subrole: WindowRule.standard, isMinimized: true, countedBefore: false))
    // WhatsApp reports its minimized main window as a dialog.
    #expect(WindowRule.counts(subrole: WindowRule.dialog, isMinimized: true, countedBefore: false))
    // An open dialog, a sheet, or a desktop is not a window of its own.
    #expect(!WindowRule.counts(subrole: WindowRule.dialog, isMinimized: false, countedBefore: false))
    #expect(!WindowRule.counts(subrole: nil, isMinimized: false, countedBefore: false))
    // A window that counted keeps counting while it exists, whatever it says now.
    #expect(WindowRule.counts(subrole: "AXUnknown", isMinimized: true, countedBefore: true))
}

@Test("An app that refuses Accessibility shows its real windows, not its helper windows")
func countsWindowServerWindows() {
    #expect(WindowRule.counts(layer: 0, alpha: 1, size: CGSize(width: 1454, height: 972)))
    // Claude keeps title bar strips, a 64 pt square, and overlays on other layers.
    #expect(!WindowRule.counts(layer: 0, alpha: 1, size: CGSize(width: 1920, height: 30)))
    #expect(!WindowRule.counts(layer: 0, alpha: 1, size: CGSize(width: 64, height: 64)))
    #expect(!WindowRule.counts(layer: 1000, alpha: 1, size: CGSize(width: 1920, height: 1080)))
    #expect(!WindowRule.counts(layer: 0, alpha: 0, size: CGSize(width: 800, height: 600)))
}

@Test("A window that ignores a nudge is asked again, a few times")
func asksAgainAfterARefusedNudge() {
    let under = CGRect(x: 0, y: 30, width: 1920, height: 1050)
    let clear = CGRect(x: 0, y: 30, width: 1920, height: 1002)
    #expect(Nudge.settles(clear, limit: 1032, tries: 1))
    #expect(!Nudge.settles(under, limit: 1032, tries: 1))
    #expect(!Nudge.settles(under, limit: 1032, tries: Nudge.tries - 1))
    // A window that will not move is left alone in the end.
    #expect(Nudge.settles(under, limit: 1032, tries: Nudge.tries))
}

@Test("An icon that fills its whole picture is told apart from one with Apple's shape")
func iconShape() {
    // 8 by 8: solid everywhere.
    let full = [UInt8](repeating: 255, count: 64)
    #expect(IconShape.fillsItsPicture(alpha: full, side: 8))
    // Rounded: the corners are clear.
    var rounded = full
    for corner in [0, 7, 56, 63] { rounded[corner] = 0 }
    #expect(!IconShape.fillsItsPicture(alpha: rounded, side: 8))
    #expect(!IconShape.fillsItsPicture(alpha: [], side: 8))

    // Solid art 4 wide and 6 high inside a faint shadow.
    var alpha = [UInt8](repeating: 40, count: 64)
    for y in 1..<7 { for x in 2..<6 { alpha[y * 8 + x] = 255 } }
    let box = IconShape.artBox(alpha: alpha, side: 8)
    #expect(box?.left == 2 && box?.top == 1 && box?.width == 4 && box?.height == 6)
    #expect(IconShape.artBox(alpha: [UInt8](repeating: 0, count: 64), side: 8) == nil)
}

@Test("Chromium browsers and their other builds have profiles; their web apps do not")
func knowsProfileBrowsers() {
    #expect(BrowserProfiles.hasProfiles("com.microsoft.edgemac"))
    #expect(BrowserProfiles.hasProfiles("com.microsoft.edgemac.Beta"))
    #expect(BrowserProfiles.hasProfiles("com.google.Chrome.canary"))
    #expect(BrowserProfiles.hasProfiles("net.imput.helium"))
    #expect(!BrowserProfiles.hasProfiles("com.apple.Safari"))
    #expect(!BrowserProfiles.hasProfiles("com.microsoft.edgemacx"))
    #expect(!BrowserProfiles.hasProfiles("com.microsoft.edgemac.app.abcdef"))
}

// MARK: - Browser profiles

private let edge = "com.microsoft.edgemac"

private func browserWindow(_ id: UInt32, _ profile: String?, minimized: Bool = false) -> WindowInfo {
    WindowInfo(id: id, pid: 9, bundleID: edge, isMinimized: minimized, profile: profile)
}

private func button(_ role: String, _ classes: String, _ label: String) -> ToolbarButton {
    ToolbarButton(role: role, classes: classes.split(separator: " ").map(String.init), label: label)
}

/// Edge 2026-12, English, as `Rebar --windows` recorded it on the user's Mac.
private let edgeEnglish = [
    button("AXButton", "BackForwardButton", "Back"),
    button("AXButton", "ReloadButton", "Refresh"),
    button("AXButton", "HomeButton", "Home"),
    button("AXPopUpButton", "ToolbarActionView", "Proton Pass: Free Password Manager\nNo access needed"),
    button("AXPopUpButton", "EdgeExtensionsHubButton", "Extensions"),
    button("AXButton", "EdgeAvatarToolbarButton", "Work Profile"),
    button("AXButton", "BrowserAppMenuButton", "Settings and more"),
    button("AXButton", "EdgeCopilotToolbarLabelButton", "Chat"),
    button("AXPopUpButton", "BookmarkFolderButton", "Projects"),
]

/// The same toolbar with Edge in Dutch: only the labels change. Built from
/// the English recording, not recorded.
private let edgeDutch = [
    button("AXButton", "BackForwardButton", "Vorige"),
    button("AXButton", "ReloadButton", "Vernieuwen"),
    button("AXPopUpButton", "EdgeExtensionsHubButton", "Extensies"),
    button("AXButton", "HubToggleToolbarButton", "Favorieten"),
    button("AXButton", "EdgeAvatarToolbarButton", "Profiel Persoonlijk"),
    button("AXButton", "BrowserAppMenuButton", "Instellingen en meer"),
]

/// Chrome, from Chromium's view class names. Built, not recorded.
private let chrome = [
    button("AXButton", "BackForwardButton", "Back"),
    button("AXButton", "ReloadButton", "Reload"),
    button("AXPopUpButton", "ExtensionsToolbarButton", "Extensions"),
    button("AXButton", "AvatarToolbarButton", "Work"),
    button("AXButton", "BrowserAppMenuButton", "Chrome"),
]

@Test("The profile button is found by its view class, in any language")
func findsProfileButton() {
    #expect(BrowserProfiles.profile(in: edgeEnglish) == "Work Profile")
    #expect(BrowserProfiles.profile(in: edgeDutch) == "Profiel Persoonlijk")
    #expect(BrowserProfiles.profile(in: chrome) == "Work")
    #expect(BrowserProfiles.profile(in: Array(edgeEnglish.prefix(3))) == nil)
    #expect(BrowserProfiles.profile(in: [button("AXButton", "EdgeAvatarToolbarButton", "  ")]) == nil)
}

@Test("A window's profile is read until found, a few times at most, then kept")
func readsProfileOnce() {
    #expect(BrowserProfiles.shouldRead(known: false, tries: 0))
    #expect(BrowserProfiles.shouldRead(known: false, tries: BrowserProfiles.tries - 1))
    #expect(!BrowserProfiles.shouldRead(known: false, tries: BrowserProfiles.tries))
    #expect(!BrowserProfiles.shouldRead(known: true, tries: 0))
}

@Test("A browser's windows make one app icon per profile, in the order profiles first showed")
func splitsProfiles() {
    let windows = [browserWindow(1, "Personal Profile"), browserWindow(2, "Work Profile"),
                   browserWindow(3, "Personal Profile"), window(4, "a")]
    let firstSeen = Taskbar.firstSeen(previous: [], windows: windows)
    let entries = Taskbar.entries(pinned: [], firstSeen: firstSeen, windows: windows, activeBundleID: "a")
    #expect(entries.map(\.id) == ["\(edge)#Personal Profile", "\(edge)#Work Profile", "a"])
    #expect(entries.map(\.bundleID) == [edge, edge, "a"])
    #expect(entries[0].profile == "Personal Profile")
    #expect(entries[0].windows.map(\.id) == [1, 3])
    #expect(entries[1].windows.map(\.id) == [2])
}

@Test("A browser window with no readable profile joins the browser's own icon")
func unknownProfileJoinsBrowser() {
    let windows = [browserWindow(1, "Work Profile"), browserWindow(2, nil)]
    let entries = Taskbar.entries(pinned: [], firstSeen: [], windows: windows, activeBundleID: nil)
    #expect(Set(entries.map(\.id)) == [edge, "\(edge)#Work Profile"])
    #expect(entries.first { $0.id == edge }?.profile == nil)
    #expect(entries.first { $0.id == edge }?.windows.map(\.id) == [2])
}

@Test("The active indicator goes to the profile of the browser's front window")
func activeProfile() {
    let windows = [browserWindow(2, "Work Profile"), browserWindow(1, "Personal Profile")]
    let entries = Taskbar.entries(pinned: [], firstSeen: [], windows: windows, activeBundleID: edge)
    #expect(entries.filter(\.isActive).map(\.id) == ["\(edge)#Work Profile"])
    #expect(entries.allSatisfy { $0.isRunning })
}

@Test("Profile icons keep their place and can be dragged like app icons")
func profileOrder() {
    let windows = [browserWindow(1, "Work Profile"), browserWindow(2, "Personal Profile"), window(3, "a")]
    let order = Taskbar.order(previous: [], pinned: [], windows: windows)
    #expect(order == ["\(edge)#Work Profile", "\(edge)#Personal Profile", "a"])
    let moved = Taskbar.moved(order, "\(edge)#Personal Profile", to: 0)
    #expect(moved == ["\(edge)#Personal Profile", "\(edge)#Work Profile", "a"])
    let closed = Taskbar.order(previous: moved, pinned: [], windows: Array(windows.dropFirst()))
    #expect(closed == ["\(edge)#Personal Profile", "a"])
}

@Test("A secondary taskbar splits profiles too, and the active profile follows the front window anywhere")
func secondaryProfiles() {
    let main = CGRect(x: 0, y: 0, width: 1000, height: 800)
    let other = CGRect(x: 1000, y: 0, width: 1000, height: 800)
    var work = browserWindow(1, "Work Profile")
    work.frame = CGRect(x: 100, y: 100, width: 400, height: 300)
    var personal = browserWindow(2, "Personal Profile")
    personal.frame = CGRect(x: 1100, y: 100, width: 400, height: 300)
    let entries = Taskbar.secondaryEntries(display: 1, displays: [main, other], pinned: [], firstSeen: [],
                                           windows: [work, personal], activeBundleID: edge)
    #expect(entries.map(\.id) == ["\(edge)#Personal Profile"])
    #expect(entries.allSatisfy { !$0.isActive })
}

@Test("A new window in a profile first brings that profile's front window forward")
func newWindowInProfile() {
    let work = AppEntry(bundleID: edge, profile: "Work Profile",
                        windows: [browserWindow(5, "Work Profile", minimized: true), browserWindow(6, "Work Profile")])
    #expect(Click.newWindowTarget(work) == 6)
    let hidden = AppEntry(bundleID: edge, profile: "Work Profile", windows: [browserWindow(5, "Work Profile", minimized: true)])
    #expect(Click.newWindowTarget(hidden) == 5)
    #expect(Click.newWindowTarget(AppEntry(bundleID: "a", windows: [window(1, "a")])) == nil)
}

@Test("A browser quits only when the last window of all its profiles has closed")
func profilesKeepBrowserRunning() {
    let open = QuitRule.windowsByApp([browserWindow(1, "Work Profile"), browserWindow(2, "Personal Profile"), window(3, "a")])
    #expect(open[9] == 2)
    let workClosed = QuitRule.windowsByApp([browserWindow(2, "Personal Profile")])
    let candidate = QuitCandidate(hadWindow: true, windowsHere: workClosed[9] ?? 0, windowsElsewhere: 0, isKept: false, emptyFor: 10)
    #expect(!QuitRule.shouldQuit(candidate))
    let allClosed = QuitRule.windowsByApp([])
    #expect(QuitRule.shouldQuit(QuitCandidate(hadWindow: true, windowsHere: allClosed[9] ?? 0, windowsElsewhere: 0, isKept: false, emptyFor: 10)))
}

@Test("A browser's badge and attention show on its first icon only")
func badgeOnFirstProfile() {
    let windows = [browserWindow(1, "Work Profile"), browserWindow(2, "Personal Profile"), window(3, "a")]
    let entries = Taskbar.entries(pinned: [], firstSeen: Taskbar.firstSeen(previous: [], windows: windows),
                                  windows: windows, activeBundleID: nil)
    #expect(Taskbar.badgeIcons(entries) == ["\(edge)#Work Profile", "a"])
}

/// Edge's menu bar on the user's Mac, 2026-12, with History shortened.
private let edgeMenus: [[String]] = [
    ["About Microsoft Edge", "Settings", "Quit Microsoft Edge"],
    ["New Tab", "New Window", "New InPrivate Window", "Close Window"],
    ["Show Full History", "Work - Outlook", "Personal finance tips", "Recently Closed"],
    ["Personal", "Work", "", "Manage Profile Settings"],
    ["Minimize", "Zoom"],
]

@Test("A profile is found in the browser's profiles menu by its name, not by the menu's title")
func findsProfileMenuItem() {
    let labels = ["Work Profile", "Personal Profile"]
    #expect(BrowserProfiles.menuItem(for: "Work Profile", labels: labels, menus: edgeMenus)! == (3, 1))
    #expect(BrowserProfiles.menuItem(for: "Personal Profile", labels: labels, menus: edgeMenus)! == (3, 0))
    // With one profile known, the shortest menu that names it wins over History.
    #expect(BrowserProfiles.menuItem(for: "Work Profile", labels: [], menus: edgeMenus)! == (3, 1))
    #expect(BrowserProfiles.menuItem(for: "School Profile", labels: labels, menus: edgeMenus) == nil)
}

@Test("A pinned profile with no window keeps its icon, its app, and its profile")
func pinnedProfileClosed() {
    let work = AppEntry.iconID(bundleID: edge, profile: "Work Profile")
    #expect(AppEntry.parts(of: work) == (edge, "Work Profile"))
    #expect(AppEntry.parts(of: edge) == (edge, nil))
    let entries = Taskbar.entries(pinned: [work], firstSeen: [], windows: [browserWindow(2, "Personal Profile")], activeBundleID: nil)
    #expect(entries.map(\.id) == [work, "\(edge)#Personal Profile"])
    #expect(entries[0].bundleID == edge && entries[0].profile == "Work Profile" && !entries[0].isRunning && entries[0].isPinned)
}

@Test("A browser pinned before profiles becomes the pin of the profile in front")
func migratesBrowserPin() {
    let windows = [browserWindow(2, "Personal Profile"), browserWindow(1, "Work Profile"), window(3, "a")]
    #expect(Taskbar.migratedPins(["a", edge], windows: windows) == ["a", "\(edge)#Personal Profile"])
    #expect(Taskbar.migratedPins([edge], windows: [window(3, "a")]) == [edge])
    #expect(Taskbar.migratedPins([edge, "\(edge)#Personal Profile"], windows: windows) == ["\(edge)#Personal Profile"])
    #expect(Taskbar.migratedPins(["com.apple.Safari"], windows: windows) == ["com.apple.Safari"])
}

@Test("With profiles merged, pinned profiles show as one pin of their browser")
func mergesPinnedProfiles() {
    let pins = ["a", "\(edge)#Work Profile", "\(edge)#Personal Profile", edge]
    #expect(Taskbar.mergedPins(pins) == ["a", edge])
    #expect(Taskbar.mergedPins(["a", "b"]) == ["a", "b"])
    let windows = [browserWindow(1, nil), browserWindow(2, nil)]
    let merged = Taskbar.mergedPins(pins)
    let order = Taskbar.order(previous: [], pinned: merged, windows: windows)
    let entries = Taskbar.entries(order: order, pinned: Set(merged), windows: windows, activeBundleID: edge)
    #expect(entries.map(\.id) == ["a", edge])
    #expect(entries.last?.windows.count == 2 && entries.last?.isPinned == true && entries.last?.profile == nil)
}

@Test("Dragging app icons while profiles are merged keeps every pinned profile")
func reordersMergedPins() {
    let pins = ["a", "\(edge)#Work Profile", "b", "\(edge)#Personal Profile"]
    #expect(Taskbar.reorderedPins(pins, order: [edge, "a", "b"], merged: true)
            == ["\(edge)#Work Profile", "\(edge)#Personal Profile", "a", "b"])
    #expect(Taskbar.reorderedPins(["a", "b"], order: ["b", "c", "a"], merged: false) == ["b", "a"])
}

@Test("Profiles are read only for browsers, and only while they have their own icons")
func readsProfilesOnlyWhenSeparate() {
    #expect(BrowserProfiles.readsProfiles(of: edge, separate: true))
    #expect(!BrowserProfiles.readsProfiles(of: edge, separate: false))
    #expect(!BrowserProfiles.readsProfiles(of: "com.apple.Safari", separate: true))
}

@Test("A profile's short name drops the words all of the browser's profile labels share")
func profileNames() {
    let labels = ["Work Profile", "Personal Profile"]
    #expect(BrowserProfiles.name(of: "Work Profile", among: labels) == "Work")
    #expect(BrowserProfiles.name(of: "Personal Profile", among: labels) == "Personal")
    #expect(BrowserProfiles.name(of: "Profiel Werk", among: ["Profiel Werk", "Profiel Thuis"]) == "Werk")
    #expect(BrowserProfiles.name(of: "Work Profile", among: ["Work Profile"]) == "Work Profile")
    #expect(BrowserProfiles.name(of: "Work", among: ["Work", "Work Profile"]) == "Work")
    #expect(BrowserProfiles.letter(of: "work") == "W")
    #expect(BrowserProfiles.letter(of: "") == "")
}

@Test("Two profiles of a browser get different mark colors, and a saved color stays")
func profileMarkColors() {
    let first = BrowserProfiles.marks(for: ["Work Profile", "Personal Profile"], saved: [:], colors: 6)
    #expect(first == ["Work Profile": 0, "Personal Profile": 1])
    let later = BrowserProfiles.marks(for: ["Personal Profile"], saved: first, colors: 6)
    #expect(later["Personal Profile"] == 1)
    let third = BrowserProfiles.marks(for: ["School Profile"], saved: ["Personal Profile": 1], colors: 6)
    #expect(third["School Profile"] == 0)
    let full = BrowserProfiles.marks(for: ["C"], saved: ["A": 0, "B": 1], colors: 2)
    #expect(full["C"] != nil)
}

@Test("A profile's picture is the middle of a square profile button, or the start of a wide one")
func profilePictureRect() {
    // Edge: a 32 pt square button with a 23 pt picture in its middle.
    let edgeButton = CGRect(x: 100, y: 40, width: 32, height: 32)
    let picture = BrowserProfiles.pictureRect(in: edgeButton)
    #expect(picture.width == 22 && picture.height == 22)
    #expect(abs(picture.midX - edgeButton.midX) <= 0.5 && abs(picture.midY - edgeButton.midY) <= 0.5)
    #expect(edgeButton.contains(picture))
    // Chrome with the profile's name: the picture sits at the button's start.
    let chromeButton = CGRect(x: 100, y: 40, width: 90, height: 28)
    let chromePicture = BrowserProfiles.pictureRect(in: chromeButton)
    #expect(chromePicture.midX < chromeButton.minX + 20 && chromeButton.contains(chromePicture))
    #expect(BrowserProfiles.isProfileButton(classes: ["EdgeAvatarToolbarButton"]))
    #expect(!BrowserProfiles.isProfileButton(classes: ["BrowserAppMenuButton"]))
}

@Test("A profile's picture is taken once per run, with a few tries")
func profilePictureTries() {
    #expect(BrowserProfiles.takesPicture(taken: false, tries: 0))
    #expect(!BrowserProfiles.takesPicture(taken: true, tries: 0))
    #expect(!BrowserProfiles.takesPicture(taken: false, tries: BrowserProfiles.pictureTries))
}

@Test("Minimizing a browser profile window hands focus to the app behind it, not another profile further back")
func nextWindowAfterMinimize() {
    let personal = browserWindow(10, "Personal Profile") // pid 9
    let appB = WindowInfo(id: 20, pid: 2, bundleID: "com.apple.mail")
    let appC = WindowInfo(id: 25, pid: 3, bundleID: "com.apple.Terminal")
    let work = browserWindow(30, "Work Profile") // pid 9
    let terminal1 = WindowInfo(id: 40, pid: 3, bundleID: "com.apple.Terminal")
    let terminal2 = WindowInfo(id: 41, pid: 3, bundleID: "com.apple.Terminal")

    // Edge Personal -> App B -> Edge Work: minimizing Personal keeps App B in front.
    let interleaved = [personal, appB, work]
    #expect(Minimize.nextWindow(after: personal.id, in: interleaved)?.id == appB.id)
    // With another app between App B and Edge Work, App B still takes focus.
    #expect(Minimize.nextWindow(after: personal.id, in: [personal, appB, appC, work])?.id == appB.id)
    // Any multi-window app interleaved with another app behaves the same way.
    #expect(Minimize.nextWindow(after: terminal1.id, in: [terminal1, appB, terminal2])?.id == appB.id)
    // Edge Personal -> Edge Work -> App B: Work really was directly behind Personal.
    #expect(Minimize.nextWindow(after: personal.id, in: [personal, work, appB]) == nil)
    // No second open window of Edge: macOS already hands focus to App B.
    #expect(Minimize.nextWindow(after: personal.id, in: [personal, appB]) == nil)
    // Only open window: nothing behind it.
    #expect(Minimize.nextWindow(after: personal.id, in: [personal]) == nil)
    // Minimizing an inactive window behind App C does not steal focus from App C.
    #expect(Minimize.nextWindow(after: personal.id, in: [appC, personal, appB, work]) == nil)

    // Ordering drops minimized windows, ignores unknown window server ids, and tolerates duplicates.
    let hiddenWork = browserWindow(30, "Work Profile", minimized: true)
    let ordered = Minimize.ordered([work, appB, personal, personal], by: [999, personal.id, 888, appB.id, work.id])
    #expect(ordered.map(\.id) == [personal.id, appB.id, work.id])
    let withHidden = Minimize.ordered([hiddenWork, appB, personal], by: [personal.id, appB.id, hiddenWork.id])
    #expect(withHidden.map(\.id) == [personal.id, appB.id])
    #expect(Minimize.nextWindow(after: personal.id, in: withHidden) == nil)

    // Detecting when another window of the minimized process still landed ahead of App B.
    #expect(Minimize.obscured(appB.id, by: personal.pid, in: [work, appB]))
    #expect(!Minimize.obscured(appB.id, by: personal.pid, in: [appB, work]))
    #expect(!Minimize.obscured(appB.id, by: personal.pid, in: [appC, appB, work]))
    #expect(!Minimize.obscured(appB.id, by: personal.pid, in: [work]))
}

@Test("Yellow minimize button hit-test keeps clear of red and green buttons and yields to floating windows")
func minimizeButtonHitTest() {
    // Standard macOS traffic lights: 12x12 pt with 8 pt gaps (red at 20, yellow at 40, green at 60).
    let yellow = CGRect(x: 40, y: 14, width: 12, height: 12)
    #expect(Minimize.hitsButton(yellow, at: CGPoint(x: 46, y: 20)))
    #expect(Minimize.hitsButton(yellow, at: CGPoint(x: 38, y: 12)))
    #expect(Minimize.hitsButton(yellow, at: CGPoint(x: 53.5, y: 27.5)))
    // Red (x 20..32) and green (x 60..72) buttons must never match yellow.
    #expect(!Minimize.hitsButton(yellow, at: CGPoint(x: 32, y: 20)))
    #expect(!Minimize.hitsButton(yellow, at: CGPoint(x: 60, y: 20)))
    // A floating window over the button suppresses intercepting clicks there.
    #expect(Minimize.isButtonCovered(yellow, by: [CGRect(x: 0, y: 0, width: 200, height: 150)]))
    #expect(!Minimize.isButtonCovered(yellow, by: [CGRect(x: 400, y: 400, width: 200, height: 150)]))
    #expect(!Minimize.isButtonCovered(yellow, by: []))
}
