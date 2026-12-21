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
    /// The thumbnail currently being dragged sideways, and its offset from its slot (S-098).
    private(set) var dragging: UInt32?
    private(set) var dragOffset: CGFloat = 0
    @ObservationIgnored private var dragStart = 0
    @ObservationIgnored private(set) var didDrag = false
    /// The app icon the pointer rests on, for middle-click.
    @ObservationIgnored private(set) var hoveredEntry: AppEntry?

    /// The app icons of one display's taskbar.
    @ObservationIgnored var entries: (UInt32) -> [AppEntry] = { _ in [] }
    /// Ordered windows for an app icon on a display (creation order + manual drags).
    @ObservationIgnored var orderedWindows: ((String, UInt32) -> [WindowInfo])?
    /// Moves a thumbnail inside its app icon's stable window order (S-098).
    @ObservationIgnored var onMoveWindow: ((_ id: UInt32, _ iconID: String, _ visibleIDs: [UInt32], _ to: Int) -> Void)?
    /// False while a hover must not open the picker (a Rebar menu is open).
    @ObservationIgnored var mayOpen: () -> Bool = { true }
    /// Called when the pointer comes onto a running app's icon, before its picker opens.
    @ObservationIgnored var willHover: ([WindowInfo]) -> Void = { _ in }
    /// Called as the picker shows, so other overlays close (`Overlays`).
    @ObservationIgnored var willOpen: () -> Void = {}
    /// Current screen-coordinate frame of the open picker, set by `FlyoutController`.
    @ObservationIgnored var pickerFrame: CGRect?
    /// Reads the current pointer position in screen coordinates (nil in tests unless driven via `pointerMoved`).
    @ObservationIgnored var pointerLocation: () -> CGPoint? = { nil }
    /// Monotonic clock in seconds, for the safe-triangle trail.
    @ObservationIgnored var now: () -> TimeInterval = { ProcessInfo.processInfo.systemUptime }

    /// Where each app icon sits in its taskbar: the middle of the cell, from the taskbar's left edge.
    @ObservationIgnored private var anchors: [String: CGFloat] = [:]
    @ObservationIgnored private var hoveredCell: String?
    @ObservationIgnored private var pointerInPicker = false
    @ObservationIgnored private var hoverTask: Task<Void, Never>?
    /// Safe-triangle tracker while an unpinned picker is open (S-091).
    @ObservationIgnored private var aim = PickerAim()
    /// A neighboring running app icon crossed while moving inside the safe triangle.
    @ObservationIgnored private var pendingHover: (entry: AppEntry, display: UInt32, cell: String)?
    /// True while `hoverTask` is waiting on the safe-triangle dwell rather than a normal leave.
    @ObservationIgnored private var waitingOnAim = false

    /// The windows the open picker shows, in stable creation/manual order.
    var windows: [WindowInfo] {
        guard let open else { return [] }
        if let orderedWindows { return orderedWindows(open.iconID, open.display) }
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

    private func cancelHover() {
        hoverTask?.cancel()
        hoverTask = nil
        pendingHover = nil
        waitingOnAim = false
    }

    private func isHoveringOpenCell() -> Bool {
        guard let open else { return false }
        return hoveredCell == key(open.display, open.iconID)
    }

    private func openHover(_ entry: AppEntry, on display: UInt32) {
        cancelHover()
        willOpen()
        open = flyout(entry, on: display, pinned: false)
        aim.reset(at: pointerLocation(), time: now())
    }

    /// A click on an app icon whose windows the picker shows: opens it to
    /// stay, or closes it when that app icon's picker already stays.
    func toggle(_ entry: AppEntry, on display: UInt32) {
        cancelHover()
        if open?.iconID == entry.id, open?.display == display, open?.isPinned == true {
            close()
        } else {
            willOpen()
            open = flyout(entry, on: display, pinned: true)
            aim.reset()
        }
    }

    func close() {
        cancelHover()
        dragging = nil
        dragOffset = 0
        didDrag = false
        hoveredWindow = nil
        pickerFrame = nil
        aim.reset()
        if open != nil { open = nil }
    }

    // MARK: - Drag to reorder (S-098)

    /// Moves the dragged thumbnail sideways as the pointer crosses its neighbors.
    func drag(_ window: WindowInfo, translation: CGFloat, pitch: CGFloat) {
        guard let open, pitch > 0 else { return }
        let list = windows
        guard list.count > 1, let index = list.firstIndex(where: { $0.id == window.id }) else { return }
        if dragging != window.id {
            cancelHover()
            hoveredWindow = nil
            dragging = window.id
            dragStart = index
            didDrag = true
        }
        let target = min(max(dragStart + Int((translation / pitch).rounded()), 0), list.count - 1)
        if target != index {
            onMoveWindow?(window.id, open.iconID, list.map(\.id), target)
        }
        dragOffset = translation - CGFloat(target - dragStart) * pitch
    }

    /// Finishes a thumbnail drag, suppresses the trailing click briefly, and
    /// schedules leave if the pointer ended outside an unpinned hover picker.
    func endDrag() {
        guard dragging != nil else { return }
        dragging = nil
        dragOffset = 0
        Task {
            try? await Task.sleep(for: .milliseconds(300))
            didDrag = false
        }
        if !pointerInPicker && !isHoveringOpenCell() { leave() }
    }

    /// Steps a thumbnail left (`-1`) or right (`+1`), for VoiceOver custom actions.
    func moveWindow(_ window: WindowInfo, by delta: Int) {
        guard let open else { return }
        let list = windows
        guard list.count > 1, let index = list.firstIndex(where: { $0.id == window.id }) else { return }
        let target = min(max(index + delta, 0), list.count - 1)
        guard target != index else { return }
        onMoveWindow?(window.id, open.iconID, list.map(\.id), target)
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
            guard open?.isPinned != true, dragging == nil else { return }
            if let open, open.iconID == entry.id, open.display == display {
                cancelHover()
                if let point = pointerLocation() { aim.record(point, at: now()) }
                return
            }
            guard entry.isRunning, mayOpen() else {
                if open != nil { leave() }
                return
            }
            if open == nil {
                willHover(entry.windows)
                cancelHover()
                hoverTask = Task {
                    try? await Task.sleep(for: Win11.hoverDelay)
                    guard !Task.isCancelled, hoveredCell == cell else { return }
                    openHover(entry, on: display)
                }
                return
            }
            // A hover picker is already open for another app icon: hold it
            // while the pointer is moving diagonally toward it (S-091).
            if let point = pointerLocation() { aim.record(point, at: now()) }
            if let frame = pickerFrame, !pointerInPicker {
                let status = aim.trackProgress(toward: frame)
                if status.heading {
                    pendingHover = (entry, display, cell)
                    if !waitingOnAim || status.progressed { scheduleDwell() }
                    return
                }
            }
            // Not heading for the picker (e.g. moving sideways): switch at once.
            willHover(entry.windows)
            openHover(entry, on: display)
        } else if hoveredCell == cell {
            hoveredCell = nil
            hoveredEntry = nil
            if pendingHover?.cell == cell { pendingHover = nil }
            leave()
        }
    }

    /// The pointer came onto or left the picker.
    func hoverPicker(_ inside: Bool) {
        pointerInPicker = inside
        if inside {
            cancelHover()
        } else {
            leave()
        }
    }

    /// The pointer moved in global screen coordinates (AppKit +y up).
    /// Keeps the safe-triangle hold alive while climbing toward the picker,
    /// and hands off at once if the pointer turns away (S-091).
    func pointerMoved(to point: CGPoint, at time: TimeInterval? = nil) {
        guard let open, !open.isPinned, dragging == nil else { return }
        aim.record(point, at: time ?? now())
        guard !pointerInPicker, let frame = pickerFrame else { return }
        if isHoveringOpenCell() { return }

        let status = aim.trackProgress(toward: frame)
        if status.heading {
            if !waitingOnAim || status.progressed { scheduleDwell() }
        } else if let pending = pendingHover, hoveredCell == pending.cell {
            willHover(pending.entry.windows)
            openHover(pending.entry, on: pending.display)
        } else if waitingOnAim {
            scheduleLeave()
        }
    }

    /// Holds the current picker while the pointer moves inside the safe triangle;
    /// once upward progress stops, switches to any hovered app icon or closes.
    private func scheduleDwell() {
        hoverTask?.cancel()
        waitingOnAim = true
        hoverTask = Task {
            try? await Task.sleep(for: Win11.aimDwell)
            guard !Task.isCancelled, !pointerInPicker, !isHoveringOpenCell() else { return }
            waitingOnAim = false
            if let pending = pendingHover, hoveredCell == pending.cell {
                willHover(pending.entry.windows)
                openHover(pending.entry, on: pending.display)
            } else {
                close()
            }
        }
    }

    /// A hover picker closes shortly after the pointer has left both the app icon and the picker.
    private func leave() {
        guard open != nil, open?.isPinned != true, dragging == nil, !pointerInPicker, !isHoveringOpenCell() else { return }
        if let point = pointerLocation() { aim.record(point, at: now()) }
        if let frame = pickerFrame {
            let status = aim.trackProgress(toward: frame)
            if status.heading {
                if !waitingOnAim || status.progressed { scheduleDwell() }
                return
            }
        }
        scheduleLeave()
    }

    private func scheduleLeave() {
        hoverTask?.cancel()
        waitingOnAim = false
        hoverTask = Task {
            try? await Task.sleep(for: Win11.leaveDelay)
            guard !Task.isCancelled, !pointerInPicker, !isHoveringOpenCell() else { return }
            close()
        }
    }
}
