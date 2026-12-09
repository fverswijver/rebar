import SwiftUI

/// A Rebar menu as Windows 11 draws one: the taskbar's material, rounded,
/// a hairline edge, and rows with an icon and a label. The second menu
/// (S-084) sits beside the row that opened it, its bottom level with that row's.
struct MenuView: View {
    let menu: MenuController
    let items: [MenuItem]
    let more: [MenuItem]
    let moreOwner: String?
    let moreOnLeft: Bool

    var body: some View {
        HStack(alignment: .bottom, spacing: Win11.menuMoreGap) {
            if moreOnLeft { moreMenu }
            MenuCard(menu: menu, items: items, inMore: false, moreOwner: moreOwner)
            if !moreOnLeft { moreMenu }
        }
        .fixedSize()
        .coordinateSpace(.named(MenuCard.space))
        .onPreferenceChange(RowFrames.self) { frames in
            MainActor.assumeIsolated { menu.rowFrames = frames }
        }
    }

    @ViewBuilder
    private var moreMenu: some View {
        if !more.isEmpty {
            MenuCard(menu: menu, items: more, inMore: true, moreOwner: nil)
                .padding(.bottom, belowOwner)
        }
    }

    /// How far the owner row's bottom is above the first menu's bottom: the
    /// second menu's bottom goes there, so it grows upward and never below the first.
    private var belowOwner: CGFloat {
        guard let index = items.firstIndex(where: { $0.id == moreOwner }) else { return 0 }
        return items[(index + 1)...].reduce(Win11.menuPad) { total, item in
            switch item.kind {
            case .row: total + Win11.menuRow
            case .heading: total + Win11.menuHeading
            case .separator: total + Win11.edge + 2 * Win11.menuSeparatorGap
            }
        }
    }
}

/// Each row's frame in the menu panel, for letting go of the right button over it.
private struct RowFrames: PreferenceKey {
    static let defaultValue: [String: CGRect] = [:]
    static func reduce(value: inout [String: CGRect], nextValue: () -> [String: CGRect]) {
        value.merge(nextValue()) { $1 }
    }
}

/// One menu's card: its rows on the taskbar's material.
private struct MenuCard: View {
    static let space = "menu"
    @Environment(\.colorScheme) private var scheme
    let menu: MenuController
    let items: [MenuItem]
    let inMore: Bool
    let moreOwner: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(items) { item in
                switch item.kind {
                case .heading(let title):
                    Text(title)
                        .font(Win11.menuHeadingFont)
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, Win11.menuRowInset)
                        .frame(height: Win11.menuHeading, alignment: .bottom)
                        .accessibilityAddTraits(.isHeader)
                case .separator:
                    Win11.barEdge(scheme)
                        .frame(height: Win11.edge)
                        .padding(.vertical, Win11.menuSeparatorGap)
                        .padding(.horizontal, -Win11.menuPad)
                        .accessibilityHidden(true)
                case .row(let row):
                    MenuRowView(menu: menu, row: row, inMore: inMore, isOwner: row.id == moreOwner)
                }
            }
        }
        .padding(Win11.menuPad)
        .frame(minWidth: Win11.menuMinWidth, maxWidth: Win11.menuMaxWidth, alignment: .leading)
        .fixedSize(horizontal: false, vertical: true)
        .background {
            ZStack {
                BehindWindowBlur()
                Win11.barTint(scheme)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: Win11.popupRadius))
        .overlay { RoundedRectangle(cornerRadius: Win11.popupRadius).strokeBorder(Win11.barEdge(scheme), lineWidth: Win11.edge) }
        .accessibilityElement(children: .contain)
    }
}

private struct MenuRowView: View {
    @Environment(\.colorScheme) private var scheme
    let menu: MenuController
    let row: MenuRow
    let inMore: Bool
    let isOwner: Bool

    private var isHighlighted: Bool {
        menu.state.highlighted == row.id && menu.state.inMore == inMore || isOwner
    }

    var body: some View {
        HStack(spacing: Win11.menuIconGap) {
            picture
            Text(row.title)
                .font(Win11.menuFont)
                .lineLimit(1)
                .truncationMode(row.truncation)
            Spacer(minLength: Win11.menuIconGap)
            if !row.more.isEmpty {
                Button { menu.toggleMore(for: row.id) } label: {
                    Image(systemName: "chevron.right")
                        .font(Win11.menuChevronFont)
                        .foregroundStyle(.secondary)
                        .frame(width: Win11.menuIcon, height: Win11.menuRow)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("More for this app")
                .accessibilityLabel("More")
            }
        }
        .padding(.horizontal, Win11.menuRowInset)
        .frame(height: Win11.menuRow)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(isHighlighted ? Win11.cellHover(scheme) : .clear, in: RoundedRectangle(cornerRadius: Win11.menuRowRadius))
        .contentShape(Rectangle())
        .onTapGesture { menu.choose(row.id) }
        .onHover { inside in if inside { menu.hover(row.id, inMore: inMore) } }
        .rebarMenu(menu) { _, _, _ in menu.rightClick(row: row.id) }
        .background {
            GeometryReader { proxy in
                Color.clear.preference(key: RowFrames.self, value: [row.id: proxy.frame(in: .named(MenuCard.space))])
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(row.title)
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { menu.choose(row.id) }
    }

    @ViewBuilder
    private var picture: some View {
        switch row.picture {
        case .symbol(let name):
            Image(systemName: name)
                .font(Win11.menuSymbolFont)
                .frame(width: Win11.menuIcon, height: Win11.menuIcon)
                .accessibilityHidden(true)
        case .app(let bundleID):
            // Drawn once and kept, never an NSWorkspace icon drawn again each time.
            Image(nsImage: IconPictures.shared.picture(.app(bundleID), size: Win11.menuIcon, dark: scheme == .dark))
                .frame(width: Win11.menuIcon, height: Win11.menuIcon)
                .overlay(alignment: .bottomTrailing) { mark }
                .accessibilityHidden(true)
        case nil:
            Color.clear.frame(width: Win11.menuIcon, height: Win11.menuIcon)
        }
    }

    @ViewBuilder
    private var mark: some View {
        if let mark = row.mark {
            Group {
                if let picture = mark.picture {
                    Image(decorative: picture, scale: 1).resizable()
                } else {
                    Text(mark.letter)
                        .font(Win11.menuMarkFont)
                        .foregroundStyle(Win11.profileMarkText)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(Win11.profileMarks[mark.color % Win11.profileMarks.count])
                }
            }
            .frame(width: Win11.menuMark, height: Win11.menuMark)
            .clipShape(Circle())
        }
    }
}
