import AppKit
import Observation
import ServiceManagement
import SwiftUI
import UniformTypeIdentifiers

/// Whether the taskbar is light, dark, or follows the Mac.
enum BarAppearance: String, CaseIterable, Identifiable {
    case system, light, dark

    var id: String { rawValue }

    var title: String {
        switch self {
        case .system: "System"
        case .light: "Light"
        case .dark: "Dark"
        }
    }

    var nsAppearance: NSAppearance? {
        switch self {
        case .system: nil
        case .light: NSAppearance(named: .aqua)
        case .dark: NSAppearance(named: .darkAqua)
        }
    }
}

/// How large the app icons are inside the taskbar.
enum IconSize: String, CaseIterable, Identifiable {
    case small, medium, large

    var id: String { rawValue }

    var title: String {
        switch self {
        case .small: "Small"
        case .medium: "Medium"
        case .large: "Large"
        }
    }

    /// The icon's side at 100% Size, in a 40 pt cell.
    var points: CGFloat {
        switch self {
        case .small: 28
        case .medium: 32
        case .large: 36
        }
    }
}

/// What the user chose in Taskbar settings. Test runs (APP_STORE set) keep
/// their choices in a separate defaults domain, never the real one.
@Observable
final class TaskbarSettings {
    static let shared = TaskbarSettings()
    static let testDomain = "com.verswfi.windifybar.test"
    static let sizes: [Double] = [1, 1.25, 1.5, 1.75, 2]
    static let defaultSize = 1.25

    /// Where settings are kept. Widgets keep their own settings here too.
    @ObservationIgnored let defaults: UserDefaults

    /// 1 is Windows 11's own size.
    var scale: Double {
        didSet { defaults.set(scale, forKey: "taskbar.scale") }
    }

    var iconSize: IconSize {
        didSet { defaults.set(iconSize.rawValue, forKey: "taskbar.iconSize") }
    }

    var appearance: BarAppearance {
        didSet { defaults.set(appearance.rawValue, forKey: "taskbar.appearance") }
    }

    /// Quit an app when its last window closes, as on Windows.
    var quitOnLastWindow: Bool {
        didSet { defaults.set(quitOnLastWindow, forKey: "apps.quitOnLastWindow") }
    }

    /// The Keep running list: bundle ids of apps that are never quit that way.
    var keepRunning: [String] {
        didSet { defaults.set(keepRunning, forKey: "apps.keepRunning") }
    }

    var hideDock: Bool {
        didSet { defaults.set(hideDock, forKey: "system.hideDock") }
    }

    /// The widgets on the main taskbar, left to right. None until the user adds one.
    var widgets: [String] {
        didSet { defaults.set(widgets, forKey: "widgets.placed") }
    }

    /// What the Dock's own settings were before WindifyBar hid it.
    @ObservationIgnored var savedDock: [String: Any]? {
        get { defaults.dictionary(forKey: "system.savedDock") }
        set { defaults.set(newValue, forKey: "system.savedDock") }
    }

    private init() {
        defaults = Store.isOverridden ? (UserDefaults(suiteName: Self.testDomain) ?? .standard) : .standard
        let saved = defaults.double(forKey: "taskbar.scale")
        scale = Self.sizes.contains(saved) ? saved : Self.defaultSize
        iconSize = IconSize(rawValue: defaults.string(forKey: "taskbar.iconSize") ?? "") ?? .medium
        appearance = BarAppearance(rawValue: defaults.string(forKey: "taskbar.appearance") ?? "") ?? .system
        quitOnLastWindow = defaults.object(forKey: "apps.quitOnLastWindow") as? Bool ?? true
        keepRunning = defaults.stringArray(forKey: "apps.keepRunning") ?? ["com.apple.finder"]
        hideDock = defaults.bool(forKey: "system.hideDock")
        widgets = defaults.stringArray(forKey: "widgets.placed") ?? []
    }
}

/// The Taskbar Settings window.
struct SettingsView: View {
    @Bindable private var settings = TaskbarSettings.shared
    @State private var openAtLogin = SMAppService.mainApp.status == .enabled
    @State private var loginError: String?
    /// Widgets list their own settings; this window does not know which widgets exist.
    var widgets: WidgetStore?

    var body: some View {
        Form {
            Section("Taskbar") {
                Picker("Size", selection: $settings.scale) {
                    ForEach(TaskbarSettings.sizes, id: \.self) { size in
                        Text("\(Int(size * 100))%").tag(size)
                    }
                }
                Picker("Icon size", selection: $settings.iconSize) {
                    ForEach(IconSize.allCases) { choice in
                        Text(choice.title).tag(choice)
                    }
                }
                Picker("Appearance", selection: $settings.appearance) {
                    ForEach(BarAppearance.allCases) { choice in
                        Text(choice.title).tag(choice)
                    }
                }
                .pickerStyle(.segmented)
            }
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
            } header: {
                Text("Apps")
            } footer: {
                if settings.quitOnLastWindow {
                    Text("Apps on this Keep running list stay open with no windows. Apps without a Dock icon are never quit.")
                }
            }
            if let widgets, widgets.all.contains(where: { $0.settings != nil }) {
                Section("Widgets") {
                    ForEach(widgets.all, id: \.id) { widget in
                        if let rows = widget.settings { rows }
                    }
                }
            }
            Section("System") {
                Toggle("Open at login", isOn: $openAtLogin)
                    .onChange(of: openAtLogin) { _, on in setLoginItem(on) }
                if let loginError {
                    Text(loginError).foregroundStyle(.secondary)
                }
                Toggle("Hide the Dock while WindifyBar runs", isOn: $settings.hideDock)
            }
        }
        .formStyle(.grouped)
        .frame(width: 520)
        .fixedSize(horizontal: false, vertical: true)
        .noInitialFocus()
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

    private func setLoginItem(_ on: Bool) {
        guard !Store.isOverridden, on != (SMAppService.mainApp.status == .enabled) else { return }
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            loginError = nil
        } catch {
            loginError = "Unable to change the login item. Turn WindifyBar on or off in System Settings > General > Login Items."
            openAtLogin = SMAppService.mainApp.status == .enabled
        }
    }
}

/// Hides the Dock while WindifyBar runs and puts its settings back after.
enum DockHider {
    private static let domain = "com.apple.dock" as CFString

    /// Brings the Dock in line with the setting. Safe to call again and again.
    static func sync() {
        guard !Store.isOverridden else { return }
        let settings = TaskbarSettings.shared
        if settings.hideDock {
            guard settings.savedDock == nil else { return }
            var saved: [String: Any] = [:]
            for key in ["autohide", "autohide-delay"] {
                if let value = CFPreferencesCopyAppValue(key as CFString, domain) { saved[key] = value }
            }
            settings.savedDock = saved
            CFPreferencesSetAppValue("autohide" as CFString, kCFBooleanTrue, domain)
            // With a delay this long the Dock never slides in.
            CFPreferencesSetAppValue("autohide-delay" as CFString, 1000 as CFNumber, domain)
            restartDock()
        } else {
            restore()
        }
    }

    /// Puts back what `sync` changed: on quit, when the setting is turned off,
    /// and on the next launch after a crash.
    static func restore() {
        guard !Store.isOverridden, let saved = TaskbarSettings.shared.savedDock else { return }
        for key in ["autohide", "autohide-delay"] {
            CFPreferencesSetAppValue(key as CFString, saved[key] as CFPropertyList?, domain)
        }
        TaskbarSettings.shared.savedDock = nil
        restartDock()
    }

    private static func restartDock() {
        CFPreferencesAppSynchronize(domain)
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/usr/bin/killall")
        task.arguments = ["Dock"]
        try? task.run()
    }
}

/// A plain titled window around a SwiftUI view, for an app with no scenes of its own.
final class AuxWindow<Content: View> {
    private let title: String
    private let content: () -> Content
    private(set) var window: NSWindow?

    init(title: String, @ViewBuilder content: @escaping () -> Content) {
        self.title = title
        self.content = content
    }

    func show() {
        if window == nil {
            let window = NSWindow(contentViewController: NSHostingController(rootView: content()))
            window.title = title
            window.styleMask = [.titled, .closable]
            window.isReleasedWhenClosed = false
            window.center()
            self.window = window
        }
        NSApp.activate()
        window?.makeKeyAndOrderFront(nil)
    }
}
