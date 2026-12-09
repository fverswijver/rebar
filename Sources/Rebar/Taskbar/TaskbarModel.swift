import AppKit
import Observation
import RebarKit

/// The taskbar's state: which app icons show, and what a click does.
@Observable
final class TaskbarModel {
    /// The main taskbar's app icons: every app.
    private(set) var entries: [AppEntry] = []
    /// Each secondary taskbar's app icons, by display.
    private(set) var secondary: [UInt32: [AppEntry]] = [:]
    /// The displays with a taskbar. Frames have a top-left origin on the main display.
    var displays: [BarDisplay] = [] { didSet { if displays != oldValue { rebuild() } } }
    var mainDisplay: UInt32 { displays.first(where: \.isMain)?.id ?? 0 }
    /// Displays whose taskbar steps aside while a window covers the whole
    /// display, such as a video played full screen.
    private(set) var covered: Set<UInt32> = []
    private(set) var pinned: [String]
    @ObservationIgnored var actions: WindowActing?
    @ObservationIgnored var showPermissions: () -> Void = {}
    @ObservationIgnored var showSettings: () -> Void = {}
    /// True while a Rebar menu is open: hovering an app icon then opens no thumbnail picker.
    @ObservationIgnored var isMenuOpen: () -> Bool = { false }
    /// Shows, minimizes, and closes Rebar's own windows; `actions` does the same for every other app.
    @ObservationIgnored var ownActions: WindowActing?
    /// Called when the pointer comes onto a running app's icon, before its picker opens.
    @ObservationIgnored var willShowPicker: ([WindowInfo]) -> Void = { _ in }
    /// Every window now known, for dropping pictures of closed ones.
    var windowIDs: Set<UInt32> { Set((windows + ownWindows).map(\.id)) }

    /// False while Accessibility is not allowed: the taskbar then says so,
    /// because it cannot see or switch any window.
    var canSeeWindows = true
    /// The thumbnail picker, when it is open.
    private(set) var flyout: Flyout?
    /// The thumbnail the pointer rests on, for Peek and middle-click.
    var hoveredWindow: UInt32?
    /// Where each app icon sits in its taskbar: the middle of the cell, from the taskbar's left edge.
    @ObservationIgnored private var anchors: [String: CGFloat] = [:]
    @ObservationIgnored private var hoveredCell: String?
    @ObservationIgnored private var hoveredEntry: AppEntry?
    @ObservationIgnored private var pointerInFlyout = false
    @ObservationIgnored private var hoverTask: Task<Void, Never>?

    struct Flyout: Equatable {
        var display: UInt32
        /// The app icon's id: its app, or its browser profile.
        var iconID: String
        var anchor: CGFloat
        /// Opened by a click: stays until a window is picked, Escape, or a click elsewhere.
        var isPinned: Bool
    }

    /// The windows the open picker shows.
    var flyoutWindows: [WindowInfo] {
        guard let flyout else { return [] }
        return entries(on: flyout.display).first { $0.id == flyout.iconID }?.windows ?? []
    }

    /// The app icons of one display's taskbar.
    func entries(on display: UInt32) -> [AppEntry] {
        display == mainDisplay ? entries : secondary[display] ?? []
    }

    private func key(_ display: UInt32, _ iconID: String) -> String { "\(display)/\(iconID)" }

    /// Tells the model where an app icon sits in its taskbar.
    func setAnchor(_ middle: CGFloat, for iconID: String, on display: UInt32) {
        anchors[key(display, iconID)] = middle
    }

    private let pins: PinStore
    private var windows: [WindowInfo] = []
    /// Rebar's own open windows (Taskbar settings, Permissions), front to back.
    /// They come from the app itself, not the scanner, so they show without Accessibility.
    private var ownWindows: [WindowInfo] = []
    /// Left to right on the main taskbar. Dragging an app icon changes it.
    private var order: [String] = []
    /// Each app's unread badge, and the apps that want attention.
    private(set) var badges: [String: String] = [:]
    private(set) var attention: Set<String> = []
    /// The app icon being dragged, and how far it sits from its cell.
    private(set) var dragging: String?
    private(set) var dragOffset: CGFloat = 0
    @ObservationIgnored private var dragStart = 0
    @ObservationIgnored private var didDrag = false
    private var active: String?
    private var launching: Set<String> = []
    /// Pinned browser profiles being opened: their first window comes
    /// forward alone, leaving the browser's other profiles where they are.
    @ObservationIgnored private var arriving: Set<String> = []

    /// Profiles' pictures, for marks that show pictures instead of letters.
    let pictures = ProfilePictures(folder: Store.isOverridden ? nil : ProfilePictures.standardFolder)

    init(pins: PinStore) {
        self.pins = pins
        pinned = pins.load()
        rebuild()
    }

    /// Profiles of a browser get their own app icons (Taskbar settings).
    private var separate: Bool { TaskbarSettings.shared.separateProfiles }

    /// The pins as the taskbar shows them: while profiles share one icon, a
    /// pinned profile shows as a pin of its browser.
    private var shownPins: [String] { separate ? pinned : Taskbar.mergedPins(pinned) }

    /// Takes a fresh list of windows and the frontmost app.
    func apply(windows: [WindowInfo], active: String?) {
        // With profiles merged, a window's profile plays no part.
        self.windows = separate ? windows : windows.map { window in
            var merged = window
            merged.profile = nil
            return merged
        }
        let windows = self.windows
        self.active = active
        if let active { attention.remove(active) }
        for id in arriving {
            guard let window = windows.first(where: { $0.iconID == id }) else { continue }
            arriving.remove(id)
            acting(window.bundleID)?.focus(window)
        }
        launching.subtract(windows.map(\.iconID))
        let migrated = Taskbar.migratedPins(pinned, windows: windows)
        if separate, migrated != pinned {
            pinned = migrated
            pins.save(pinned)
        }
        rebuild()
    }

    /// Takes Rebar's own open windows, front to back.
    func apply(ownWindows next: [WindowInfo]) {
        guard next != ownWindows else { return }
        ownWindows = next
        rebuild()
    }

    /// Who acts on an app's windows: Rebar itself for its own, else `actions`.
    private func acting(_ bundleID: String) -> WindowActing? {
        bundleID == OwnWindows.bundleID ? ownActions : actions
    }

    private func rebuild() {
        rememberProfiles()
        let windows = windows + ownWindows
        order = Taskbar.order(previous: order, pinned: shownPins, windows: windows)
        let pins = Set(shownPins)
        let next = Taskbar.entries(order: order, pinned: pins, windows: windows,
                                   activeBundleID: active, launching: launching)
        if next != entries { entries = next }
        let frames = displays.map(\.frame)
        var others: [UInt32: [AppEntry]] = [:]
        for (index, display) in displays.enumerated() where !display.isMain {
            others[display.id] = Taskbar.secondaryEntries(display: index, displays: frames, order: order, pinned: pins,
                                                          windows: windows, activeBundleID: active)
        }
        if others != secondary { secondary = others }
        // The picker closes when its app has no windows left.
        if flyout != nil, flyoutWindows.isEmpty { closeFlyout() }
    }

    // MARK: - Browser profiles

    /// What a profile icon shows: the profile's short name, the letter on its
    /// mark, and the mark's color (an index into `Win11.profileMarks`).
    struct ProfileMark: Equatable {
        var name: String
        var letter: String
        var color: Int
        /// The profile's picture, when Settings shows pictures and one was taken.
        var picture: CGImage?
    }

    /// Gives each browser profile seen a lasting mark color, and keeps its
    /// label for working out the profiles' short names.
    private func rememberProfiles() {
        let settings = TaskbarSettings.shared
        for (browser, list) in Dictionary(grouping: windows.filter { $0.profile != nil }, by: \.bundleID) {
            let saved = settings.profileMarks[browser] ?? [:]
            let next = BrowserProfiles.marks(for: list.compactMap(\.profile), saved: saved, colors: Win11.profileMarks.count)
            if next != saved { settings.profileMarks[browser] = next }
        }
    }

    /// Whether this app icon shows its app's badge and attention: only the
    /// app's first icon on that taskbar does, so a browser's badge shows once.
    func showsAppState(_ entry: AppEntry, on display: UInt32) -> Bool {
        entry.profile == nil || Taskbar.badgeIcons(entries(on: display)).contains(entry.id)
    }

    /// Nil for an app's own icon.
    func profileMark(_ entry: AppEntry) -> ProfileMark? {
        guard let profile = entry.profile else { return nil }
        let known = TaskbarSettings.shared.profileMarks[entry.bundleID] ?? [:]
        let name = BrowserProfiles.name(of: profile, among: known.keys)
        let picture = TaskbarSettings.shared.profilePictures ? pictures.pictures[entry.id] : nil
        return ProfileMark(name: name, letter: BrowserProfiles.letter(of: name), color: known[profile] ?? 0, picture: picture)
    }

    /// The app icon's name in its jump menu: the app's, and for a browser
    /// profile also the profile's ("Microsoft Edge – Work").
    func title(_ entry: AppEntry) -> String {
        let app = AppCatalog.shared.name(for: entry.bundleID)
        guard let mark = profileMark(entry) else { return app }
        return "\(app) – \(mark.name)"
    }

    // MARK: - Clicks

    func click(_ entry: AppEntry, on display: UInt32? = nil, modifiers: NSEvent.ModifierFlags = []) {
        let display = display ?? mainDisplay
        // The mouse-up that ends a drag is not a click.
        guard !didDrag else { return }
        if modifiers.contains(.shift), entry.isRunning {
            closeFlyout()
            acting(entry.bundleID)?.newWindow(of: entry)
            return
        }
        if modifiers.contains(.command), entry.isRunning {
            closeFlyout()
            if let id = Click.cycleTarget(entry), let window = entry.windows.first(where: { $0.id == id }) {
                acting(window.bundleID)?.focus(window)
            }
            return
        }
        let action = Click.resolve(entry)
        if action != .openPicker { closeFlyout() }
        switch action {
        case .open:
            open(entry)
        case .focus(let id):
            if let window = entry.windows.first(where: { $0.id == id }) { acting(window.bundleID)?.focus(window) }
        case .minimize(let id):
            if let window = entry.windows.first(where: { $0.id == id }) { acting(window.bundleID)?.minimize(window) }
        case .restore(let id):
            if let window = entry.windows.first(where: { $0.id == id }) { acting(window.bundleID)?.restore(window) }
        case .openPicker:
            hoverTask?.cancel()
            if flyout?.iconID == entry.id, flyout?.display == display, flyout?.isPinned == true {
                closeFlyout()
            } else {
                flyout = Flyout(display: display, iconID: entry.id, anchor: anchors[key(display, entry.id)] ?? 0, isPinned: true)
            }
        }
    }

    private func open(_ entry: AppEntry) {
        guard !launching.contains(entry.id) else { return }
        launching.insert(entry.id)
        rebuild()
        if entry.profile != nil {
            arriving.insert(entry.id)
            actions?.openProfile(entry)
        } else {
            acting(entry.bundleID)?.open(bundleID: entry.bundleID)
        }
        // The indicator stops pulsing when no window shows up.
        Task {
            try? await Task.sleep(for: .seconds(10))
            arriving.remove(entry.id)
            if launching.remove(entry.id) != nil { rebuild() }
        }
    }

    /// Middle-click on an app icon opens a new window; on a thumbnail it closes that window.
    func middleClick() {
        if let id = hoveredWindow, let window = flyoutWindows.first(where: { $0.id == id }) {
            close(window)
        } else if let entry = hoveredEntry, entry.isRunning {
            closeFlyout()
            acting(entry.bundleID)?.newWindow(of: entry)
        }
    }

    // MARK: - Jump menu

    /// A window chosen in the jump list: brought forward, restored when minimized.
    func show(_ window: WindowInfo) {
        closeFlyout()
        if window.isMinimized { acting(window.bundleID)?.restore(window) } else { acting(window.bundleID)?.focus(window) }
    }

    /// Asks an app to quit, from the jump list.
    func quit(_ bundleID: String) {
        closeFlyout()
        acting(bundleID)?.quit(bundleID: bundleID)
    }

    func newWindow(_ entry: AppEntry) {
        closeFlyout()
        acting(entry.bundleID)?.newWindow(of: entry)
    }

    /// Closes every window of an app icon (an app, or one browser profile) on the Spaces now showing.
    func closeAll(_ iconID: String) {
        closeFlyout()
        for window in windows + ownWindows where window.iconID == iconID { acting(window.bundleID)?.close(window) }
    }

    // MARK: - Drag to reorder

    /// Moves the dragged app icon as the pointer crosses its neighbours.
    func drag(_ entry: AppEntry, translation: CGFloat, pitch: CGFloat) {
        guard let index = entries.firstIndex(where: { $0.id == entry.id }) else { return }
        if dragging != entry.id {
            closeFlyout()
            dragging = entry.id
            dragStart = index
            didDrag = true
        }
        let target = min(max(dragStart + Int((translation / pitch).rounded()), 0), entries.count - 1)
        if target != index {
            order = Taskbar.moved(entries.map(\.id), entry.id, to: target)
            rebuild()
        }
        dragOffset = translation - CGFloat(target - dragStart) * pitch
    }

    func endDrag() {
        guard dragging != nil else { return }
        dragging = nil
        dragOffset = 0
        // Pinned apps keep the order they were dragged into.
        let next = Taskbar.reorderedPins(pinned, order: order, merged: !separate)
        if next != pinned {
            pinned = next
            self.pins.save(pinned)
        }
        Task {
            try? await Task.sleep(for: .milliseconds(300))
            didDrag = false
        }
    }

    // MARK: - Badges

    /// Takes each app's current badge. A badge that appears or changes on an
    /// app in the background makes its app icon flash.
    func setBadges(_ next: [String: String]) {
        for (id, badge) in next where Attention.wants(old: badges[id], new: badge, isActive: id == active) {
            attention.insert(id)
        }
        // Attention ends with the badge that asked for it.
        attention = attention.filter { !(next[$0] ?? "").isEmpty }
        if next != badges { badges = next }
    }

    // MARK: - Thumbnail picker

    func pick(_ window: WindowInfo) {
        closeFlyout()
        acting(window.bundleID)?.focus(window)
    }

    func close(_ window: WindowInfo) {
        if hoveredWindow == window.id { hoveredWindow = nil }
        acting(window.bundleID)?.close(window)
    }

    func closeFlyout() {
        hoverTask?.cancel()
        hoveredWindow = nil
        if flyout != nil { flyout = nil }
    }

    /// The pointer came onto or left an app icon.
    func hover(_ entry: AppEntry, on display: UInt32? = nil, _ inside: Bool) {
        let display = display ?? mainDisplay
        let cell = key(display, entry.id)
        if inside {
            hoveredCell = cell
            hoveredEntry = entry
            guard entry.isRunning, flyout?.isPinned != true, !isMenuOpen() else { return }
            willShowPicker(entry.windows)
            hoverTask?.cancel()
            // With a picker already showing, the next app's picker opens at once.
            let wait = flyout == nil ? Win11.hoverDelay : .zero
            hoverTask = Task {
                try? await Task.sleep(for: wait)
                guard !Task.isCancelled, hoveredCell == cell else { return }
                flyout = Flyout(display: display, iconID: entry.id, anchor: anchors[key(display, entry.id)] ?? 0, isPinned: false)
            }
        } else if hoveredCell == cell {
            hoveredCell = nil
            hoveredEntry = nil
            leave()
        }
    }

    /// The pointer came onto or left the picker.
    func hoverFlyout(_ inside: Bool) {
        pointerInFlyout = inside
        if inside { hoverTask?.cancel() } else { leave() }
    }

    /// A hover picker closes shortly after the pointer has left both the app icon and the picker.
    private func leave() {
        guard flyout?.isPinned != true else { return }
        hoverTask?.cancel()
        hoverTask = Task {
            try? await Task.sleep(for: Win11.leaveDelay)
            guard !Task.isCancelled, hoveredCell == nil, !pointerInFlyout else { return }
            closeFlyout()
        }
    }

    /// Brings an app forward by its bundle id, as the Media widget's player icon does:
    /// focus a window, restore a minimized one, or open the app.
    func bringForward(_ bundleID: String) {
        let own = windows.filter { $0.bundleID == bundleID }
        if let window = own.first(where: { !$0.isMinimized }) {
            acting(window.bundleID)?.focus(window)
        } else if let window = own.first {
            acting(window.bundleID)?.restore(window)
        } else {
            acting(bundleID)?.open(bundleID: bundleID)
        }
    }

    // MARK: - Pins

    /// Pins are icon ids: an app's bundle ID, or for a browser profile the
    /// bundle ID and the profile.
    func isPinned(_ iconID: String) -> Bool { shownPins.contains(iconID) }

    func pin(_ iconID: String) {
        guard !shownPins.contains(iconID) else { return }
        pinned.append(iconID)
        pins.save(pinned)
        rebuild()
    }

    /// Hides the taskbar of each display whose front window covers it,
    /// and shows the others. `windows` front to back.
    func cover(with windows: [Cover.Window], menuBarHides: Set<UInt32> = []) {
        let shapes = displays.map { Cover.Display(frame: $0.frame, menuBarHides: menuBarHides.contains($0.id)) }
        let ids = Set(Cover.covered(displays: shapes, windows: windows).map { displays[$0].id })
        if ids != covered { covered = ids }
    }

    func unpin(_ iconID: String) {
        // With profiles merged, unpinning the browser unpins its profiles too.
        pinned.removeAll { $0 == iconID || !separate && AppEntry.parts(of: $0).bundleID == iconID }
        pins.save(pinned)
        rebuild()
    }
}

/// A display that has a taskbar.
struct BarDisplay: Equatable, Identifiable {
    let id: UInt32
    /// Top-left origin on the main display, like Accessibility frames.
    var frame: CGRect
    var isMain: Bool
}

/// Names and icons of apps, looked up once per bundle id.
final class AppCatalog {
    static let shared = AppCatalog()
    private var icons: [String: NSImage] = [:]
    private var names: [String: String] = [:]

    /// Rebar's own icon, for the Start button. It comes from the same place as
    /// every other app's icon: the picture in the app's own resources is drawn
    /// a little smaller at some sizes, and the Start button then looks shrunk.
    private(set) lazy var ownIcon: NSImage = Bundle.main.bundlePath.hasSuffix(".app")
        ? NSWorkspace.shared.icon(forFile: Bundle.main.bundlePath)
        : NSApp.applicationIconImage

    func icon(for bundleID: String) -> NSImage {
        if let icon = icons[bundleID] { return icon }
        let icon: NSImage
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) {
            icon = AppIcons.icon(forApp: url.path)
        } else {
            // The app was deleted while it was still pinned.
            icon = NSImage(systemSymbolName: "questionmark.app.dashed", accessibilityDescription: nil) ?? NSImage()
        }
        icons[bundleID] = icon
        return icon
    }

    func name(for bundleID: String) -> String {
        if let name = names[bundleID] { return name }
        let name: String
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) {
            name = FileManager.default.displayName(atPath: url.path).replacingOccurrences(of: ".app", with: "")
        } else {
            name = bundleID
        }
        names[bundleID] = name
        return name
    }

    func isInstalled(_ bundleID: String) -> Bool {
        NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) != nil
    }
}
