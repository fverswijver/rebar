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
    }

    // MARK: - Clicks

    func click(_ entry: AppEntry) {
        switch Click.resolve(entry) {
        case .open:
            open(entry)
        case .focus(let id):
            if let window = entry.windows.first(where: { $0.id == id }) { actions?.focus(window) }
        case .minimize(let id):
            if let window = entry.windows.first(where: { $0.id == id }) { actions?.minimize(window) }
        case .restore(let id):
            if let window = entry.windows.first(where: { $0.id == id }) { actions?.restore(window) }
        case .openPicker:
            // Until the thumbnail picker exists (S-014): the first click brings
            // the app forward, and each further click goes to its next window.
            if let window = entry.isActive ? entry.windows.last : entry.windows.first {
                actions?.focus(window)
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
