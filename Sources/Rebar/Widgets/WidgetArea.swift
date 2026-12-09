import SwiftUI

/// The widgets at the right end of the main taskbar.
struct WidgetArea: View {
    @Environment(WidgetStore.self) private var widgets
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        HStack(spacing: 0) {
            ForEach(widgets.shown, id: \.self) { id in
                if let widget = widgets.widget(id) {
                    WidgetCell(widget: widget, isFirst: id == widgets.shown.first)
                }
            }
            if widgets.visible.isEmpty && widgets.arranging {
                Text("Drop widgets here")
                    .font(Win11.widgetSubFont)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .frame(width: Win11.dropZone)
            }
        }
        .frame(height: Win11.cell)
        .overlay {
            // While the widget drawer is open, the outline shows where widgets go.
            if widgets.arranging {
                RoundedRectangle(cornerRadius: Win11.cellRadius)
                    .strokeBorder(Color.accentColor, style: StrokeStyle(lineWidth: Win11.edge, dash: [Win11.cellGap, Win11.cellGap]))
                    .allowsHitTesting(false)
            }
        }
        .padding(.trailing, Win11.widgetPad)
        .animation(Win11.motion, value: widgets.shown)
        .animation(Win11.motion, value: widgets.arranging)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Widgets")
    }
}

/// One widget on the taskbar: its face, the drag that moves or removes it, and its menu.
private struct WidgetCell: View {
    @Environment(WidgetStore.self) private var widgets
    @Environment(MenuController.self) private var menus
    let widget: any TaskbarWidget
    let isFirst: Bool

    var body: some View {
        let leaving = widgets.isLeaving(widget.id)
        widget.face
            .frame(width: leaving ? 0 : widget.width, height: Win11.cell)
            .clipped()
            .opacity(leaving ? 0 : widgets.dragging == widget.id ? Win11.dragFade : 1)
            .padding(.leading, isFirst || leaving ? 0 : Win11.widgetGap)
            .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).midX } action: { middle in
                widgets.setAnchor(middle, for: widget.id)
            }
            .simultaneousGesture(
                DragGesture(minimumDistance: Win11.dragStart)
                    .onChanged { _ in widgets.drag(widget.id, to: NSEvent.mouseLocation) }
                    .onEnded { _ in widgets.endDrag() }
            )
            // The widget's menu, drawn like Windows 11 (S-085).
            .rebarMenu(menus) { cell, bar, _ in menus.open(.widget(widget.id), centeredOn: cell.midX, above: bar) }
            .accessibilityElement(children: .contain)
            .accessibilityLabel(widget.name)
    }
}

/// The Windows 11 hover fill, for a widget or one of its buttons.
struct HoverFill: ViewModifier {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.isEnabled) private var isEnabled
    @State private var hovering = false

    func body(content: Content) -> some View {
        content
            .contentShape(Rectangle())
            .background(hovering && isEnabled ? Win11.cellHover(scheme) : .clear, in: RoundedRectangle(cornerRadius: Win11.cellRadius))
            .onHover { hovering = $0 }
            .animation(Win11.motion, value: hovering)
    }
}
