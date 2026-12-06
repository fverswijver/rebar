import AppKit
import Observation
import SwiftUI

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
    static let testDomain = "com.verswfi.windifybar.test"
    static let sizes: [Double] = [1, 1.25, 1.5, 1.75, 2]
    static let defaultSize = 1.25

    @ObservationIgnored private let defaults: UserDefaults

    /// 1 is Windows 11's own size.
    var scale: Double {
        didSet { defaults.set(scale, forKey: "taskbar.scale") }
    }

    var appearance: BarAppearance {
        didSet { defaults.set(appearance.rawValue, forKey: "taskbar.appearance") }
    }

    private init() {
        defaults = Store.isOverridden ? (UserDefaults(suiteName: Self.testDomain) ?? .standard) : .standard
        let saved = defaults.double(forKey: "taskbar.scale")
        scale = Self.sizes.contains(saved) ? saved : Self.defaultSize
        appearance = BarAppearance(rawValue: defaults.string(forKey: "taskbar.appearance") ?? "") ?? .system
    }
}

/// The Taskbar Settings window.
struct SettingsView: View {
    @Bindable private var settings = TaskbarSettings.shared

    var body: some View {
        Form {
            Section("Taskbar") {
                Picker("Size", selection: $settings.scale) {
                    ForEach(TaskbarSettings.sizes, id: \.self) { size in
                        Text("\(Int(size * 100))%").tag(size)
                    }
                }
                Picker("Appearance", selection: $settings.appearance) {
                    ForEach(BarAppearance.allCases) { choice in
                        Text(choice.title).tag(choice)
                    }
                }
                .pickerStyle(.segmented)
            }
        }
        .formStyle(.grouped)
        .frame(width: 520)
        .fixedSize(horizontal: false, vertical: true)
        .noInitialFocus()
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
