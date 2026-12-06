import AppKit
import SwiftUI
import WindifyBarKit

/// Which widgets are on the taskbar, which popup is open, and the drag that
/// adds, moves, and removes widgets. It knows widgets only as `TaskbarWidget`.
@Observable
final class WidgetStore {
    enum Popup: Equatable {
        case drawer
        case widget(String)
    }

    /// Every widget there is, in drawer order.
    let all: [any TaskbarWidget]
    /// The ids of the widgets on the taskbar, left to right.
    private(set) var placed: [String]
    private(set) var popup: Popup?
    /// The id of the widget being dragged, and where the pointer is on screen.
    private(set) var dragging: String?
    private(set) var pointer: CGPoint = .zero
    /// The taskbar's frame on the main display, in screen coordinates.
    @ObservationIgnored var barFrame: () -> CGRect = { .zero }
    @ObservationIgnored var willOpenPopup: () -> Void = {}
    @ObservationIgnored private var dragFromBar = false
    @ObservationIgnored private var dragEnded = Date.distantPast
    @ObservationIgnored private var anchors: [String: CGFloat] = [:]
    /// The popup that was open when the mouse went down, so a click on its own widget closes it.
    @ObservationIgnored var popupAtMouseDown: Popup?

    init(widgets: [any TaskbarWidget]) {
        all = widgets
        placed = WidgetList.decode(TaskbarSettings.shared.widgets, known: widgets.map(\.id))
        syncLive()
    }

    var arranging: Bool { popup == .drawer }

    func widget(_ id: String) -> (any TaskbarWidget)? { all.first { $0.id == id } }

    /// A widget by its type, for snapshots and the self-test.
    func widget<W: TaskbarWidget>(_ type: W.Type) -> W? { all.lazy.compactMap { $0 as? W }.first }

    func isPlaced(_ id: String) -> Bool { placed.contains(id) }

    /// The widgets the taskbar draws: the placed ones, plus one being dragged
    /// off, which keeps its view (and its drag) until the mouse is let go.
    var shown: [String] {
        if let dragging, dragFromBar, !placed.contains(dragging) { return visible + [dragging] }
        return visible
    }

    /// The placed widgets that take room now. A widget may hide itself, but
    /// never while widgets are being arranged or dragged.
    var visible: [String] {
        if arranging || dragging != nil { return placed }
        return placed.filter { widget($0)?.isHidden != true }
    }

    func isLeaving(_ id: String) -> Bool { dragging == id && !placed.contains(id) }

    /// The width the widgets take at the right end of the taskbar, with its padding.
    var areaWidth: CGFloat {
        let widths = visible.compactMap { widget($0)?.width }
        if widths.isEmpty { return arranging ? Win11.dropZone + Win11.widgetPad : 0 }
        return widths.reduce(0, +) + Win11.widgetGap * CGFloat(widths.count - 1) + Win11.widgetPad
    }

    // MARK: - Adding and removing

    func add(_ id: String, at index: Int? = nil) {
        guard widget(id) != nil else { return }
        placed = WidgetList.adding(id, to: placed, at: index)
        save()
    }

    func remove(_ id: String) {
        placed = WidgetList.removing(id, from: placed)
        if popup == .widget(id) { close() }
        save()
    }

    /// Replaces the whole list, for snapshots and the self-test.
    func place(_ ids: [String]) {
        placed = WidgetList.decode(ids, known: all.map(\.id))
        save()
    }

    private func save() {
        TaskbarSettings.shared.widgets = placed
        syncLive()
    }

    /// Widgets run only while they can be seen: on the taskbar, or in the open drawer.
    private func syncLive() {
        for widget in all { widget.setLive(arranging || placed.contains(widget.id)) }
    }

    // MARK: - Dragging

    /// Follows a drag of a widget, from the drawer or from the taskbar, to
    /// `point` on screen. Over the taskbar the others make room; off it the
    /// widget is out of the list.
    func drag(_ id: String, to point: CGPoint) {
        if dragging != id {
            dragging = id
            dragFromBar = placed.contains(id)
            if popup != .drawer { close() }
        }
        pointer = point
        let bar = barFrame()
        let others = WidgetList.removing(id, from: placed)
        let reach = CGRect(x: bar.minX, y: bar.minY, width: bar.width, height: bar.height + Win11.dropSlack)
        let next: [String]
        if reach.contains(point) {
            let index = WidgetLayout.dropIndex(x: point.x, widths: others.compactMap { widget($0)?.width },
                                               right: bar.maxX - Win11.widgetPad, gap: Win11.widgetGap)
            next = WidgetList.adding(id, to: others, at: index)
        } else {
            next = others
        }
        if next != placed { placed = next }
    }

    func endDrag() {
        guard dragging != nil else { return }
        dragging = nil
        dragFromBar = false
        dragEnded = Date()
        save()
    }

    /// True right after a drag, so letting go over a widget does not also click it.
    var justDragged: Bool { Date().timeIntervalSince(dragEnded) < 0.3 }

    // MARK: - Popups

    func toggle(_ next: Popup) {
        guard !justDragged else { return }
        // The mouse-down that led to this click already closed this popup.
        if popupAtMouseDown == next {
            popupAtMouseDown = nil
            return
        }
        if popup == next { close() } else { open(next) }
    }

    func open(_ next: Popup) {
        if case .widget(let id) = next, widget(id)?.popup == nil { return }
        close()
        willOpenPopup()
        popup = next
        if case .widget(let id) = next { widget(id)?.popupChanged(open: true) }
        syncLive()
    }

    func close() {
        guard let old = popup else { return }
        popup = nil
        if case .widget(let id) = old { widget(id)?.popupChanged(open: false) }
        syncLive()
    }

    /// The middle of a widget on the taskbar, from the taskbar's left edge.
    func setAnchor(_ middle: CGFloat, for id: String) { anchors[id] = middle }
    func anchor(for id: String) -> CGFloat? { anchors[id] }
}
