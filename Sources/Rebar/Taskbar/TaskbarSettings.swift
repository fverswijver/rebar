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

/// What the user chose in Taskbar settings. Test runs (APP_STORE set) keep
/// their choices in a separate defaults domain, never the real one.
@Observable
final class TaskbarSettings {
    static let shared = TaskbarSettings()
    static let testDomain = "com.verswfi.rebar.test"
    /// Size goes from Windows 11's own size to twice that, in steps of 1%.
    static let sizeRange = 1.0...2.0
    static let defaultSize = 1.25
    /// Icon size in points at 100% Size, inside the 40 pt cell.
    static let iconRange = 24.0...38.0
    static let defaultIcon = 32.0
    /// The gap between neighboring app icons in points at 100% Size. 4 pt is Windows 11's own.
    static let spacingRange = 4.0...16.0
    static let defaultSpacing = 4.0
    /// How far the icons sit above the middle of their cell, in points at 100% Size.
    static let liftRange = 0.0...6.0
    static let defaultLift = 2.0

    /// Where settings are kept. Widgets keep their own settings here too.
    @ObservationIgnored let defaults: UserDefaults

    /// 1 is Windows 11's own size.
    var scale: Double {
        didSet { defaults.set(scale, forKey: "taskbar.scale") }
    }

    /// How large the app icons are inside the taskbar: their side in points at 100% Size.
    var iconPoints: Double {
        didSet { defaults.set(iconPoints, forKey: "taskbar.iconPoints") }
    }

    /// The gap between neighboring app icons: points at 100% Size.
    var iconSpacing: Double {
        didSet { defaults.set(iconSpacing, forKey: "taskbar.iconSpacing") }
    }

    /// How far the icons sit above the middle of their cell, clear of the indicator: points at 100% Size.
    var iconLift: Double {
        didSet { defaults.set(iconLift, forKey: "taskbar.iconLift") }
    }

    /// True while a slider is being dragged. The taskbar follows the slider
    /// at once; windows are moved clear of it only when the drag ends.
    var isAdjusting = false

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

    /// The Start button on every taskbar.
    var showStartButton: Bool {
        didSet { defaults.set(showStartButton, forKey: "start.showButton") }
    }

    /// The Start button shows the Windows 11 logo, not Rebar's icon.
    var useWindowsLogo: Bool {
        didSet { defaults.set(useWindowsLogo, forKey: "start.windowsLogo") }
    }

    /// Recent files and recently added apps in Start.
    var showRecommended: Bool {
        didSet { defaults.set(showRecommended, forKey: "start.showRecommended") }
    }

    /// Each profile of a Chromium browser gets its own app icon, as on Windows 11.
    var separateProfiles: Bool {
        didSet { defaults.set(separateProfiles, forKey: "taskbar.separateProfiles") }
    }

    /// Each browser's profiles, by bundle ID: every profile label seen, with
    /// its profile mark color (an index into `Win11.profileMarks`).
    var profileMarks: [String: [String: Int]] {
        didSet { defaults.set(profileMarks, forKey: "profiles.marks") }
    }

    /// What the Dock's own settings were before Rebar hid it.
    @ObservationIgnored var savedDock: [String: Any]? {
        get { defaults.dictionary(forKey: "system.savedDock") }
        set { defaults.set(newValue, forKey: "system.savedDock") }
    }

    private init() {
        FormerName.carryOver
        defaults = Store.isOverridden ? (UserDefaults(suiteName: Self.testDomain) ?? .standard) : .standard
        let saved = defaults.double(forKey: "taskbar.scale")
        scale = Self.sizeRange.contains(saved) ? saved : Self.defaultSize
        // Before the slider, Icon size was Small, Medium, or Large.
        let old = ["small": 28.0, "medium": 32.0, "large": 36.0][defaults.string(forKey: "taskbar.iconSize") ?? ""]
        let points = defaults.object(forKey: "taskbar.iconPoints") as? Double ?? old ?? Self.defaultIcon
        iconPoints = Self.iconRange.contains(points) ? points : Self.defaultIcon
        let spacing = defaults.object(forKey: "taskbar.iconSpacing") as? Double ?? Self.defaultSpacing
        iconSpacing = Self.spacingRange.contains(spacing) ? spacing : Self.defaultSpacing
        let lift = defaults.object(forKey: "taskbar.iconLift") as? Double ?? Self.defaultLift
        iconLift = Self.liftRange.contains(lift) ? lift : Self.defaultLift
        appearance = BarAppearance(rawValue: defaults.string(forKey: "taskbar.appearance") ?? "") ?? .system
        quitOnLastWindow = defaults.object(forKey: "apps.quitOnLastWindow") as? Bool ?? true
        keepRunning = defaults.stringArray(forKey: "apps.keepRunning") ?? ["com.apple.finder"]
        hideDock = defaults.bool(forKey: "system.hideDock")
        widgets = defaults.stringArray(forKey: "widgets.placed") ?? []
        showStartButton = defaults.object(forKey: "start.showButton") as? Bool ?? true
        useWindowsLogo = defaults.bool(forKey: "start.windowsLogo")
        showRecommended = defaults.object(forKey: "start.showRecommended") as? Bool ?? true
        separateProfiles = defaults.object(forKey: "taskbar.separateProfiles") as? Bool ?? true
        profileMarks = defaults.dictionary(forKey: "profiles.marks") as? [String: [String: Int]] ?? [:]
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
                slider("Size", value: $settings.scale, in: TaskbarSettings.sizeRange, step: nil,
                       shows: "\(Int((settings.scale * 100).rounded()))%",
                       help: "How large the taskbar is: 100% is Windows 11's own size")
                slider("Icon size", value: $settings.iconPoints, in: TaskbarSettings.iconRange, step: 1,
                       shows: "\(Int(settings.iconPoints.rounded())) pt",
                       help: "How large the app icons are inside the taskbar")
                slider("Icon spacing", value: $settings.iconSpacing, in: TaskbarSettings.spacingRange, step: 1,
                       shows: "\(Int(settings.iconSpacing.rounded())) pt",
                       help: "How much room there is between app icons: 4 pt is Windows 11's own")
                slider("Icon lift", value: $settings.iconLift, in: TaskbarSettings.liftRange, step: 1,
                       shows: "\(Int(settings.iconLift.rounded())) pt",
                       help: "How far the app icons sit above the middle of the taskbar, clear of the indicator")
                Picker("Appearance", selection: $settings.appearance) {
                    ForEach(BarAppearance.allCases) { choice in
                        Text(choice.title).tag(choice)
                    }
                }
                .pickerStyle(.segmented)
                Toggle("Show browser profiles as separate icons", isOn: $settings.separateProfiles)
                    .help("Each profile of Edge, Chrome, Brave, Vivaldi, or Arc gets its own app icon, as on Windows 11")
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
            Section("Start") {
                Toggle("Show Start button", isOn: $settings.showStartButton)
                Toggle("Use the Windows logo", isOn: $settings.useWindowsLogo)
                    .disabled(!settings.showStartButton)
                    .help("The Start button shows the Windows 11 logo in place of Rebar's icon")
                Toggle("Show Recommended", isOn: $settings.showRecommended)
                    .disabled(!settings.showStartButton)
                    .help("Recently opened files and recently added apps in Start")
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
                Toggle("Hide the Dock while Rebar runs", isOn: $settings.hideDock)
            }
        }
        .formStyle(.grouped)
        .frame(width: 520)
        .fixedSize(horizontal: false, vertical: true)
        .noInitialFocus()
    }

    /// A slider with its value beside it. The taskbar follows while it is dragged.
    private func slider(_ title: String, value: Binding<Double>, in range: ClosedRange<Double>, step: Double?,
                        shows text: String, help: String) -> some View {
        LabeledContent(title) {
            HStack(spacing: Space.sm) {
                Group {
                    if let step {
                        Slider(value: value, in: range, step: step) { editing in settings.isAdjusting = editing }
                    } else {
                        // No tick marks: the slider moves freely and the value is kept to whole percents.
                        Slider(value: Binding { value.wrappedValue } set: { value.wrappedValue = ($0 * 100).rounded() / 100 },
                               in: range) { editing in settings.isAdjusting = editing }
                    }
                }
                    .frame(width: Self.sliderWidth)
                    .accessibilityLabel(title)
                    .accessibilityValue(text)
                Text(text)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .frame(width: Self.valueWidth, alignment: .trailing)
            }
        }
        .help(help)
    }

    private static let sliderWidth: CGFloat = 200
    private static let valueWidth: CGFloat = 44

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
            loginError = "Unable to change the login item. Turn Rebar on or off in System Settings > General > Login Items."
            openAtLogin = SMAppService.mainApp.status == .enabled
        }
    }
}

/// Hides the Dock while Rebar runs and puts its settings back after.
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
