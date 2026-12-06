import SwiftUI
import WindifyBarKit

/// Recommended: recently added apps, then the files the user opened last.
struct StartRecommended: View {
    @Environment(StartModel.self) private var start
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let items = start.recommended
        VStack(alignment: .leading, spacing: Win11.startMenuGap) {
            StartHeader(title: "Recommended") {
                if start.needsFolderAccess {
                    Button("Allow…") { Task { await start.allowFiles() } }
                        .buttonStyle(StartLinkStyle())
                        .help("Let WindifyBar see the files you open in Desktop, Documents, and Downloads. macOS asks once for each folder.")
                        .accessibilityLabel("Allow WindifyBar to see your recent files")
                }
            }
            if items.isEmpty {
                Text(start.needsFolderAccess
                     ? "To list the files you opened last, allow WindifyBar to see Desktop, Documents, and Downloads."
                     : "Files you open and apps you add will show up here.")
                    .font(Win11.startRowFont)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, Win11.startCategoryPad)
                    .frame(height: Win11.startRow)
            } else {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: Win11.startMenuGap), count: 2),
                          alignment: .leading, spacing: 0) {
                    ForEach(items) { item in
                        switch item {
                        case .app(let app):
                            RecommendedRow(icon: IconPictures.shared.picture(.app(app.bundleID), size: Win11.startRowIcon, dark: scheme == .dark), title: app.name, detail: "Recently added") {
                                start.launch(app.bundleID)
                            }
                            .contextMenu { AppMenu(bundleID: app.bundleID) }
                        case .file(let file):
                            RecommendedRow(icon: IconPictures.shared.picture(.file(file.path), size: Win11.startRowIcon, dark: scheme == .dark), title: file.name,
                                           detail: Recommended.when(file.lastUsed, now: start.source.now)) {
                                start.open(file)
                            }
                            .contextMenu {
                                Button("Open file location") { start.reveal(file) }
                                Button("Remove from list") { start.remove(file) }
                            }
                        }
                    }
                }
            }
        }
    }
}

/// One recommended item: its icon, its name, and a line under it.
private struct RecommendedRow: View {
    let icon: NSImage
    let title: String
    let detail: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: Win11.startCategoryPad) {
                Image(nsImage: icon)
                    .resizable()
                    .interpolation(.high)
                    .frame(width: Win11.startRowIcon, height: Win11.startRowIcon)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(Win11.startRowFont)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Text(detail)
                        .font(Win11.startSubFont)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, Win11.startCategoryPad)
            .frame(height: Win11.startRow)
        }
        .buttonStyle(StartFillStyle(isOn: false))
        .help(title)
        .accessibilityLabel("\(title), \(detail)")
    }
}
