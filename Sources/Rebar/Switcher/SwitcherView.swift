import SwiftUI
import RebarKit

/// The Windows 11-style window switcher: a centered translucent panel showing
/// a wrapping grid of open and minimized windows with live thumbnails.
struct SwitcherView: View {
    @Environment(TaskbarModel.self) private var model
    @Environment(Thumbnails.self) private var thumbnails
    @Environment(\.colorScheme) private var scheme
    let switcher: SwitcherModel
    /// The windows on the cards. They stay after the switcher closes, so the cards do too.
    let windows: [WindowInfo]
    let layout: SwitcherLayout.Spec
    /// Pictures to show instead of the live ones while the panel is hidden.
    let still: [UInt32: CGImage]?

    var body: some View {
        Group {
            if layout.scrolls {
                ScrollViewReader { proxy in
                    ScrollView {
                        grid
                            .background { OverlayScroller() }
                    }
                    .onChange(of: switcher.selectedIndex) {
                        proxy.scrollTo(switcher.selectedIndex, anchor: .center)
                    }
                    // The grid is still where the last session left it.
                    .onChange(of: switcher.isOpen, initial: true) {
                        if switcher.isOpen { proxy.scrollTo(switcher.selectedIndex, anchor: .center) }
                    }
                }
            } else {
                grid
            }
        }
        .frame(width: layout.panelSize.width, height: layout.panelSize.height)
        .background { SurfaceBackground() }
        .clipShape(RoundedRectangle(cornerRadius: Win11.switcherRadius))
        .overlay {
            RoundedRectangle(cornerRadius: Win11.switcherRadius)
                .strokeBorder(Win11.barEdge(scheme), lineWidth: Win11.edge)
        }
        .focusEffectDisabled()
        .gridArea("switcher", inset: Win11.switcherPad)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Window switcher")
    }

    private var grid: some View {
        VStack(alignment: .center, spacing: Win11.switcherGap) {
            ForEach(Array(layout.rows.enumerated()), id: \.offset) { _, row in
                HStack(spacing: Win11.switcherGap) {
                    ForEach(row, id: \.self) { index in
                        if windows.indices.contains(index) {
                            let window = windows[index]
                            SwitcherCard(
                                window: window,
                                image: (still ?? thumbnails.images)[window.id],
                                showsIcon: still == nil && (thumbnails.failed.contains(window.id)
                                    || (!thumbnails.samples && !Thumbnails.isAllowed)),
                                isSelected: index == switcher.selectedIndex,
                                isOpen: switcher.isOpen,
                                width: layout.cardWidth,
                                height: layout.cardHeight,
                                onPick: { switcher.pick(window) }
                            )
                            // The place, not the window: a new order changes cards, never makes them again.
                            .id(index)
                            .gridProbe("card-\(index)", area: "switcher", edge: nil)
                        }
                    }
                }
            }
        }
        .padding(Win11.switcherPad)
    }
}

/// One window card inside the window switcher: app icon (with optional browser
/// profile mark), window title, minimized indicator, and live thumbnail.
private struct SwitcherCard: View {
    @Environment(TaskbarModel.self) private var model
    @Environment(\.colorScheme) private var scheme
    let window: WindowInfo
    let image: CGImage?
    let showsIcon: Bool
    let isSelected: Bool
    let isOpen: Bool
    let width: CGFloat
    let height: CGFloat
    let onPick: () -> Void
    @State private var hovering = false

    private var thumbHeight: CGFloat {
        max(0, height - 3 * Win11.switcherCardPad - Win11.switcherCardHeader)
    }

    private var title: String {
        window.title.isEmpty ? AppCatalog.shared.name(for: window.bundleID) : window.title
    }

    private var mark: TaskbarModel.ProfileMark? {
        model.profileMark(for: window)
    }

    private var cardFill: Color {
        if isSelected { return Win11.cellActive(scheme) }
        return hovering ? Win11.cellHover(scheme) : .clear
    }

    var body: some View {
        Button(action: onPick) {
            VStack(spacing: Win11.switcherCardPad) {
                header
                thumbnail
            }
            .padding(Win11.switcherCardPad)
            .frame(width: width, height: height)
            .background(cardFill, in: RoundedRectangle(cornerRadius: Win11.switcherCardRadius))
            .overlay {
                if isSelected {
                    RoundedRectangle(cornerRadius: Win11.switcherCardRadius)
                        .strokeBorder(Color.accentColor, lineWidth: Win11.switcherSelectionBorder)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        // A panel that leaves the screen does not say the pointer left the card.
        .onChange(of: isOpen) { if !isOpen { hovering = false } }
        .help(title)
        .accessibilityLabel(accessibilityTitle)
        .accessibilityValue(window.isMinimized ? "minimized" : "")
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }

    private var accessibilityTitle: String {
        let app = AppCatalog.shared.name(for: window.bundleID)
        let base = mark.map { "\(app), \($0.name)" } ?? app
        return window.title.isEmpty || window.title == app ? base : "\(title), \(base)"
    }

    private var header: some View {
        HStack(spacing: Win11.switcherCardPad) {
            iconWithMark
            Text(title)
                .font(Win11.titleFont)
                .foregroundStyle(window.isMinimized ? .secondary : .primary)
                .lineLimit(1)
                .truncationMode(.tail)
            Spacer(minLength: 0)
            if window.isMinimized {
                Image(systemName: "minus.square")
                    .font(Win11.switcherMinimizedFont)
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
            }
        }
        .frame(height: Win11.switcherCardHeader)
    }

    private func icon(_ size: CGFloat) -> Image {
        Image(nsImage: IconPictures.shared.picture(.app(window.bundleID), size: size, dark: scheme == .dark))
    }

    private var iconWithMark: some View {
        ZStack(alignment: .bottomTrailing) {
            icon(Win11.titleIcon)
                .resizable()
                .frame(width: Win11.titleIcon, height: Win11.titleIcon)
            if let mark {
                if let picture = mark.picture {
                    Image(decorative: picture, scale: 2)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                        .frame(width: Win11.switcherMark, height: Win11.switcherMark)
                        .clipShape(Circle())
                } else {
                    Circle()
                        .fill(Win11.profileMarks[mark.color % Win11.profileMarks.count])
                        .frame(width: Win11.switcherMark, height: Win11.switcherMark)
                        .overlay {
                            Text(mark.letter)
                                .font(Win11.switcherMarkFont)
                                .foregroundStyle(Win11.profileMarkText)
                        }
                }
            }
        }
    }

    private var thumbnail: some View {
        ZStack {
            RoundedRectangle(cornerRadius: Win11.cellRadius)
                .fill(Win11.thumbFill(scheme))
            if let image {
                Image(decorative: image, scale: 2)
                    .resizable()
                    .interpolation(.high)
                    .aspectRatio(contentMode: .fit)
                    .clipShape(RoundedRectangle(cornerRadius: Win11.cellRadius))
                    .shadow(color: .black.opacity(Win11.thumbShadow), radius: Win11.cellGap)
                    .opacity(window.isMinimized ? 0.6 : 1)
            } else if showsIcon || window.isMinimized {
                icon(Win11.cell)
                    .resizable()
                    .frame(width: Win11.cell, height: Win11.cell)
                    .opacity(window.isMinimized ? 0.5 : 1)
            }
        }
        .frame(height: thumbHeight)
    }
}
