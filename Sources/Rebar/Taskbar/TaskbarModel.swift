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
    /// Shows, minimizes, and closes Rebar's own windows; `actions` does the same for every other app.
    @ObservationIgnored var ownActions: WindowActing?
    /// Every window now known, for dropping pictures of closed ones.
    var windowIDs: Set<UInt32> { Set((windows + ownWindows).map(\.id)) }

    /// False while Accessibility is not allowed: the taskbar then says so,
    /// because it cannot see or switch any window.
    var canSeeWindows = true
    /// The thumbnail picker. It finds its app icon's windows in `entries(on:)`.
    let picker = ThumbnailPicker()

    /// The app icons of one display's taskbar.
    func entries(on display: UInt32) -> [AppEntry] {
        display == mainDisplay ? entries : secondary[display] ?? []
    }

    private let pins: PinStore
    @ObservationIgnored private var windows: [WindowInfo] = []
    /// Rebar's own open windows (Taskbar settings, Permissions), front to back.
    /// They come from the app itself, not the scanner, so they show without Accessibility.
    @ObservationIgnored private(set) var ownWindows: [WindowInfo] = []
    /// Most-recently-used window order across open and minimized windows, for the window switcher.
    @ObservationIgnored private var history = WindowHistory()
    /// Stable left-to-right thumbnail order per app icon (creation order, plus manual drags).
    private(set) var thumbnailOrder = WindowOrder()
    /// Left to right on the main taskbar. Dragging an app icon changes it.
    @ObservationIgnored private var order: [String] = []
    /// Each app's unread badge, and the apps that want attention.
    private(set) var badges: [String: String] = [:]
    private(set) var attention: Set<String> = []
    /// The app icon being dragged, and how far it sits from its cell.
    private(set) var dragging: String?
    private(set) var dragOffset: CGFloat = 0
    @ObservationIgnored private var dragStart = 0
    @ObservationIgnored private var didDrag = false
    @ObservationIgnored private var active: String?
    @ObservationIgnored private var launching: Set<String> = []
    @ObservationIgnored private var lastSeparate = true
    @ObservationIgnored private var lastPinned: [String] = []
    /// Pinned browser profiles being opened: their first window comes
    /// forward alone, leaving the browser's other profiles where they are.
    @ObservationIgnored private var arriving: Set<String> = []

    /// Profiles' pictures, for marks that show pictures instead of letters.
    let pictures = ProfilePictures(folder: Store.isOverridden ? nil : ProfilePictures.standardFolder)

    init(pins: PinStore) {
        self.pins = pins
        pinned = pins.load()
        picker.entries = { [weak self] display in self?.entries(on: display) ?? [] }
        picker.orderedWindows = { [weak self] iconID, display in self?.orderedWindows(for: iconID, on: display) ?? [] }
        picker.onMoveWindow = { [weak self] id, iconID, visibleIDs, target in
            self?.moveThumbnail(id, in: iconID, among: visibleIDs, to: target)
        }
        rebuild()
    }

    /// Profiles of a browser get their own app icons (Taskbar settings).
    private var separate: Bool { TaskbarSettings.shared.separateProfiles }

    /// The pins as the taskbar shows them: while profiles share one icon, a
    /// pinned profile shows as a pin of its browser.
    private var shownPins: [String] { separate ? pinned : Taskbar.mergedPins(pinned) }

    /// Takes a fresh list of windows, the frontmost app, and optionally the
    /// WindowServer's front-to-back window order.
    func apply(windows: [WindowInfo], active: String?, order stackOrder: [UInt32] = []) {
        // With profiles merged, a window's profile plays no part.
        let nextWindows = separate ? windows : windows.map { window in
            var merged = window
            merged.profile = nil
            return merged
        }
        if let active, attention.contains(active) { attention.remove(active) }
        history.update(windows: nextWindows + ownWindows, stackOrder: stackOrder, activeBundleID: active)
        if nextWindows == self.windows, active == self.active, arriving.isEmpty, launching.isEmpty,
           lastSeparate == separate, lastPinned == pinned {
            return
        }
        self.windows = nextWindows
        let windows = self.windows
        self.active = active
        lastSeparate = separate
        for id in arriving {
            guard let window = windows.first(where: { $0.iconID == id }) else { continue }
            arriving.remove(id)
            acting(window.bundleID)?.focus(window)
        }
        if !launching.isEmpty { launching.subtract(windows.map(\.iconID)) }
        let migrated = Taskbar.migratedPins(pinned, windows: windows)
        if separate, migrated != pinned {
            pinned = migrated
            pins.save(pinned)
        }
        lastPinned = pinned
        rebuild()
    }

    /// Takes Rebar's own open windows, front to back.
    func apply(ownWindows next: [WindowInfo]) {
        guard next != ownWindows else { return }
        ownWindows = next
        history.update(windows: windows + ownWindows, stackOrder: [], activeBundleID: active)
        rebuild()
    }

    /// All open and minimized windows on the current Space, ordered most-recently-used
    /// first with minimized windows at the end (for the window switcher).
    var switcherWindows: [WindowInfo] {
        history.ordered(windows + ownWindows)
    }

    /// True when at least one non-minimized window is active on the current Space.
    var hasActiveWindow: Bool {
        guard let active else { return false }
        return (windows + ownWindows).contains { $0.bundleID == active && !$0.isMinimized }
    }

    /// Frame of the frontmost non-minimized window, in Accessibility coordinates.
    var activeWindowFrame: CGRect? {
        switcherWindows.first { !$0.isMinimized }?.frame
    }

    /// Focuses or restores a window picked from the window switcher, promoting
    /// it in MRU history immediately so rapid repeated taps bounce cleanly.
    func focusFromSwitcher(_ window: WindowInfo) {
        history.promote(window.id)
        show(window)
    }

    /// Who acts on an app's windows: Rebar itself for its own, else `actions`.
    private func acting(_ bundleID: String) -> WindowActing? {
        bundleID == OwnWindows.bundleID ? ownActions : actions
    }

    /// The windows of `iconID` on `display`, in the icon's stable left-to-right
    /// thumbnail order (creation order by default, never reshuffled on focus).
    func orderedWindows(for iconID: String, on display: UInt32) -> [WindowInfo] {
        let raw = entries(on: display).first { $0.id == iconID }?.windows ?? []
        return thumbnailOrder.ordered(raw, for: iconID)
    }

    /// Reorders one thumbnail inside an app icon's stable window order (S-098).
    func moveThumbnail(_ id: UInt32, in iconID: String, among visibleIDs: [UInt32], to target: Int) {
        thumbnailOrder.move(id, in: iconID, among: visibleIDs, to: target)
    }

    /// Resets manual thumbnail order back to creation order (used between snapshot pages).
    func resetThumbnailOrder() {
        thumbnailOrder = WindowOrder()
        thumbnailOrder.update(with: windows + ownWindows)
    }

    private func rebuild() {
        rememberProfiles()
        let windows = windows + ownWindows
        thumbnailOrder.update(with: windows)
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
        picker.closeIfEmpty()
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
        profileMark(bundleID: entry.bundleID, profile: entry.profile, iconID: entry.id)
    }

    /// Profile mark for a single window (used by window switcher cards).
    func profileMark(for window: WindowInfo) -> ProfileMark? {
        profileMark(bundleID: window.bundleID, profile: window.profile, iconID: window.iconID)
    }

    private func profileMark(bundleID: String, profile: String?, iconID: String) -> ProfileMark? {
        guard let profile else { return nil }
        let known = TaskbarSettings.shared.profileMarks[bundleID] ?? [:]
        let name = BrowserProfiles.name(of: profile, among: known.keys)
        let picture = TaskbarSettings.shared.profilePictures ? pictures.pictures[iconID] : nil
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
            picker.close()
            acting(entry.bundleID)?.newWindow(of: entry)
            return
        }
        if modifiers.contains(.command), entry.isRunning {
            picker.close()
            if let id = Click.cycleTarget(entry), let window = entry.windows.first(where: { $0.id == id }) {
                acting(window.bundleID)?.focus(window)
            }
            return
        }
        let action = Click.resolve(entry)
        if action != .openPicker { picker.close() }
        switch action {
        case .open:
            open(entry)
        case .focus(let id):
            if let window = entry.windows.first(where: { $0.id == id }) {
                history.promote(window.id)
                acting(window.bundleID)?.focus(window)
            }
        case .minimize(let id):
            if let window = entry.windows.first(where: { $0.id == id }) { acting(window.bundleID)?.minimize(window) }
        case .restore(let id):
            if let window = entry.windows.first(where: { $0.id == id }) {
                history.promote(window.id)
                acting(window.bundleID)?.restore(window)
            }
        case .openPicker:
            picker.toggle(entry, on: display)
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
        if let id = picker.hoveredWindow, let window = picker.windows.first(where: { $0.id == id }) {
            close(window)
        } else if let entry = picker.hoveredEntry, entry.isRunning {
            picker.close()
            acting(entry.bundleID)?.newWindow(of: entry)
        }
    }

    // MARK: - Jump menu

    /// A window chosen in the jump list or switcher: brought forward, restored when minimized.
    func show(_ window: WindowInfo) {
        picker.close()
        history.promote(window.id)
        if window.isMinimized { acting(window.bundleID)?.restore(window) } else { acting(window.bundleID)?.focus(window) }
    }

    /// Asks an app to quit, from the jump list.
    func quit(_ bundleID: String) {
        picker.close()
        acting(bundleID)?.quit(bundleID: bundleID)
    }

    func newWindow(_ entry: AppEntry) {
        picker.close()
        acting(entry.bundleID)?.newWindow(of: entry)
    }

    /// Closes every window of an app icon (an app, or one browser profile) on the Spaces now showing.
    func closeAll(_ iconID: String) {
        picker.close()
        for window in windows + ownWindows where window.iconID == iconID { acting(window.bundleID)?.close(window) }
    }

    // MARK: - Drag to reorder

    /// Moves the dragged app icon as the pointer crosses its neighbours.
    func drag(_ entry: AppEntry, translation: CGFloat, pitch: CGFloat) {
        guard let index = entries.firstIndex(where: { $0.id == entry.id }) else { return }
        if dragging != entry.id {
            picker.close()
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
        var nextAttention = attention
        for (id, badge) in next where Attention.wants(old: badges[id], new: badge, isActive: id == active) {
            nextAttention.insert(id)
        }
        // Attention ends with the badge that asked for it.
        nextAttention = nextAttention.filter { !(next[$0] ?? "").isEmpty }
        if nextAttention != attention { attention = nextAttention }
        if next != badges { badges = next }
    }

    // MARK: - Thumbnail picker

    func pick(_ window: WindowInfo) {
        guard !picker.didDrag else { return }
        picker.close()
        history.promote(window.id)
        acting(window.bundleID)?.focus(window)
    }

    func close(_ window: WindowInfo) {
        if picker.hoveredWindow == window.id { picker.hoveredWindow = nil }
        acting(window.bundleID)?.close(window)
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
