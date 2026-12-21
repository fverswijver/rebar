import AppKit
import IOKit.pwr_mgt
import SwiftUI
import RebarKit

/// Screenshot mode for agents (tools/snap.sh).
///   APP_STORE=/tmp/test.store APP_SEED=1 APP_SNAPSHOT=/tmp/shots ~/Applications/Rebar.app/Contents/MacOS/Rebar
/// writes <page>-light.png and <page>-dark.png for every page below, then quits.
/// APP_SNAPSHOT_PAGES=bar-default,permissions limits the pages.
enum Snapshot {
    struct Rig {
        let model: TaskbarModel
        let permissions: Permissions
        let taskbar: TaskbarController
        let permissionsWindow: PermissionsWindow
        let settingsWindow: AuxWindow<SettingsView>
        let flyout: FlyoutController
        let switcher: SwitcherController
        let widgets: WidgetStore
        let popups: WidgetPopups
        let start: StartController
        let menus: MenuController

        var clock: ClockWidget? { widgets.widget(ClockWidget.self) }
        var media: MediaWidget? { widgets.widget(MediaWidget.self) }
        var bothWidgets: [String] { [media?.id, clock?.id].compactMap { $0 } }
    }

    static var requested: Bool { !(ProcessInfo.processInfo.environment["APP_SNAPSHOT"] ?? "").isEmpty }
    /// The taskbar is this wide in snapshots, so the app icons are readable.
    static let barWidth: CGFloat = 720

    enum Page: String, CaseIterable {
        case barEmpty = "bar-empty"
        case barDefault = "bar-default"
        case barSolid = "bar-solid"
        case barMica = "bar-mica"
        case barMicaStrong = "bar-mica-strong"
        case barAcrylic = "bar-acrylic"
        case barAcrylicStrong = "bar-acrylic-strong"
        case startAcrylicStrong = "start-acrylic-strong"
        case barActive = "bar-active"
        case barLaunching = "bar-launching"
        case barCrowded = "bar-crowded"
        case barLarge = "bar-large"
        case barForcedDark = "bar-forced-dark"
        case barIconsSmall = "bar-icons-small"
        case barIconsLarge = "bar-icons-large"
        case barIconsSpaced = "bar-icons-spaced"
        case barSettingsOpen = "bar-settings-open"
        case settings
        case settingsAppIcons = "settings-app-icons"
        case settingsApps = "settings-apps"
        case settingsSwitcher = "settings-switcher"
        case settingsStart = "settings-start"
        case settingsWidgets = "settings-widgets"
        case settingsSystem = "settings-system"
        case barSecondary = "bar-secondary"
        case barNoAccess = "bar-no-access"
        case barBadge = "bar-badge"
        case barAttention = "bar-attention"
        case barDrag = "bar-drag"
        case barProfiles = "bar-profiles"
        case barProfilesLarge = "bar-profiles-large"
        case barProfilesBadge = "bar-profiles-badge"
        case barProfilesPinned = "bar-profiles-pinned"
        case barProfilesPictures = "bar-profiles-pictures"
        case flyoutSecondary = "flyout-secondary"
        case flyoutOne = "flyout-one"
        case flyoutMany = "flyout-many"
        case flyoutLarge = "flyout-large"
        case flyoutDrag = "flyout-drag"
        case flyoutNoPermission = "flyout-no-permission"
        case switcherDefault = "switcher-default"
        case switcherLarge = "switcher-large"
        case switcherSolid = "switcher-solid"
        case switcherMica = "switcher-mica"
        case switcherProfiles = "switcher-profiles"
        case switcherMany = "switcher-many"
        case switcherNoPermission = "switcher-no-permission"
        case barWidgets = "bar-widgets"
        case barWidgetsIdle = "bar-widgets-idle"
        case barWidgetsHidden = "bar-widgets-hidden"
        case barWidgetsNoAccess = "bar-widgets-no-access"
        case barWidgetsCrowded = "bar-widgets-crowded"
        case barWidgetsLarge = "bar-widgets-large"
        case barArranging = "bar-arranging"
        case barArrangingPlaced = "bar-arranging-placed"
        case widgetDrawer = "widget-drawer"
        case calendarPopup = "calendar-popup"
        case calendarNoAccess = "calendar-no-access"
        case mediaPopup = "media-popup"
        case mediaPopupSeeking = "media-popup-seeking"
        case barMenu = "bar-menu"
        case barMenuSolid = "bar-menu-solid"
        case barMenuMica = "bar-menu-mica"
        case jumpMenu = "jump-menu"
        case jumpMenuClosed = "jump-menu-closed"
        case jumpMenuProfile = "jump-menu-profile"
        case jumpMenuMinimized = "jump-menu-minimized"
        case jumpMenuApp = "jump-menu-app"
        case widgetMenu = "widget-menu"
        case permissions
        case permissionsAllowed = "permissions-allowed"
        case barStartOpen = "bar-start-open"
        case barStartWindows = "bar-start-windows"
        case barNoStart = "bar-no-start"
        case startDefault = "start-default"
        case startSolid = "start-solid"
        case startMica = "start-mica"
        case startPinnedEmpty = "start-pinned-empty"
        case startPinnedAll = "start-pinned-all"
        case startPinnedDrag = "start-pinned-drag"
        case startRecommendedEmpty = "start-recommended-empty"
        case startRecommendedAsk = "start-recommended-ask"
        case startNoRecommended = "start-no-recommended"
        case startAllCategory = "start-all-category"
        case startCategoryOpen = "start-category-open"
        case startAllGrid = "start-all-grid"
        case startAllList = "start-all-list"
        case startViewMenu = "start-all-view-menu"
        case startAccountMenu = "start-account-menu"
        case startPowerMenu = "start-power-menu"

        var isSolid: Bool {
            [.barSolid, .startSolid, .barMenuSolid, .switcherSolid].contains(self)
        }

        var isMica: Bool {
            [.barMica, .barMicaStrong, .startMica, .barMenuMica, .switcherMica].contains(self)
        }

        var isStrongTransparency: Bool {
            [.barMicaStrong, .barAcrylicStrong, .startAcrylicStrong].contains(self)
        }

        /// Acrylic shows what is behind: a busy window, the same in every run,
        /// captured from the screen because a window-only capture blurs nothing.
        var usesBackdrop: Bool {
            [.barAcrylic, .barAcrylicStrong, .startAcrylicStrong].contains(self)
        }
    }

    static func runIfRequested(_ rig: Rig) {
        let env = ProcessInfo.processInfo.environment
        guard let dir = env["APP_SNAPSHOT"], !dir.isEmpty else { return }
        // Snapshots never run against the real database or real windows.
        guard Store.isOverridden else {
            print("SNAPSHOT refused: set APP_STORE to a file in /tmp")
            NSApp.terminate(nil)
            return
        }
        let only = env["APP_SNAPSHOT_PAGES"].map { Set($0.split(separator: ",").map(String.init)) }
        guard let taskbar = rig.taskbar.mainPanel else { return }
        Task {
            // A sleeping display gives screencapture nothing. Declaring user
            // activity wakes it; the assertion keeps it on until the run quits.
            var activity: IOPMAssertionID = 0
            IOPMAssertionDeclareUserActivity("Snapshots" as CFString, kIOPMUserActiveLocal, &activity)
            var awake: IOPMAssertionID = 0
            IOPMAssertionCreateWithName(kIOPMAssertionTypePreventUserIdleDisplaySleep as CFString,
                                        IOPMAssertionLevel(kIOPMAssertionLevelOn), "Snapshots" as CFString, &awake)
            try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
            try? await Task.sleep(for: .seconds(1))
            let pinned = rig.model.pinned
            let saved = (TaskbarSettings.shared.scale, TaskbarSettings.shared.appearance, TaskbarSettings.shared.iconPoints,
                         TaskbarSettings.shared.iconSpacing, TaskbarSettings.shared.iconLift,
                         TaskbarSettings.shared.thumbnailScale, TaskbarSettings.shared.switcherThumbnailScale)
            let savedTransparency = TaskbarSettings.shared.transparency
            let backdrop = Backdrop()
            for mode in ["light", "dark"] {
                NSApp.appearance = NSAppearance(named: mode == "light" ? .aqua : .darkAqua)
                for page in Page.allCases where only?.contains(page.rawValue) ?? true {
                    await reset(rig, for: page, pinned: pinned, taskbar: taskbar, backdrop: backdrop)
                    let window = await prepare(page, rig: rig, pinned: pinned, taskbar: taskbar)
                    await rig.media?.refresh()
                    try? await Task.sleep(for: .seconds(1))
                    capture(window, to: "\(dir)/\(page.rawValue)-\(mode).png", asOnScreen: page.usesBackdrop)
                    rig.permissionsWindow.window?.orderOut(nil)
                    // Closed, not ordered out, so the next page opens calm as it does for a person.
                    rig.settingsWindow.window?.close()
                    rig.media?.held = nil
                    rig.menus.close()
                    rig.switcher.switcher.cancel()
                    backdrop.hide()
                }
            }
            rig.widgets.close()
            rig.widgets.place([])
            rig.start.start.close()
            rig.media?.hidesWhenIdle = false
            (TaskbarSettings.shared.scale, TaskbarSettings.shared.appearance, TaskbarSettings.shared.iconPoints,
             TaskbarSettings.shared.iconSpacing, TaskbarSettings.shared.iconLift,
             TaskbarSettings.shared.thumbnailScale, TaskbarSettings.shared.switcherThumbnailScale) = saved
            TaskbarSettings.shared.transparency = savedTransparency
            print("SNAPSHOT done \(dir)")
            NSApp.terminate(nil)
        }
    }

    /// Restores every model, widget, Start, and transparency setting to a clean
    /// baseline before preparing `page`.
    private static func reset(_ rig: Rig, for page: Page, pinned: [String], taskbar: NSWindow, backdrop: Backdrop) async {
        let model = rig.model, widgets = rig.widgets, start = rig.start.start
        rig.flyout.thumbnails.samples = true
        model.picker.close()
        model.resetThumbnailOrder()
        rig.switcher.switcher.cancel()
        model.endDrag()
        model.canSeeWindows = true
        model.setBadges([:])
        let players = rig.media?.source as? SamplePlayers, events = rig.clock?.calendar.source as? SampleEvents
        widgets.close()
        widgets.place([])
        players?.states = [SamplePlayers.track]
        players?.isDenied = false
        events?.access = .allowed
        rig.media?.hidesWhenIdle = false
        let samples = start.source as? SampleStartSource
        start.close()
        TaskbarSettings.shared.showStartButton = true
        TaskbarSettings.shared.useWindowsLogo = false
        TaskbarSettings.shared.showRecommended = true
        TaskbarSettings.shared.switcherEnabled = true
        TaskbarSettings.shared.switcherShortcut = .defaultShortcut
        TaskbarSettings.shared.switcherDisplay = .pointer
        TaskbarSettings.shared.switcherThumbnailScale = TaskbarSettings.defaultSwitcherThumbnailScale
        samples?.files = SampleStartSource.sampleFiles
        samples?.library = SampleStartSource.sampleApps
        samples?.needsFolderAccess = false
        start.shownPinned.forEach(start.unpin)
        SampleStartSource.pinned.forEach(start.pin)
        start.showsAllPinned = false
        start.view = .category
        // Longer than the moment after a drag in which clicks are ignored.
        try? await Task.sleep(for: .milliseconds(400))
        model.entries.forEach { model.picker.hover($0, on: model.mainDisplay, false) }
        pinned.forEach(model.pin)
        TaskbarSettings.shared.scale = 1
        TaskbarSettings.shared.appearance = .system
        TaskbarSettings.shared.iconPoints = TaskbarSettings.defaultIcon
        TaskbarSettings.shared.iconSpacing = TaskbarSettings.defaultSpacing
        TaskbarSettings.shared.iconLift = TaskbarSettings.defaultLift
        TaskbarSettings.shared.thumbnailScale = TaskbarSettings.defaultThumbnailScale
        // Transparency effects off on the -solid pages only (S-086).
        TaskbarSettings.shared.transparency = .standard
        TaskbarSettings.shared.transparency.isOn = !page.isSolid
        if page.isMica { TaskbarSettings.shared.transparency.kind = .mica }
        // Strength at 100% (S-088).
        if page.isStrongTransparency { TaskbarSettings.shared.transparency.strength = 1 }
        if page.usesBackdrop { backdrop.show(on: taskbar.screen) }
    }

    /// Captures the real window with screencapture, so blur and materials
    /// look as on screen. That needs Screen Recording permission for the app
    /// that started this one (your terminal, or Claude). Without it, falls
    /// back to drawing the view hierarchy, which leaves the blur blank.
    private static func capture(_ window: NSWindow, to path: String, asOnScreen: Bool = false) {
        if NSApp.isHidden { NSApp.unhideWithoutActivation() }
        window.orderFrontRegardless()
        let size = window.contentView?.bounds.size ?? .zero
        GridProbes.shared.write(to: path.replacingOccurrences(of: ".png", with: "-layout.json"), window: size)
        try? FileManager.default.removeItem(atPath: path)
        // The first capture of a run sometimes misses the window. Try three times.
        for _ in 1...3 {
            let shot = Process()
            shot.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
            // -R counts from the top left of the main display.
            let top = (NSScreen.screens.first?.frame.maxY ?? 0) - window.frame.maxY
            let region = "\(Int(window.frame.minX)),\(Int(top)),\(Int(window.frame.width)),\(Int(window.frame.height))"
            shot.arguments = asOnScreen ? ["-x", "-R", region, path] : ["-x", "-o", "-l", String(window.windowNumber), path]
            try? shot.run()
            shot.waitUntilExit()
            if FileManager.default.fileExists(atPath: path) {
                print("SNAPSHOT \(path)")
                return
            }
            Thread.sleep(forTimeInterval: 0.5)
        }
        guard let view = window.contentView?.superview ?? window.contentView,
              let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return }
        view.cacheDisplay(in: view.bounds, to: rep)
        if let data = rep.representation(using: .png, properties: [:]) {
            try? data.write(to: URL(fileURLWithPath: path))
            print("SNAPSHOT \(path) (fallback: no Screen Recording permission, the blur is blank)")
        }
    }
}

/// A busy window behind the taskbar and Start for the Acrylic pages: the
/// sample wallpaper with rows of text, so a snapshot shows how much comes through.
private final class Backdrop {
    private var panel: NSPanel?

    func show(on screen: NSScreen?) {
        guard let screen else { return }
        if panel == nil {
            let panel = NSPanel(contentRect: screen.frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
            // Just under the taskbar, so it is behind every Rebar surface.
            panel.level = NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue - 1)
            panel.contentView = NSHostingView(rootView: BackdropView())
            self.panel = panel
        }
        panel?.setFrame(screen.frame, display: true)
        panel?.orderFrontRegardless()
    }

    func hide() { panel?.orderOut(nil) }
}

private struct BackdropView: View {
    var body: some View {
        ZStack {
            if let picture = SeedData.wallpaper() {
                Image(decorative: picture, scale: 1).resizable()
            }
            VStack(alignment: .leading, spacing: Space.md) {
                ForEach(0..<40, id: \.self) { row in
                    Text(String(repeating: "Window behind the taskbar \(row)   ", count: 8))
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(row.isMultiple(of: 2) ? Color.white : Color.black)
                        .lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
        }
        .ignoresSafeArea()
    }
}
