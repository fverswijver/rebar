import Foundation
import Observation
import RebarKit

/// The thumbnail picker: which app icon's windows it shows, and when it
/// opens and closes as the pointer comes and goes. It knows the app icons
/// only through `entries`; what a pick or a close does to a window stays
/// with `TaskbarModel`.
@Observable
final class ThumbnailPicker {
    struct Flyout: Equatable {
        var display: UInt32
        /// The app icon's id: its app, or its browser profile.
        var iconID: String
        var anchor: CGFloat
        /// Opened by a click: stays until a window is picked, Escape, or a click elsewhere.
        var isPinned: Bool
    }

    /// The picker, when it is open.
    private(set) var open: Flyout?
    /// The thumbnail the pointer rests on, for Peek and middle-click.
    var hoveredWindow: UInt32?
    /// The app icon the pointer rests on, for middle-click.
    @ObservationIgnored private(set) var hoveredEntry: AppEntry?

    /// The app icons of one display's taskbar.
    @ObservationIgnored var entries: (UInt32) -> [AppEntry] = { _ in [] }
    /// False while a hover must not open the picker (a Rebar menu is open).
    @ObservationIgnored var mayOpen: () -> Bool = { true }
    /// Called when the pointer comes onto a running app's icon, before its picker opens.
    @ObservationIgnored var willHover: ([WindowInfo]) -> Void = { _ in }
    /// Called as the picker shows, so other overlays close (`Overlays`).
    @ObservationIgnored var willOpen: () -> Void = {}

    /// Where each app icon sits in its taskbar: the middle of the cell, from the taskbar's left edge.
    @ObservationIgnored private var anchors: [String: CGFloat] = [:]
    @ObservationIgnored private var hoveredCell: String?
    @ObservationIgnored private var pointerInPicker = false
    @ObservationIgnored private var hoverTask: Task<Void, Never>?

    /// The windows the open picker shows.
    var windows: [WindowInfo] {
        guard let open else { return [] }
        return entries(open.display).first { $0.id == open.iconID }?.windows ?? []
    }

    private func key(_ display: UInt32, _ iconID: String) -> String { "\(display)/\(iconID)" }

    /// Tells the picker where an app icon sits in its taskbar.
    func setAnchor(_ middle: CGFloat, for iconID: String, on display: UInt32) {
        anchors[key(display, iconID)] = middle
    }

    private func flyout(_ entry: AppEntry, on display: UInt32, pinned: Bool) -> Flyout {
        Flyout(display: display, iconID: entry.id, anchor: anchors[key(display, entry.id)] ?? 0, isPinned: pinned)
    }

    /// A click on an app icon whose windows the picker shows: opens it to
    /// stay, or closes it when that app icon's picker already stays.
    func toggle(_ entry: AppEntry, on display: UInt32) {
        hoverTask?.cancel()
        if open?.iconID == entry.id, open?.display == display, open?.isPinned == true {
            close()
        } else {
            willOpen()
            open = flyout(entry, on: display, pinned: true)
        }
    }

    func close() {
        hoverTask?.cancel()
        hoveredWindow = nil
        if open != nil { open = nil }
    }

    /// The picker closes when its app has no windows left.
    func closeIfEmpty() {
        if open != nil, windows.isEmpty { close() }
    }

    /// The pointer came onto or left an app icon.
    func hover(_ entry: AppEntry, on display: UInt32, _ inside: Bool) {
        let cell = key(display, entry.id)
        if inside {
            hoveredCell = cell
            hoveredEntry = entry
            guard entry.isRunning, open?.isPinned != true, mayOpen() else { return }
            willHover(entry.windows)
            hoverTask?.cancel()
            // With a picker already showing, the next app's picker opens at once.
            let wait = open == nil ? Win11.hoverDelay : .zero
            hoverTask = Task {
                try? await Task.sleep(for: wait)
                guard !Task.isCancelled, hoveredCell == cell else { return }
                willOpen()
                open = flyout(entry, on: display, pinned: false)
            }
        } else if hoveredCell == cell {
            hoveredCell = nil
            hoveredEntry = nil
            leave()
        }
    }

    /// The pointer came onto or left the picker.
    func hoverPicker(_ inside: Bool) {
        pointerInPicker = inside
        if inside { hoverTask?.cancel() } else { leave() }
    }

    /// A hover picker closes shortly after the pointer has left both the app icon and the picker.
    private func leave() {
        guard open?.isPinned != true else { return }
        hoverTask?.cancel()
        hoverTask = Task {
            try? await Task.sleep(for: Win11.leaveDelay)
            guard !Task.isCancelled, hoveredCell == nil, !pointerInPicker else { return }
            close()
        }
    }
}
