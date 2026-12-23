import AppKit
import Observation
import RebarKit

/// State machine for Rebar's Windows 11-style window switcher.
///
/// Supports quick-tap switching (releasing the modifier before `showDelay`
/// switches immediately without flashing the panel) and hold-to-show cycling
/// across all open and minimized windows on the current Space.
@Observable
final class SwitcherModel {
    enum Phase: Equatable {
        /// Inactive.
        case idle
        /// Shortcut pressed; waiting `showDelay` before showing the panel so quick taps never flash.
        case pending
        /// Switcher panel is shown on screen.
        case visible
    }

    enum Direction {
        case left, right, up, down
    }

    private(set) var phase: Phase = .idle
    private(set) var windows: [WindowInfo] = []
    private(set) var selectedIndex: Int = 0
    /// Target display ID where the panel opens.
    private(set) var display: UInt32 = 0
    /// Current grid columns (updated by `SwitcherController` when layout is computed).
    var columns: Int = 1

    var isActive: Bool { phase != .idle }
    var isOpen: Bool { phase == .visible }
    var selectedWindow: WindowInfo? { windows.indices.contains(selectedIndex) ? windows[selectedIndex] : nil }

    /// Closes other Rebar overlays (`Overlays.opening(.switcher)`).
    @ObservationIgnored var willOpen: () -> Void = {}
    /// Called as soon as a session begins so thumbnails start capturing during the quick-tap delay.
    @ObservationIgnored var onPrepareThumbnails: ([WindowInfo]) -> Void = { _ in }
    /// Quick-tap threshold before showing the panel.
    @ObservationIgnored var showDelay: Duration = Win11.switcherDelay

    @ObservationIgnored private let model: TaskbarModel
    @ObservationIgnored private var delayTask: Task<Void, Never>?
    /// True when the session started with a single already-active open window.
    @ObservationIgnored private var singleAlreadyActive = false

    init(model: TaskbarModel) {
        self.model = model
    }

    /// Handles a trigger key press (initial open or repeated step while held).
    func trigger(reverse: Bool, pointer: CGPoint? = nil) {
        guard TaskbarSettings.shared.switcherEnabled else { return }
        if phase == .idle {
            let list = model.switcherWindows
            guard !list.isEmpty,
                  let initial = SwitcherNavigation.initialIndex(count: list.count,
                                                                hasActiveWindow: model.hasActiveWindow,
                                                                reverse: reverse) else { return }
            willOpen()
            windows = list
            selectedIndex = initial
            singleAlreadyActive = list.count == 1 && model.hasActiveWindow
            display = resolveDisplay(pointer: pointer)
            phase = .pending
            onPrepareThumbnails(list)
            delayTask?.cancel()
            let delay = showDelay
            delayTask = Task { [weak self] in
                try? await Task.sleep(for: delay)
                guard !Task.isCancelled, let self, self.phase == .pending else { return }
                self.phase = .visible
            }
            return
        }
        guard !windows.isEmpty else { return }
        selectedIndex = SwitcherNavigation.step(from: selectedIndex, by: reverse ? -1 : 1, count: windows.count)
    }

    /// Arrow-key navigation inside the grid while held.
    func move(_ direction: Direction) {
        guard isActive, !windows.isEmpty else { return }
        switch direction {
        case .left:
            selectedIndex = SwitcherNavigation.step(from: selectedIndex, by: -1, count: windows.count)
        case .right:
            selectedIndex = SwitcherNavigation.step(from: selectedIndex, by: 1, count: windows.count)
        case .up:
            selectedIndex = SwitcherNavigation.moveVertically(from: selectedIndex, down: false,
                                                              count: windows.count, columns: max(columns, 1))
        case .down:
            selectedIndex = SwitcherNavigation.moveVertically(from: selectedIndex, down: true,
                                                              count: windows.count, columns: max(columns, 1))
        }
    }

    /// Commits the currently selected window and ends the session.
    func commit() {
        guard isActive else { return }
        let target = selectedWindow
        let wasPending = phase == .pending
        let skipNoOp = wasPending && singleAlreadyActive
        reset()
        if let target, !skipNoOp {
            model.focusFromSwitcher(target)
        }
    }

    /// Switches directly to a clicked card and ends the session.
    func pick(_ window: WindowInfo) {
        guard isActive else { return }
        reset()
        model.focusFromSwitcher(window)
    }

    /// Cancels the session without switching windows.
    func cancel() {
        guard isActive else { return }
        reset()
    }

    /// Opens the switcher panel immediately (for snapshots, `--perf switcher`, and self-tests).
    func showImmediately(windows custom: [WindowInfo]? = nil, selected: Int = 1,
                         on targetDisplay: UInt32? = nil, pointer: CGPoint? = nil) {
        let list = custom ?? model.switcherWindows
        guard !list.isEmpty else { return }
        willOpen()
        delayTask?.cancel()
        delayTask = nil
        windows = list
        selectedIndex = min(max(selected, 0), list.count - 1)
        singleAlreadyActive = false
        display = targetDisplay ?? resolveDisplay(pointer: pointer)
        phase = .visible
    }

    private func reset() {
        delayTask?.cancel()
        delayTask = nil
        phase = .idle
        // `selectedIndex` stays: the panel still shows it while it fades out.
        windows = []
        singleAlreadyActive = false
    }

    private func resolveDisplay(pointer: CGPoint?) -> UInt32 {
        let displays = model.displays
        guard !displays.isEmpty else { return model.mainDisplay }
        let frames = displays.map(\.frame)
        let mainIndex = displays.firstIndex(where: \.isMain) ?? 0
        let picked = SwitcherDisplay.pick(preference: TaskbarSettings.shared.switcherDisplay,
                                          displays: frames, mainIndex: mainIndex,
                                          pointer: pointer, activeWindowFrame: model.activeWindowFrame)
        return displays.indices.contains(picked) ? displays[picked].id : model.mainDisplay
    }
}
