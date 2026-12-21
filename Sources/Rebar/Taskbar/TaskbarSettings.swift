import AppKit
import Observation
import RebarKit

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
    /// Thumbnail size in the thumbnail picker: 75% to 200%, 100% is Windows 11's own size.
    static let thumbnailScaleRange = ThumbnailLayout.scaleRange
    static let defaultThumbnailScale = ThumbnailLayout.defaultScale
    /// Thumbnail size in the window switcher: 75% to 200%, 100% is Windows 11's own size.
    static let switcherThumbnailScaleRange = SwitcherLayout.scaleRange
    static let defaultSwitcherThumbnailScale = SwitcherLayout.defaultScale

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

    /// How large thumbnails are in the thumbnail picker: 1 is Windows 11's own size (S-099).
    var thumbnailScale: Double {
        didSet { defaults.set(thumbnailScale, forKey: "flyout.thumbnailScale") }
    }

    /// True while a slider is being dragged. The taskbar follows the slider
    /// at once; windows are moved clear of it only when the drag ends.
    var isAdjusting = false

    var appearance: BarAppearance {
        didSet { defaults.set(appearance.rawValue, forKey: "taskbar.appearance") }
    }

    /// Transparency effects on every Rebar surface, and which type (S-086).
    var transparency: Transparency {
        didSet {
            defaults.set(transparency.isOn, forKey: "look.transparency")
            defaults.set(transparency.kind.rawValue, forKey: "look.transparencyKind")
            defaults.set(transparency.savedStrengths, forKey: "look.strengths")
        }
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

    /// Rebar's Windows 11-style window switcher (Alt+Tab replacement).
    var switcherEnabled: Bool {
        didSet { defaults.set(switcherEnabled, forKey: "switcher.enabled") }
    }

    /// The modifier and key held to open the window switcher and cycle windows.
    var switcherShortcut: SwitcherShortcut {
        didSet {
            defaults.set(Int(switcherShortcut.keyCode), forKey: "switcher.keyCode")
            defaults.set(switcherShortcut.modifiers.rawValue, forKey: "switcher.modifiers")
        }
    }

    /// Which display shows the window switcher.
    var switcherDisplay: SwitcherDisplay {
        didSet { defaults.set(switcherDisplay.rawValue, forKey: "switcher.display") }
    }

    /// How large thumbnails are in the window switcher: 1 is Windows 11's own size (S-100).
    var switcherThumbnailScale: Double {
        didSet { defaults.set(switcherThumbnailScale, forKey: "switcher.thumbnailScale") }
    }

    /// A profile icon's mark shows the profile's picture instead of its letter.
    var profilePictures: Bool {
        didSet { defaults.set(profilePictures, forKey: "profiles.pictures") }
    }

    /// The page Taskbar Settings shows; it opens on the one used last.
    var settingsPage: SettingsPage {
        didSet { defaults.set(settingsPage.rawValue, forKey: "settings.page") }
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
        let thumbScale = defaults.object(forKey: "flyout.thumbnailScale") as? Double ?? Self.defaultThumbnailScale
        thumbnailScale = Self.thumbnailScaleRange.contains(thumbScale) ? thumbScale : Self.defaultThumbnailScale
        appearance = BarAppearance(rawValue: defaults.string(forKey: "taskbar.appearance") ?? "") ?? .system
        transparency = Transparency(saved: defaults.object(forKey: "look.transparency") as? Bool,
                                    kind: defaults.string(forKey: "look.transparencyKind"),
                                    strengths: defaults.dictionary(forKey: "look.strengths") as? [String: Double] ?? [:])
        quitOnLastWindow = defaults.object(forKey: "apps.quitOnLastWindow") as? Bool ?? true
        keepRunning = defaults.stringArray(forKey: "apps.keepRunning") ?? ["com.apple.finder"]
        hideDock = defaults.bool(forKey: "system.hideDock")
        widgets = defaults.stringArray(forKey: "widgets.placed") ?? []
        showStartButton = defaults.object(forKey: "start.showButton") as? Bool ?? true
        useWindowsLogo = defaults.bool(forKey: "start.windowsLogo")
        showRecommended = defaults.object(forKey: "start.showRecommended") as? Bool ?? true
        separateProfiles = defaults.object(forKey: "taskbar.separateProfiles") as? Bool ?? true
        switcherEnabled = defaults.object(forKey: "switcher.enabled") as? Bool ?? true
        if let savedKey = defaults.object(forKey: "switcher.keyCode") as? Int,
           let savedMods = defaults.object(forKey: "switcher.modifiers") as? Int,
           case .success(let valid) = SwitcherShortcut.validate(keyCode: UInt16(clamping: savedKey),
                                                                modifiers: SwitcherModifier(rawValue: savedMods),
                                                                hasShift: false) {
            switcherShortcut = valid
        } else {
            switcherShortcut = .defaultShortcut
        }
        switcherDisplay = SwitcherDisplay(rawValue: defaults.string(forKey: "switcher.display") ?? "") ?? .pointer
        let switcherThumb = defaults.object(forKey: "switcher.thumbnailScale") as? Double ?? Self.defaultSwitcherThumbnailScale
        switcherThumbnailScale = Self.switcherThumbnailScaleRange.contains(switcherThumb) ? switcherThumb : Self.defaultSwitcherThumbnailScale
        profilePictures = defaults.bool(forKey: "profiles.pictures")
        settingsPage = SettingsPage(rawValue: defaults.string(forKey: "settings.page") ?? "") ?? .taskbar
        profileMarks = defaults.dictionary(forKey: "profiles.marks") as? [String: [String: Int]] ?? [:]
    }
}
