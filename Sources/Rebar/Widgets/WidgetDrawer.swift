import SwiftUI

/// The widget drawer: every widget there is, to add to or remove from the taskbar.
struct WidgetDrawer: View {
    @Environment(WidgetStore.self) private var widgets

    var body: some View {
        VStack(alignment: .leading, spacing: Space.md) {
            HStack {
                Text("Widgets").font(.headline)
                Spacer()
                Button("Done") { widgets.close() }
                    .help("Close the widget drawer")
            }
            HStack(alignment: .top, spacing: Space.md) {
                ForEach(widgets.all, id: \.id) { widget in
                    WidgetCard(widget: widget)
                }
            }
            Text("Drag a widget onto the taskbar, or double-click it. Drag it off the taskbar to remove it.")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Widget drawer")
    }
}

private struct WidgetCard: View {
    @Environment(WidgetStore.self) private var widgets
    @Environment(\.colorScheme) private var scheme
    let widget: any TaskbarWidget

    private var isPlaced: Bool { widgets.isPlaced(widget.id) }

    var body: some View {
        VStack(alignment: .leading, spacing: Space.sm) {
            WidgetPreview(widget: widget)
                .frame(maxWidth: .infinity)
                .frame(height: Win11.drawerPreview)
                .background(Win11.thumbFill(scheme), in: RoundedRectangle(cornerRadius: Win11.cellRadius))
            HStack {
                Text(widget.name).font(.body.weight(.semibold))
                Spacer()
                if isPlaced {
                    Label("On taskbar", systemImage: "checkmark.circle.fill")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            Text(widget.summary)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .lineLimit(2, reservesSpace: true)
            HStack {
                Spacer()
                if isPlaced {
                    Button("Remove from taskbar") { widgets.remove(widget.id) }
                } else {
                    Button("Add to taskbar") { widgets.add(widget.id) }
                }
            }
        }
        .padding(Space.md)
        .frame(width: Win11.drawerCard)
        .background(Win11.thumbFill(scheme), in: RoundedRectangle(cornerRadius: Win11.popupRadius))
        .contentShape(Rectangle())
        .opacity(widgets.dragging == widget.id ? Win11.dragFade : 1)
        .onTapGesture(count: 2) { widgets.add(widget.id) }
        .gesture(
            DragGesture(minimumDistance: Win11.dragStart)
                .onChanged { _ in widgets.drag(widget.id, to: NSEvent.mouseLocation) }
                .onEnded { _ in widgets.endDrag() }
        )
        .help("Drag onto the taskbar, or double-click")
        .accessibilityElement(children: .contain)
        .accessibilityLabel(widget.name)
    }
}

/// A widget's face at Windows 11's own size, whatever the Size setting, and not clickable.
struct WidgetPreview: View {
    let widget: any TaskbarWidget

    var body: some View {
        let scale = Win11.scale
        widget.face
            .frame(width: widget.width, height: Win11.cell)
            .scaleEffect(1 / scale)
            .frame(width: widget.width / scale, height: Win11.cell / scale)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}
