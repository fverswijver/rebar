import AppKit
import Observation
import WindifyBarKit

/// Start's state: whether it is open, what is pinned, what Recommended and
/// All show, and what a click does.
@Observable
final class StartModel {
    /// How All is shown.
    enum AllView: String, CaseIterable, Identifiable {
        case category, grid, list

        var id: String { rawValue }
        var title: String {
            switch self {
            case .category: "Category"
            case .grid: "Grid"
            case .list: "List"
            }
        }
    }

    /// The small menus inside Start.
    enum Menu { case account, power, view }
    /// Where the page is scrolled to when it is told to move.
    enum Scroll { case top, all }

    /// The display Start is open on, or nil while it is closed.
    private(set) var display: UInt32?
    var isOpen: Bool { display != nil }
    /// Where the page was last told to scroll, and a count that changes with every request.
    private(set) var scrollPlace = Scroll.top
    private(set) var scrollRequests = 0

    private(set) var pinned: [String]
    var showsAllPinned: Bool { didSet { defaults.set(showsAllPinned, forKey: "start.showAllPinned") } }
    var view: AllView { didSet { defaults.set(view.rawValue, forKey: "start.view") } }
    private(set) var apps: [LibraryApp] = [] {
        didSet {
            groups = AppLibrary.groups(apps)
            sections = AppLibrary.sections(apps)
        }
    }
    /// All by category and by letter, sorted once when the apps change, not each time a view is drawn.
    private(set) var groups: [AppLibrary.Group] = []
    private(set) var sections: [AppLibrary.LetterSection] = []
    private(set) var files: [RecentFile] = []
    private var removed: [String: Date]
    /// The category whose apps All is showing, in Category view.
    var openCategory: String?
    var menu: Menu?
    /// The user has not been asked yet to let WindifyBar see their document folders.
    private(set) var needsFolderAccess: Bool
    /// macOS did not let WindifyBar send the last power or account command.
    private(set) var commandDenied = false

    /// The pinned app being dragged, and how far it sits from its place.
    private(set) var dragging: String?
    private(set) var dragOffset = CGSize.zero
    @ObservationIgnored private var dragStart = 0
    @ObservationIgnored private var beforeDrag: [String] = []
    @ObservationIgnored private var dragInside = true
    @ObservationIgnored private var didDrag = false

    /// Start was open when the mouse went down, so that click on the Start button only closes it.
    @ObservationIgnored var wasOpenAtMouseDown = false
    @ObservationIgnored let source: StartSource
    @ObservationIgnored let system: SystemActing
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored var openApp: (String) -> Void = { _ in }
    @ObservationIgnored var willOpen: () -> Void = {}
    @ObservationIgnored var isInstalled: (String) -> Bool = { AppCatalog.shared.isInstalled($0) }

    init(source: StartSource, system: SystemActing, taskbarPins: [String], defaults: UserDefaults = TaskbarSettings.shared.defaults) {
        self.source = source
        self.system = system
        self.defaults = defaults
        pinned = defaults.stringArray(forKey: "start.pinned") ?? StartPins.initial(taskbar: taskbarPins)
        showsAllPinned = defaults.bool(forKey: "start.showAllPinned")
        view = AllView(rawValue: defaults.string(forKey: "start.view") ?? "") ?? .category
        removed = defaults.dictionary(forKey: "start.removed") as? [String: Date] ?? [:]
        needsFolderAccess = source.needsFolderAccess
        // The apps are read ahead of time, so the first open shows them at once.
        Task { await refresh() }
    }

    // MARK: - Open and close

    func toggle(on display: UInt32) {
        // The mouse-down that led to this click already closed Start.
        if wasOpenAtMouseDown {
            wasOpenAtMouseDown = false
            return
        }
        if self.display == display { close() } else { open(on: display) }
    }

    func open(on display: UInt32) {
        guard TaskbarSettings.shared.showStartButton else { return }
        willOpen()
        menu = nil
        openCategory = nil
        scroll(to: .top)
        self.display = display
        Task { await refresh() }
    }

    func scroll(to place: Scroll) {
        scrollPlace = place
        scrollRequests += 1
    }

    func close() {
        guard isOpen else { return }
        endDrag()
        menu = nil
        display = nil
    }

    /// Reads the apps and the recent files again, so both are up to date each time Start opens.
    func refresh() async {
        let nextApps = await source.apps()
        if nextApps != apps {
            apps = nextApps
            warmIcons()
        }
        if needsFolderAccess != source.needsFolderAccess { needsFolderAccess = source.needsFolderAccess }
        let nextFiles = TaskbarSettings.shared.showRecommended ? await source.recentFiles() : []
        if nextFiles != files {
            // Start is already showing the old list: the new one waits for its icons.
            await IconPictures.shared.warm(nextFiles.map { .file($0.path) }, sizes: [Win11.startRowIcon], dark: isDark)
            files = nextFiles
        }
    }

    /// The look Start is drawn in.
    private var isDark: Bool {
        let appearance = TaskbarSettings.shared.appearance.nsAppearance ?? NSApp.effectiveAppearance
        return appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
    }

    /// Draws every app's icon ahead of time, off the main thread, in each
    /// size Start shows it in: what is on the first page comes first.
    private func warmIcons() {
        let dark = isDark
        let first = shownPinned.map(IconPictures.Source.app)
        let all = apps.map { IconPictures.Source.app($0.bundleID) }
        Task(priority: .utility) {
            await IconPictures.shared.warm(first, sizes: [Win11.startTileIcon], dark: dark)
            await IconPictures.shared.warm(all, sizes: [Win11.startCategoryIcon, Win11.startCategoryMini, Win11.startRowIcon], dark: dark)
            await IconPictures.shared.warm(all, sizes: [Win11.startTileIcon, Win11.startListIcon], dark: dark)
        }
    }

    /// Asks macOS to let WindifyBar see Desktop, Documents, and Downloads, then looks again.
    func allowFiles() async {
        await source.askForFolders()
        await refresh()
    }

    // MARK: - Pinned

    /// The pinned apps that are still installed.
    var shownPinned: [String] { StartPins.shown(pinned, isInstalled: isInstalled) }

    func isPinned(_ bundleID: String) -> Bool { pinned.contains(bundleID) }

    func pin(_ bundleID: String) {
        save(StartPins.adding(bundleID, to: pinned))
    }

    func unpin(_ bundleID: String) {
        save(StartPins.removing(bundleID, from: pinned))
    }

    private func save(_ next: [String]) {
        if next != pinned { pinned = next }
        defaults.set(next, forKey: "start.pinned")
    }

    /// Moves the dragged app as the pointer crosses the other tiles. `count`
    /// is how many tiles show; a drag that leaves the grid puts the app back.
    func drag(_ bundleID: String, translation: CGSize, inside: Bool, columns: Int, count: Int) {
        let shown = shownPinned
        if dragging != bundleID {
            guard let index = shown.firstIndex(of: bundleID) else { return }
            dragging = bundleID
            dragStart = index
            beforeDrag = pinned
            didDrag = true
            menu = nil
        }
        dragInside = inside
        let tile = Win11.startTile
        let target = inside ? StartLayout.dropIndex(from: dragStart, translation: translation, columns: columns, tile: tile, count: count)
                            : dragStart
        let start = StartPins.shown(beforeDrag, isInstalled: isInstalled)
        let hidden = beforeDrag.filter { !start.contains($0) }
        let next = StartPins.moving(bundleID, to: target, in: start) + hidden
        if next != pinned { pinned = next }
        let from = StartLayout.origin(of: dragStart, columns: columns, tile: tile)
        let to = StartLayout.origin(of: target, columns: columns, tile: tile)
        dragOffset = CGSize(width: translation.width - (to.x - from.x), height: translation.height - (to.y - from.y))
    }

    func endDrag() {
        guard dragging != nil else { return }
        dragging = nil
        dragOffset = .zero
        save(dragInside ? pinned : beforeDrag)
        dragInside = true
        Task {
            try? await Task.sleep(for: .milliseconds(300))
            didDrag = false
        }
    }

    // MARK: - Apps

    /// Opens the app, or brings it to the front when it is running, and closes Start.
    func launch(_ bundleID: String) {
        // The mouse-up that ends a drag is not a click.
        guard !didDrag else { return }
        close()
        openApp(bundleID)
    }


    // MARK: - Recommended

    var recommended: [Recommended.Item] {
        guard TaskbarSettings.shared.showRecommended else { return [] }
        return Recommended.items(files: files, apps: apps, removed: removed, now: source.now)
    }

    func open(_ file: RecentFile) {
        close()
        system.open(file: file.path)
    }

    func reveal(_ file: RecentFile) {
        close()
        system.reveal(file: file.path)
    }

    /// The file stays out of Recommended until it is opened again.
    func remove(_ file: RecentFile) {
        removed[file.path] = source.now
        // Files that fell off the list long ago need no entry.
        let cutoff = source.now.addingTimeInterval(-60 * 86400)
        removed = removed.filter { $0.value > cutoff }
        defaults.set(removed, forKey: "start.removed")
    }

    // MARK: - Account and power

    func toggle(_ next: Menu) {
        menu = menu == next ? nil : next
    }

    func run(_ command: SystemCommand) {
        close()
        Task { commandDenied = !(await system.perform(command)) }
    }
}
