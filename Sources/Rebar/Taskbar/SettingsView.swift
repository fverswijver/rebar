import AppKit
import RebarKit
import ServiceManagement
import SwiftUI
import UniformTypeIdentifiers

/// The pages of Taskbar Settings, in the sidebar's order: one per kind of setting.
enum SettingsPage: String, CaseIterable, Identifiable {
    case taskbar, appIcons, apps, switcher, start, widgets, system

    var id: String { rawValue }

    var title: String {
        switch self {
        case .taskbar: "Taskbar"
        case .appIcons: "App Icons"
        case .apps: "Apps"
        case .switcher: "Switcher"
        case .start: "Start"
        case .widgets: "Widgets"
        case .system: "System"
        }
    }

    var symbol: String {
        switch self {
        case .taskbar: "dock.rectangle"
        case .appIcons: "app.badge"
        case .apps: "macwindow.on.rectangle"
        case .switcher: "rectangle.stack"
        case .start: "square.grid.2x2"
        case .widgets: "widget.small"
        case .system: "gearshape"
        }
    }
}

/// The Taskbar Settings window: a sidebar of pages, like System Settings,
/// and one grouped Form per page. Settings apply at once.
struct SettingsView: View {
    @Bindable private var settings = TaskbarSettings.shared
    /// Widgets list their own settings; this window does not know which widgets exist.
    var widgets: WidgetStore?
    /// The global event tap, used while recording a custom switcher shortcut.
    var switcherTap: SwitcherTap?
    /// Permissions state, so the Window Switcher page can link to Permissions when Accessibility is off.
    var permissions: Permissions?
    var showPermissions: () -> Void = {}

    static let openSize = NSSize(width: 716, height: 540)
    private static let sidebarWidth: CGFloat = 200
    private static let minWidth: CGFloat = 640
    private static let minHeight: CGFloat = 400

    /// Widgets has a page only while a widget has settings of its own.
    private var pages: [SettingsPage] {
        let hasWidgets = widgets?.all.contains { $0.settings != nil } ?? false
        return SettingsPage.allCases.filter { $0 != .widgets || hasWidgets }
    }

    private var page: SettingsPage { pages.contains(settings.settingsPage) ? settings.settingsPage : .taskbar }

    var body: some View {
        NavigationSplitView {
            // Rows are keyed by the page itself, the same type as the selection.
            List(pages, id: \.self, selection: Binding { page } set: { if let next = $0 { settings.settingsPage = next } }) { page in
                Label(page.title, systemImage: page.symbol)
            }
            .navigationSplitViewColumnWidth(Self.sidebarWidth)
            .toolbar(removing: .sidebarToggle)
        } detail: {
            Group {
                switch page {
                case .taskbar: TaskbarPage()
                case .appIcons: AppIconsPage()
                case .apps: AppsPage()
                case .switcher: SwitcherPage(tap: switcherTap, permissions: permissions, showPermissions: showPermissions)
                case .start: StartPage()
                case .widgets: WidgetsPage(widgets: widgets)
                case .system: SystemPage()
                }
            }
            .formStyle(.grouped)
            .navigationTitle(page.title)
        }
        .frame(minWidth: Self.minWidth, minHeight: Self.minHeight)
        .noInitialFocus()
    }
}

// MARK: - Pages

private struct TaskbarPage: View {
    @Bindable private var settings = TaskbarSettings.shared
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        Form {
            Section {
                SettingsSlider(title: "Size", value: $settings.scale, range: TaskbarSettings.sizeRange, step: nil,
                               shows: "\(Int((settings.scale * 100).rounded()))%",
                               help: "How large the taskbar is: 100% is Windows 11's own size")
                Picker("Appearance", selection: $settings.appearance) {
                    ForEach(BarAppearance.allCases) { choice in
                        Text(choice.title).tag(choice)
                    }
                }
                .pickerStyle(.radioGroup)
                .horizontalRadioGroupLayout()
            } footer: {
                Text("Size also sets how large the app icons are. Appearance keeps the taskbar light or dark, or follows the Mac.")
            }
            Section {
                Toggle("Transparency effects", isOn: $settings.transparency.isOn)
                    .help("Let what is behind the taskbar, Start, and menus show through")
                Picker("Type", selection: $settings.transparency.kind) {
                    ForEach(TransparencyKind.allCases) { kind in
                        Text(kind.title).tag(kind)
                    }
                }
                .disabled(!settings.transparency.isOn)
                SettingsSlider(title: "Strength", value: $settings.transparency.strength, range: 0...1, step: nil,
                               shows: "\(Int((settings.transparency.strength * 100).rounded()))%",
                               help: "How much of the windows behind or the wallpaper shows through")
                    .disabled(!settings.transparency.isOn)
            } header: {
                Text("Transparency")
            } footer: {
                Text(reduceTransparency
                     ? "Reduce transparency is on in System Settings, so Rebar stays solid."
                     : "Acrylic blurs the windows behind the taskbar, Start, and menus. Mica tints them with your wallpaper instead.")
            }
            Section {
                SettingsSlider(title: "Thumbnail size", value: $settings.thumbnailScale,
                               range: TaskbarSettings.thumbnailScaleRange, step: nil,
                               shows: "\(Int((settings.thumbnailScale * 100).rounded()))%",
                               help: "How large thumbnails are in the thumbnail picker: 100% is Windows 11's own size")
            } header: {
                Text("Thumbnails")
            } footer: {
                Text("100% is Windows 11's own size. Thumbnails shrink automatically when many windows are open.")
            }
        }
    }
}

private struct AppIconsPage: View {
    @Bindable private var settings = TaskbarSettings.shared

    var body: some View {
        Form {
            Section {
                SettingsSlider(title: "Icon size", value: $settings.iconPoints, range: TaskbarSettings.iconRange, step: 1,
                               shows: "\(Int(settings.iconPoints.rounded())) pt",
                               help: "How large the app icons are inside the taskbar")
                SettingsSlider(title: "Icon spacing", value: $settings.iconSpacing, range: TaskbarSettings.spacingRange, step: 1,
                               shows: "\(Int(settings.iconSpacing.rounded())) pt",
                               help: "How much room there is between app icons: 4 pt is Windows 11's own")
                SettingsSlider(title: "Icon lift", value: $settings.iconLift, range: TaskbarSettings.liftRange, step: 1,
                               shows: "\(Int(settings.iconLift.rounded())) pt",
                               help: "How far the app icons sit above the middle of the taskbar, clear of the indicator")
            } footer: {
                Text("Sizes are at 100% Size; the taskbar's Size scales them.")
            }
            Section {
                Toggle("Show browser profiles as separate icons", isOn: $settings.separateProfiles)
                Toggle("Show profile pictures instead of letters", isOn: $settings.profilePictures)
                    .disabled(!settings.separateProfiles)
            } footer: {
                Text("Each profile of Edge, Chrome, Brave, Vivaldi, Arc, or Helium gets its own app icon with the profile's first letter, as on Windows 11. Pictures come from the profile button in the browser's windows and need Screen Recording, as thumbnails do.")
            }
        }
    }
}

private struct AppsPage: View {
    @Bindable private var settings = TaskbarSettings.shared

    var body: some View {
        Form {
            Section {
                Toggle("Quit an app when its last window closes", isOn: $settings.quitOnLastWindow)
                if settings.quitOnLastWindow {
                    ForEach(settings.keepRunning, id: \.self) { id in
                        LabeledContent {
                            Button("Remove") { settings.keepRunning.removeAll { $0 == id } }
                                .accessibilityLabel("Remove \(AppCatalog.shared.name(for: id)) from the Keep running list")
                        } label: {
                            Label {
                                Text(AppCatalog.shared.name(for: id))
                            } icon: {
                                Image(nsImage: AppCatalog.shared.icon(for: id)).resizable().frame(width: Space.xl, height: Space.xl)
                            }
                        }
                    }
                    Button("Add App…") { addKeptApp() }
                }
            } footer: {
                if settings.quitOnLastWindow {
                    Text("Apps on this Keep running list stay open with no windows. Apps without a Dock icon are never quit.")
                } else {
                    Text("Apps keep running with no windows, as on the Mac.")
                }
            }
        }
    }

    private func addKeptApp() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.application]
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.allowsMultipleSelection = true
        panel.prompt = "Add"
        guard panel.runModal() == .OK else { return }
        for url in panel.urls {
            if let id = Bundle(url: url)?.bundleIdentifier, !settings.keepRunning.contains(id) {
                settings.keepRunning.append(id)
            }
        }
    }
}

private struct SwitcherPage: View {
    @Bindable private var settings = TaskbarSettings.shared
    var tap: SwitcherTap?
    var permissions: Permissions?
    var showPermissions: () -> Void
    @State private var validationError: String?

    var body: some View {
        Form {
            Section {
                Toggle("Switch windows with a shortcut", isOn: $settings.switcherEnabled)
                LabeledContent("Shortcut") {
                    ShortcutRecorder(shortcut: $settings.switcherShortcut,
                                     validationError: $validationError,
                                     tap: tap)
                }
                .disabled(!settings.switcherEnabled)
                if let validationError, settings.switcherEnabled {
                    Text(validationError)
                        .font(.callout)
                        .foregroundStyle(.red)
                }
                Picker("Show on", selection: $settings.switcherDisplay) {
                    ForEach(SwitcherDisplay.allCases) { choice in
                        Text(choice.title).tag(choice)
                    }
                }
                .disabled(!settings.switcherEnabled)
                SettingsSlider(title: "Thumbnail size", value: $settings.switcherThumbnailScale,
                               range: TaskbarSettings.switcherThumbnailScaleRange, step: nil,
                               shows: "\(Int((settings.switcherThumbnailScale * 100).rounded()))%",
                               help: "How large thumbnails are in the window switcher: 100% is Windows 11's own size")
                    .disabled(!settings.switcherEnabled)
                if let permissions, !permissions.accessibility {
                    LabeledContent("Accessibility") {
                        Button("Open Permissions…", action: showPermissions)
                    }
                }
            } footer: {
                Text("Hold the modifier and press the key to cycle windows; let go to switch. Add Shift to move backward, or press Escape to cancel. A quick tap switches to the previous window without showing the panel.")
            }
        }
    }
}

private struct StartPage: View {
    @Bindable private var settings = TaskbarSettings.shared

    var body: some View {
        Form {
            Section {
                Toggle("Show Start button", isOn: $settings.showStartButton)
                Toggle("Use the Windows logo", isOn: $settings.useWindowsLogo)
                    .disabled(!settings.showStartButton)
                    .help("The Start button shows the Windows 11 logo in place of Rebar's icon")
                Toggle("Show Recommended", isOn: $settings.showRecommended)
                    .disabled(!settings.showStartButton)
                    .help("Recently opened files and recently added apps in Start")
            } footer: {
                if !settings.showStartButton {
                    Text("Turn on the Start button to change how it looks and what Start shows.")
                }
            }
        }
    }
}

private struct WidgetsPage: View {
    var widgets: WidgetStore?

    var body: some View {
        Form {
            Section {
                if let widgets {
                    ForEach(widgets.all, id: \.id) { widget in
                        if let rows = widget.settings { rows }
                    }
                }
            } footer: {
                Text("Add widgets to the taskbar with Widgets… in the taskbar's menu.")
            }
        }
    }
}

private struct SystemPage: View {
    @Bindable private var settings = TaskbarSettings.shared
    @State private var openAtLogin = SMAppService.mainApp.status == .enabled
    @State private var loginError: String?

    var body: some View {
        Form {
            Section {
                Toggle("Open at login", isOn: $openAtLogin)
                    .onChange(of: openAtLogin) { _, on in setLoginItem(on) }
                Toggle("Hide the Dock while Rebar runs", isOn: $settings.hideDock)
            } footer: {
                if let loginError {
                    Text(loginError)
                } else {
                    Text("The Dock comes back as it was when Rebar quits.")
                }
            }
            Section("About Rebar") {
                HStack(spacing: Space.md) {
                    Image(nsImage: NSApp.applicationIconImage)
                        .resizable()
                        .frame(width: Self.iconSize, height: Self.iconSize)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: Space.xs) {
                        Text("Rebar")
                        Text(AppVersion.line)
                            .foregroundStyle(.secondary)
                            .textSelection(.enabled)
                    }
                }
                .accessibilityElement(children: .combine)
            }
        }
    }

    private static let iconSize: CGFloat = 32

    private func setLoginItem(_ on: Bool) {
        guard !Store.isOverridden, on != (SMAppService.mainApp.status == .enabled) else { return }
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            loginError = nil
        } catch {
            loginError = "Unable to change the login item. Turn Rebar on or off in System Settings > General > Login Items."
            openAtLogin = SMAppService.mainApp.status == .enabled
        }
    }
}

/// A slider with its value beside it. The taskbar follows while it is dragged.
private struct SettingsSlider: View {
    @Bindable private var settings = TaskbarSettings.shared
    let title: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    let step: Double?
    let shows: String
    let help: String

    private static let sliderWidth: CGFloat = 200
    private static let valueWidth: CGFloat = 44

    init(title: String, value: Binding<Double>, range: ClosedRange<Double>, step: Double?, shows: String, help: String) {
        self.title = title
        _value = value
        self.range = range
        self.step = step
        self.shows = shows
        self.help = help
    }

    var body: some View {
        LabeledContent(title) {
            HStack(spacing: Space.sm) {
                Group {
                    if let step {
                        Slider(value: $value, in: range, step: step) { editing in settings.isAdjusting = editing }
                    } else {
                        // No tick marks: the slider moves freely and the value is kept to whole percents.
                        Slider(value: Binding { value } set: { value = ($0 * 100).rounded() / 100 },
                               in: range) { editing in settings.isAdjusting = editing }
                    }
                }
                .frame(width: Self.sliderWidth)
                .accessibilityLabel(title)
                .accessibilityValue(shows)
                Text(shows)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .frame(width: Self.valueWidth, alignment: .trailing)
            }
        }
        .help(help)
    }
}
