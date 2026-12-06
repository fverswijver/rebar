import SwiftUI
import WindifyBarKit

/// All: every app on the Mac, by category, as a grid, or as a list.
struct StartAll: View {
    @Environment(StartModel.self) private var start

    private var columns: Int {
        StartLayout.columns(width: Win11.startWidth, margin: Win11.startMargin, tile: Win11.startTile.width)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Win11.startMenuGap) {
            StartHeader(title: "All") {
                Button { start.toggle(.view) } label: {
                    HStack(spacing: Win11.startMenuPad) {
                        Text(start.view.title)
                        Image(systemName: "chevron.down").font(Win11.startChevron)
                    }
                }
                .buttonStyle(StartLinkStyle())
                .help("Choose how All is shown")
                .accessibilityLabel("View: \(start.view.title)")
                // The menu itself is drawn by StartView, above everything else in Start.
                .anchorPreference(key: ViewMenuAnchor.self, value: .bounds) { $0 }
            }
            if start.apps.isEmpty {
                Text("Looking for apps…")
                    .font(Win11.startRowFont)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, Win11.startCategoryPad)
                    .frame(height: Win11.startRow)
            } else {
                switch start.view {
                case .category: categories
                case .grid: grid
                case .list: list
                }
            }
        }
    }

    // MARK: - Category

    @ViewBuilder
    private var categories: some View {
        if let name = start.openCategory, let group = start.groups.first(where: { $0.name == name }) {
            VStack(alignment: .leading, spacing: Win11.startMenuGap) {
                Button { start.openCategory = nil } label: {
                    HStack(spacing: Win11.startMenuPad) {
                        Image(systemName: "chevron.left").font(Win11.startChevron)
                        Text(group.name)
                    }
                }
                .buttonStyle(StartLinkStyle())
                .padding(.horizontal, Win11.startCategoryPad)
                .help("Back to every category")
                tiles(group.apps)
            }
        } else {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: Win11.startCategoryPad), count: 4),
                      alignment: .leading, spacing: Win11.startCategoryPad) {
                ForEach(start.groups) { CategoryCard(group: $0) }
            }
            .padding(.horizontal, Win11.startCategoryPad)
        }
    }

    // MARK: - Grid and List

    private func tiles(_ apps: [LibraryApp]) -> some View {
        LazyVGrid(columns: Array(repeating: GridItem(.fixed(Win11.startTile.width), spacing: 0), count: columns),
                  alignment: .leading, spacing: 0) {
            ForEach(apps) { AppTile(bundleID: $0.bundleID, name: $0.name) }
        }
    }

    private var grid: some View {
        LazyVStack(alignment: .leading, spacing: Win11.startMenuGap) {
            ForEach(start.sections) { section in
                letter(section.letter)
                tiles(section.apps)
            }
        }
    }

    private var list: some View {
        LazyVStack(alignment: .leading, spacing: 0) {
            ForEach(start.sections) { section in
                letter(section.letter)
                ForEach(section.apps) { AppRow(app: $0) }
            }
        }
    }

    private func letter(_ text: String) -> some View {
        Text(text)
            .font(Win11.startHeaderFont)
            .foregroundStyle(.secondary)
            .padding(.horizontal, Win11.startCategoryPad)
            .frame(height: Win11.startLetter)
            .accessibilityAddTraits(.isHeader)
    }
}

/// Where the view button of All sits, so its menu can open under it.
struct ViewMenuAnchor: PreferenceKey {
    static let defaultValue: Anchor<CGRect>? = nil
    static func reduce(value: inout Anchor<CGRect>?, nextValue: () -> Anchor<CGRect>?) {
        value = nextValue() ?? value
    }
}

/// The menu of the view button: Category, Grid, List.
struct ViewMenu: View {
    @Environment(StartModel.self) private var start

    var body: some View {
        StartMenuCard {
            ForEach(StartModel.AllView.allCases) { view in
                StartMenuRow(title: view.title, symbol: nil, isChecked: start.view == view) {
                    start.view = view
                    start.openCategory = nil
                    start.menu = nil
                }
            }
        }
        .accessibilityLabel("View")
    }
}

/// One category: a card with its first apps, and its name under it. With
/// more than four apps, the last place opens the whole category.
private struct CategoryCard: View {
    @Environment(StartModel.self) private var start
    @Environment(\.colorScheme) private var scheme
    let group: AppLibrary.Group

    private var hasMore: Bool { group.apps.count > 4 }
    private var first: [LibraryApp] { Array(group.apps.prefix(hasMore ? 3 : 4)) }
    private var rest: [LibraryApp] { hasMore ? Array(group.apps.dropFirst(3).prefix(4)) : [] }

    var body: some View {
        VStack(alignment: .leading, spacing: Win11.startMenuGap) {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: Win11.startMenuGap), count: 2), spacing: Win11.startMenuGap) {
                ForEach(first) { app in
                    Button { start.launch(app.bundleID) } label: {
                        Image(nsImage: IconPictures.shared.picture(.app(app.bundleID), size: Win11.startCategoryIcon, dark: scheme == .dark))
                            .resizable()
                            .interpolation(.high)
                            .frame(width: Win11.startCategoryIcon, height: Win11.startCategoryIcon)
                            .frame(maxWidth: .infinity)
                            .frame(height: Win11.startRow)
                    }
                    .buttonStyle(StartFillStyle(isOn: false))
                    .contextMenu { AppMenu(bundleID: app.bundleID) }
                    .help(app.name)
                    .accessibilityLabel(app.name)
                }
                if hasMore { more }
            }
            // Two rows always, so every card is the same height.
            .frame(height: 2 * Win11.startRow + Win11.startMenuGap, alignment: .top)
            .padding(Win11.startCategoryPad)
            .background(Win11.startCard(scheme), in: RoundedRectangle(cornerRadius: Win11.startRadius))
            .overlay { RoundedRectangle(cornerRadius: Win11.startRadius).strokeBorder(Win11.barEdge(scheme), lineWidth: Win11.edge) }
            Text(group.name)
                .font(Win11.startLabelFont)
                .lineLimit(1)
                .padding(.horizontal, Win11.startMenuPad)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(group.name)
    }

    /// The next apps in small, as one button for the whole category.
    private var more: some View {
        Button { start.openCategory = group.name } label: {
            LazyVGrid(columns: Array(repeating: GridItem(.fixed(Win11.startCategoryMini), spacing: Win11.startMenuPad), count: 2),
                      spacing: Win11.startMenuPad) {
                ForEach(rest) { app in
                    Image(nsImage: IconPictures.shared.picture(.app(app.bundleID), size: Win11.startCategoryMini, dark: scheme == .dark))
                        .resizable()
                        .frame(width: Win11.startCategoryMini, height: Win11.startCategoryMini)
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: Win11.startRow)
        }
        .buttonStyle(StartFillStyle(isOn: false))
        .help("Show all \(group.apps.count) apps in \(group.name)")
        .accessibilityLabel("All of \(group.name), \(group.apps.count) apps")
    }
}

/// One app as a row, for List view.
private struct AppRow: View {
    @Environment(StartModel.self) private var start
    @Environment(\.colorScheme) private var scheme
    let app: LibraryApp

    var body: some View {
        Button { start.launch(app.bundleID) } label: {
            HStack(spacing: Win11.startCategoryPad) {
                Image(nsImage: IconPictures.shared.picture(.app(app.bundleID), size: Win11.startListIcon, dark: scheme == .dark))
                    .resizable()
                    .interpolation(.high)
                    .frame(width: Win11.startListIcon, height: Win11.startListIcon)
                Text(app.name)
                    .font(Win11.startRowFont)
                    .lineLimit(1)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, Win11.startCategoryPad)
            .frame(height: Win11.startListRow)
        }
        .buttonStyle(StartFillStyle(isOn: false))
        .contextMenu { AppMenu(bundleID: app.bundleID) }
        .accessibilityLabel(app.name)
    }
}
