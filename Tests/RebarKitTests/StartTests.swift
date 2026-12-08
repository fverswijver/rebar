import CoreGraphics
import Foundation
import Testing
@testable import RebarKit

@Test("Start begins with the taskbar's pins, and its pins are their own list")
func startPins() {
    #expect(StartPins.initial(taskbar: ["a", "b", "a"]) == ["a", "b"])
    #expect(StartPins.adding("c", to: ["a", "b"]) == ["a", "b", "c"])
    #expect(StartPins.adding("a", to: ["a", "b"]) == ["a", "b"])
    #expect(StartPins.removing("a", from: ["a", "b"]) == ["b"])
    #expect(StartPins.shown(["a", "gone", "b"]) { $0 != "gone" } == ["a", "b"])
}

@Test("Dropping a pinned app inserts it there and keeps the order of the others")
func movesPins() {
    #expect(StartPins.moving("d", to: 1, in: ["a", "b", "c", "d"]) == ["a", "d", "b", "c"])
    #expect(StartPins.moving("a", to: 9, in: ["a", "b", "c"]) == ["b", "c", "a"])
    #expect(StartPins.moving("x", to: 0, in: ["a", "b"]) == ["a", "b"])
}

@Test("Two rows of pinned apps follow the width of Start")
func pinnedRows() {
    #expect(StartLayout.columns(width: 832, margin: 32, tile: 96) == 8)
    #expect(StartLayout.columns(width: 640, margin: 32, tile: 96) == 6)
    #expect(StartLayout.collapsedCount(columns: 8) == 16)
    #expect(!StartLayout.needsShowAll(count: 16, columns: 8))
    #expect(StartLayout.needsShowAll(count: 17, columns: 8))
}

@Test("A dragged tile lands on the place under it, inside the grid")
func dropsTiles() {
    let tile = CGSize(width: 96, height: 84)
    #expect(StartLayout.dropIndex(from: 0, translation: CGSize(width: 200, height: 0), columns: 8, tile: tile, count: 12) == 2)
    #expect(StartLayout.dropIndex(from: 2, translation: CGSize(width: 0, height: 90), columns: 8, tile: tile, count: 12) == 10)
    // Past the last tile of a short second row: the last place.
    #expect(StartLayout.dropIndex(from: 7, translation: CGSize(width: 0, height: 90), columns: 8, tile: tile, count: 12) == 11)
    #expect(StartLayout.dropIndex(from: 3, translation: CGSize(width: -900, height: -900), columns: 8, tile: tile, count: 12) == 0)
    #expect(StartLayout.origin(of: 9, columns: 8, tile: tile) == CGPoint(x: 96, y: 84))
}

@Test("The Start button counts as one more cell of the centered group")
func centersWithStartButton() {
    let without = StartLayout.groupWidth(apps: 5, startButton: false, cell: 40, gap: 4)
    let with = StartLayout.groupWidth(apps: 5, startButton: true, cell: 40, gap: 4)
    #expect(without == 216)
    #expect(with == 260)
    // Still centered, and still clear of the widgets.
    #expect(WidgetLayout.iconsLeft(bar: 1000, icons: with, widgets: 0, gap: 8) == 370)
    #expect(WidgetLayout.iconsLeft(bar: 1000, icons: with, widgets: 400, gap: 8) == 332)
    #expect(StartLayout.groupWidth(apps: 0, startButton: true, cell: 40, gap: 4) == 40)
}

@Test("Recommended lists the user's own files: no apps, folders, Library, or hidden places")
func listsOwnFiles() {
    let home = "/Users/me"
    #expect(Recommended.isListed(path: "/Users/me/Documents/Plan.pages", home: home, isFolder: false, isApp: false))
    #expect(!Recommended.isListed(path: "/Users/me/Documents", home: home, isFolder: true, isApp: false))
    #expect(!Recommended.isListed(path: "/Users/me/Applications/Tool.app", home: home, isFolder: false, isApp: true))
    #expect(!Recommended.isListed(path: "/Users/me/Library/Mail/x.emlx", home: home, isFolder: false, isApp: false))
    #expect(!Recommended.isListed(path: "/Users/me/.config/tool/settings.json", home: home, isFolder: false, isApp: false))
    #expect(!Recommended.isListed(path: "/Users/me/Apps/Tool.app/Contents/Info.plist", home: home, isFolder: false, isApp: false))
    #expect(!Recommended.isListed(path: "/Applications/Notes.txt", home: home, isFolder: false, isApp: false))
}

@Test("Recommended shows two new apps at most, then the six latest files less those")
func picksRecommended() {
    let now = Date(timeIntervalSince1970: 1_800_000_000)
    func file(_ name: String, _ hoursAgo: Double) -> RecentFile {
        RecentFile(path: "/Users/me/\(name)", lastUsed: now.addingTimeInterval(-hoursAgo * 3600))
    }
    func app(_ id: String, _ daysAgo: Double?) -> LibraryApp {
        LibraryApp(bundleID: id, name: id, added: daysAgo.map { now.addingTimeInterval(-$0 * 86400) })
    }
    let files = (1...8).map { file("f\($0)", Double($0)) }.reversed()
    let apps = [app("old", 30), app("new1", 3), app("new2", 1), app("new3", 5), app("unknown", nil)]
    let items = Recommended.items(files: Array(files), apps: apps, removed: [:], now: now)
    #expect(items.map(\.id) == ["app:new2", "app:new1", "file:/Users/me/f1", "file:/Users/me/f2", "file:/Users/me/f3", "file:/Users/me/f4"])
    let none = Recommended.items(files: Array(files), apps: [], removed: [:], now: now)
    #expect(none.count == 6 && none.first?.id == "file:/Users/me/f1")
}

@Test("A file removed from Recommended stays out until it is opened again")
func removesRecommended() {
    let now = Date(timeIntervalSince1970: 1_800_000_000)
    let old = RecentFile(path: "/Users/me/a", lastUsed: now.addingTimeInterval(-7200))
    let removed = ["/Users/me/a": now.addingTimeInterval(-3600)]
    #expect(Recommended.items(files: [old], apps: [], removed: removed, now: now).isEmpty)
    let again = RecentFile(path: "/Users/me/a", lastUsed: now.addingTimeInterval(-60))
    #expect(Recommended.items(files: [again], apps: [], removed: removed, now: now).count == 1)
}

@Test("A recent file says when it was opened, as Windows 11 does")
func saysWhen() {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "UTC")!
    let locale = Locale(identifier: "en_GB")
    let now = calendar.date(from: DateComponents(year: 2026, month: 12, day: 7, hour: 16, minute: 0))!
    func ago(_ seconds: Double) -> String {
        Recommended.when(now.addingTimeInterval(-seconds), now: now, calendar: calendar, locale: locale)
    }
    #expect(ago(20) == "Just now")
    #expect(ago(12 * 60) == "12m ago")
    #expect(ago(2 * 3600 + 5) == "2h ago")
    #expect(ago(23 * 3600) == "23h ago")
    #expect(ago(26 * 3600) == "Yesterday at 14:00")
    #expect(ago(4 * 86400) == "3 Dec")
}

@Test("All lists every app once, grouped by category, small categories under Other")
func groupsApps() {
    func app(_ name: String, _ category: String?) -> LibraryApp {
        LibraryApp(bundleID: "id.\(name)", name: name, category: category.map { "public.app-category.\($0)" })
    }
    let apps = [app("Notes", "productivity"), app("Mail", "productivity"), app("Numbers", "business"),
                app("Chess", "board-games"), app("Xcode", "developer-tools"), app("Plain", nil),
                app("Mail", "productivity")]
    let groups = AppLibrary.groups(apps)
    #expect(groups.map(\.name) == ["Productivity", "Other"])
    #expect(groups[0].apps.map(\.name) == ["Mail", "Notes", "Numbers"])
    #expect(groups[1].apps.map(\.name) == ["Chess", "Plain", "Xcode"])
    #expect(AppLibrary.category(for: "public.app-category.utilities") == "Utilities & tools")
    #expect(AppLibrary.category(for: "something.else") == "Other")
}

@Test("Grid and List sort like the Finder, under letter headers, digits and symbols under #")
func sortsApps() {
    let apps = ["Zed", "app 10", "App 2", "1Password", "Étoile", "eBay", "_tool"].map { LibraryApp(bundleID: $0, name: $0) }
    let sections = AppLibrary.sections(apps)
    #expect(sections.map(\.letter) == ["#", "A", "E", "Z"])
    #expect(sections[0].apps.map(\.name).sorted() == ["1Password", "_tool"])
    #expect(sections[1].apps.map(\.name) == ["App 2", "app 10"])
    #expect(sections[2].apps.map(\.name) == ["eBay", "Étoile"])
}

@Test("A crowded taskbar gives up the extra Icon spacing before its cells shrink")
func iconGapFits() {
    // Roomy: the chosen spacing.
    #expect(StartLayout.iconGap(room: 900, cells: 10, cell: 40, wanted: 12, least: 4) == 12)
    // Tight: what fits, with a gap at each end.
    #expect(StartLayout.iconGap(room: 488, cells: 10, cell: 40, wanted: 12, least: 4) == 8)
    // Too tight: never under Windows 11's own gap; the cells shrink from here.
    #expect(StartLayout.iconGap(room: 300, cells: 10, cell: 40, wanted: 12, least: 4) == 4)
    #expect(StartLayout.iconGap(room: 300, cells: 0, cell: 40, wanted: 12, least: 4) == 12)
}
