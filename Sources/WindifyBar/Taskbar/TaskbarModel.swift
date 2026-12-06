import AppKit
import Observation
import WindifyBarKit

/// The taskbar's state: which app icons show, and what a click does.
@Observable
final class TaskbarModel {
    private(set) var entries: [AppEntry] = []
    private(set) var pinned: [String]
    @ObservationIgnored var actions: WindowActing?
    @ObservationIgnored var showPermissions: () -> Void = {}
    @ObservationIgnored var showSettings: () -> Void = {}

    /// The thumbnail picker, when it is open.
    private(set) var flyout: Flyout?
    /// The thumbnail the pointer rests on, for Peek and middle-click.
    var hoveredWindow: UInt32?
    /// Where each app icon sits in its taskbar: the middle of the cell, from the taskbar's left edge.
    @ObservationIgnored var anchors: [String: CGFloat] = [:]
    @ObservationIgnored private var hoveredCell: String?
    @ObservationIgnored private var pointerInFlyout = false
    @ObservationIgnored private var hoverTask: Task<Void, Never>?

    struct Flyout: Equatable {
        var bundleID: String
        var anchor: CGFloat
        /// Opened by a click: stays until a window is picked, Escape, or a click elsewhere.
        var isPinned: Bool
    }

    /// The windows the open picker shows.
    var flyoutWindows: [WindowInfo] {
        guard let flyout else { return [] }
        return entries.first { $0.bundleID == flyout.bundleID }?.windows ?? []
    }

    private let pins: PinStore
    private var windows: [WindowInfo] = []
    private var firstSeen: [String] = []
    private var active: String?
    private var launching: Set<String> = []

    init(pins: PinStore) {
        self.pins = pins
        pinned = pins.load()
        rebuild()
    }

    /// Takes a fresh list of windows and the frontmost app.
    func apply(windows: [WindowInfo], active: String?) {
        self.windows = windows
        self.active = active
        firstSeen = Taskbar.firstSeen(previous: firstSeen, windows: windows)
        launching.subtract(windows.map(\.bundleID))
        rebuild()
    }

    private func rebuild() {
        let next = Taskbar.entries(pinned: pinned, firstSeen: firstSeen, windows: windows,
                                   activeBundleID: active, launching: launching)
        if next != entries { entries = next }
        // The picker closes when its app has no windows left.
        if flyout != nil, flyoutWindows.isEmpty { closeFlyout() }
    }

    // MARK: - Clicks

    func click(_ entry: AppEntry, modifiers: NSEvent.ModifierFlags = []) {
        if modifiers.contains(.shift), entry.isRunning {
            closeFlyout()
            actions?.newWindow(of: entry)
            return
        }
        if modifiers.contains(.command), entry.isRunning {
            closeFlyout()
            if let id = Click.cycleTarget(entry), let window = entry.windows.first(where: { $0.id == id }) {
                actions?.focus(window)
            }
            return
        }
        let action = Click.resolve(entry)
        if action != .openPicker { closeFlyout() }
        switch action {
        case .open:
            open(entry)
        case .focus(let id):
            if let window = entry.windows.first(where: { $0.id == id }) { actions?.focus(window) }
        case .minimize(let id):
            if let window = entry.windows.first(where: { $0.id == id }) { actions?.minimize(window) }
        case .restore(let id):
            if let window = entry.windows.first(where: { $0.id == id }) { actions?.restore(window) }
        case .openPicker:
            hoverTask?.cancel()
            if flyout?.bundleID == entry.bundleID, flyout?.isPinned == true {
                closeFlyout()
            } else {
                flyout = Flyout(bundleID: entry.bundleID, anchor: anchors[entry.bundleID] ?? 0, isPinned: true)
            }
        }
    }

    private func open(_ entry: AppEntry) {
        guard !launching.contains(entry.bundleID) else { return }
        launching.insert(entry.bundleID)
        rebuild()
        actions?.open(bundleID: entry.bundleID)
        // The indicator stops pulsing when no window shows up.
        Task {
            try? await Task.sleep(for: .seconds(10))
            if launching.remove(entry.bundleID) != nil { rebuild() }
        }
    }

    /// Middle-click on an app icon opens a new window; on a thumbnail it closes that window.
    func middleClick() {
        if let id = hoveredWindow, let window = flyoutWindows.first(where: { $0.id == id }) {
            close(window)
        } else if let id = hoveredCell, let entry = entries.first(where: { $0.bundleID == id }), entry.isRunning {
            closeFlyout()
            actions?.newWindow(of: entry)
        }
    }

    // MARK: - Thumbnail picker

    func pick(_ window: WindowInfo) {
        closeFlyout()
        actions?.focus(window)
    }

    func close(_ window: WindowInfo) {
        if hoveredWindow == window.id { hoveredWindow = nil }
        actions?.close(window)
    }

    func closeFlyout() {
        hoverTask?.cancel()
        hoveredWindow = nil
        if flyout != nil { flyout = nil }
    }

    /// The pointer came onto or left an app icon.
    func hover(_ entry: AppEntry, _ inside: Bool) {
        if inside {
            hoveredCell = entry.bundleID
            guard entry.isRunning, flyout?.isPinned != true else { return }
            hoverTask?.cancel()
            // With a picker already showing, the next app's picker opens at once.
            let wait = flyout == nil ? Win11.hoverDelay : .zero
            hoverTask = Task {
                try? await Task.sleep(for: wait)
                guard !Task.isCancelled, hoveredCell == entry.bundleID else { return }
                flyout = Flyout(bundleID: entry.bundleID, anchor: anchors[entry.bundleID] ?? 0, isPinned: false)
            }
        } else if hoveredCell == entry.bundleID {
            hoveredCell = nil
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

    // MARK: - Pins

    func isPinned(_ bundleID: String) -> Bool { pinned.contains(bundleID) }

    func pin(_ bundleID: String) {
        guard !pinned.contains(bundleID) else { return }
        pinned.append(bundleID)
        pins.save(pinned)
        rebuild()
    }

    func unpin(_ bundleID: String) {
        pinned.removeAll { $0 == bundleID }
        pins.save(pinned)
        rebuild()
    }
}

/// Names and icons of apps, looked up once per bundle id.
final class AppCatalog {
    static let shared = AppCatalog()
    private var icons: [String: NSImage] = [:]
    private var names: [String: String] = [:]

    func icon(for bundleID: String) -> NSImage {
        if let icon = icons[bundleID] { return icon }
        let icon: NSImage
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) {
            icon = NSWorkspace.shared.icon(forFile: url.path)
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
