import AppKit
import SwiftUI

/// Shows the open popup (the widget drawer, or a widget's own) above the
/// right end of the main taskbar, and the picture that follows the pointer
/// while a widget is dragged.
final class WidgetPopups {
    let panel = OverlayPanel(level: NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + 1), shadow: true)
    private let ghost = OverlayPanel(level: NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + 2), shadow: true)
    private let store: WidgetStore
    private var monitors: [Any] = []
    private var shown: WidgetStore.Popup?
    private var size = CGSize.zero

    init(store: WidgetStore) {
        self.store = store
        ghost.ignoresMouseEvents = true
        track()
        trackDrag()
        // Test runs must not react to the real mouse and keyboard of whoever is using the Mac.
        guard !Store.isOverridden else {
            panel.ignoresMouseEvents = true
            return
        }
        if let outside = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown], handler: { [weak self] _ in
            MainActor.assumeIsolated { self?.store.close() }
        }) { monitors.append(outside) }
        if let escape = NSEvent.addGlobalMonitorForEvents(matching: .keyDown, handler: { [weak self] event in
            let code = event.keyCode
            MainActor.assumeIsolated { if code == 53 { self?.store.close() } }
        }) { monitors.append(escape) }
        if let inside = NSEvent.addLocalMonitorForEvents(matching: .leftMouseDown, handler: { [weak self] event in
            self?.mouseDown(in: event.window)
            return event
        }) { monitors.append(inside) }
    }

    /// A click in one of WindifyBar's own windows. A click on the taskbar
    /// closes a widget's popup, but not the drawer: arranging happens there.
    private func mouseDown(in window: NSWindow?) {
        store.popupAtMouseDown = nil
        guard let popup = store.popup, window !== panel else { return }
        let onTaskbar = window is TaskbarPanel
        if popup == .drawer && onTaskbar { return }
        if onTaskbar { store.popupAtMouseDown = popup }
        store.close()
    }

    private func track() {
        withObservationTracking {
            _ = store.popup
        } onChange: { [weak self] in
            Task { @MainActor in
                self?.update()
                self?.track()
            }
        }
    }

    private func content(for popup: WidgetStore.Popup) -> AnyView? {
        switch popup {
        case .drawer: AnyView(WidgetDrawer())
        case .widget(let id): store.widget(id)?.popup
        }
    }

    private func update() {
        guard let popup = store.popup, let content = content(for: popup) else {
            shown = nil
            panel.orderOut(nil)
            panel.contentView = nil
            return
        }
        guard popup != shown else { return }
        shown = popup
        let root = PopupChrome(content: content) { [weak self] size in self?.resize(to: size) }
            .environment(store)
        let host = NSHostingView(rootView: root)
        host.sizingOptions = []
        panel.contentView = host
        panel.appearance = TaskbarSettings.shared.appearance.nsAppearance
        size = host.fittingSize
        place()
        if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion || Store.isOverridden {
            panel.alphaValue = 1
            panel.orderFrontRegardless()
            return
        }
        panel.alphaValue = 0
        panel.orderFrontRegardless()
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = Win11.popupFade
            panel.animator().alphaValue = 1
        }, completionHandler: nil)
    }

    /// The popup's content changed size, such as a day with more events.
    private func resize(to next: CGSize) {
        guard next != size, next.width > 0, next.height > 0, store.popup != nil else { return }
        size = next
        place()
    }

    /// Above the taskbar: the drawer at its right end, a widget's popup over the widget.
    private func place() {
        let bar = store.barFrame()
        var x = bar.maxX - Win11.flyoutGap - size.width
        if case .widget(let id) = store.popup, let anchor = store.anchor(for: id) {
            x = min(bar.minX + anchor - size.width / 2, x)
        }
        let left = (NSScreen.screens.first { $0.frame.intersects(bar) }?.frame.minX ?? bar.minX) + Win11.flyoutGap
        panel.setFrame(CGRect(x: max(x, left), y: bar.maxY + Win11.flyoutGap, width: size.width, height: size.height), display: true)
    }

    // MARK: - The dragged widget

    private func trackDrag() {
        withObservationTracking {
            _ = store.dragging
            _ = store.pointer
        } onChange: { [weak self] in
            Task { @MainActor in
                self?.updateDrag()
                self?.trackDrag()
            }
        }
    }

    private func updateDrag() {
        guard let id = store.dragging, let widget = store.widget(id) else {
            ghost.orderOut(nil)
            ghost.contentView = nil
            return
        }
        if ghost.contentView == nil {
            let host = NSHostingView(rootView: GhostView(widget: widget).environment(store))
            host.sizingOptions = []
            ghost.contentView = host
            ghost.appearance = TaskbarSettings.shared.appearance.nsAppearance
            ghost.orderFrontRegardless()
        }
        let size = CGSize(width: widget.width, height: Win11.cell)
        ghost.setFrame(CGRect(x: store.pointer.x - size.width / 2, y: store.pointer.y - size.height / 2,
                              width: size.width, height: size.height), display: true)
    }
}

/// The frame every widget popup shares: the taskbar's material, rounded, with a hairline edge.
private struct PopupChrome: View {
    @Environment(\.colorScheme) private var scheme
    let content: AnyView
    let onSize: (CGSize) -> Void

    var body: some View {
        content
            .padding(Win11.popupPad)
            .fixedSize()
            .background {
                ZStack {
                    BehindWindowBlur()
                    Win11.barTint(scheme)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: Win11.popupRadius))
            .overlay { RoundedRectangle(cornerRadius: Win11.popupRadius).strokeBorder(Win11.barEdge(scheme), lineWidth: Win11.edge) }
            .onGeometryChange(for: CGSize.self) { $0.size } action: { onSize($0) }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
    }
}

/// The widget under the pointer while it is dragged.
private struct GhostView: View {
    @Environment(\.colorScheme) private var scheme
    let widget: any TaskbarWidget

    var body: some View {
        widget.face
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background {
                ZStack {
                    BehindWindowBlur()
                    Win11.barTint(scheme)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: Win11.cellRadius))
            .allowsHitTesting(false)
    }
}
