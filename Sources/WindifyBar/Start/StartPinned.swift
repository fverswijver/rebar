import SwiftUI
import WindifyBarKit

/// Pinned: the apps the user pinned to Start, two rows until "Show all".
struct StartPinned: View {
    @Environment(StartModel.self) private var start

    private var columns: Int {
        StartLayout.columns(width: Win11.startWidth, margin: Win11.startMargin, tile: Win11.startTile.width)
    }

    var body: some View {
        let all = start.shownPinned
        let more = StartLayout.needsShowAll(count: all.count, columns: columns)
        let shown = start.showsAllPinned || !more ? all : Array(all.prefix(StartLayout.collapsedCount(columns: columns)))
        VStack(alignment: .leading, spacing: Win11.startMenuGap) {
            StartHeader(title: "Pinned") {
                if more {
                    Button { start.showsAllPinned.toggle() } label: {
                        HStack(spacing: Win11.startMenuPad) {
                            Text(start.showsAllPinned ? "Show less" : "Show all")
                            Image(systemName: start.showsAllPinned ? "chevron.up" : "chevron.right").font(Win11.startChevron)
                        }
                    }
                    .buttonStyle(StartLinkStyle())
                    .help(start.showsAllPinned ? "Show two rows of pinned apps" : "Show every pinned app")
                }
            }
            if all.isEmpty {
                Text("Right-click an app and choose \u{201C}Pin to Start\u{201D} to keep it here.")
                    .font(Win11.startRowFont)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, Win11.startCategoryPad)
                    .frame(height: Win11.startRow)
            } else {
                grid(shown)
            }
        }
    }

    private func grid(_ shown: [String]) -> some View {
        let rows = (shown.count + columns - 1) / columns
        let size = CGSize(width: CGFloat(columns) * Win11.startTile.width, height: CGFloat(rows) * Win11.startTile.height)
        return LazyVGrid(columns: Array(repeating: GridItem(.fixed(Win11.startTile.width), spacing: 0), count: columns),
                         alignment: .leading, spacing: 0) {
            ForEach(shown, id: \.self) { id in
                let dragged = start.dragging == id
                AppTile(bundleID: id, name: AppCatalog.shared.name(for: id))
                    .scaleEffect(dragged ? Win11.liftScale : 1)
                    .offset(dragged ? start.dragOffset : .zero) // grid: ok follows the pointer while dragging
                    .zIndex(dragged ? 1 : 0)
                    .simultaneousGesture(
                        DragGesture(minimumDistance: Win11.dragStart, coordinateSpace: .named("pinned"))
                            .onChanged { value in
                                // Half a tile of slack around the grid still counts as inside.
                                let slack = Win11.startTile.height / 2
                                let inside = CGRect(origin: .zero, size: size).insetBy(dx: -slack, dy: -slack).contains(value.location)
                                start.drag(id, translation: value.translation, inside: inside, columns: columns, count: shown.count)
                            }
                            .onEnded { _ in start.endDrag() }
                    )
            }
        }
        .frame(width: size.width, alignment: .leading)
        .coordinateSpace(.named("pinned"))
        .animation(Win11.motion, value: shown)
    }
}

/// One app as a tile: its icon with its name under it. Used by Pinned, by
/// All in Grid view, and by an open category.
struct AppTile: View {
    @Environment(StartModel.self) private var start
    @Environment(\.colorScheme) private var scheme
    let bundleID: String
    let name: String

    var body: some View {
        Button { start.launch(bundleID) } label: {
            VStack(spacing: Win11.startMenuPad) {
                Image(nsImage: IconPictures.shared.picture(.app(bundleID), size: Win11.startTileIcon, dark: scheme == .dark))
                    .resizable()
                    .interpolation(.high)
                    .frame(width: Win11.startTileIcon, height: Win11.startTileIcon)
                Text(name)
                    .font(Win11.startLabelFont)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .frame(height: Win11.startTileLabel, alignment: .top)
            }
            .padding(.horizontal, Win11.startMenuPad)
            .frame(width: Win11.startTile.width, height: Win11.startTile.height)
        }
        .buttonStyle(StartFillStyle(isOn: false))
        .contextMenu { AppMenu(bundleID: bundleID) }
        .help(name)
        .accessibilityLabel(name)
    }
}

/// The right-click menu of an app anywhere in Start.
struct AppMenu: View {
    @Environment(StartModel.self) private var start
    @Environment(TaskbarModel.self) private var model
    let bundleID: String

    var body: some View {
        if start.isPinned(bundleID) {
            Button("Unpin from Start") { start.unpin(bundleID) }
        } else {
            Button("Pin to Start") { start.pin(bundleID) }
        }
        if model.isPinned(bundleID) {
            Button("Unpin from taskbar") { model.unpin(bundleID) }
        } else {
            Button("Pin to taskbar") { model.pin(bundleID) }
        }
    }
}
