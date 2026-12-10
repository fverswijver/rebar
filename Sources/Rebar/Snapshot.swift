import AppKit
import IOKit.pwr_mgt
import SwiftUI
import RebarKit

/// Screenshot mode for agents (tools/snap.sh).
///   APP_STORE=/tmp/test.store APP_SEED=1 APP_SNAPSHOT=/tmp/shots ~/Applications/Rebar.app/Contents/MacOS/Rebar
/// writes <page>-light.png and <page>-dark.png for every page below, then quits.
/// APP_SNAPSHOT_PAGES=bar-default,permissions limits the pages.
enum Snapshot {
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
        case flyoutNoPermission = "flyout-no-permission"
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
    }

    static func runIfRequested(model: TaskbarModel, permissions: Permissions, taskbar bars: TaskbarController,
                               permissionsWindow: PermissionsWindow, settingsWindow: AuxWindow<SettingsView>, flyout: FlyoutController,
                               widgets: WidgetStore, popups: WidgetPopups, start startPanel: StartController, menus: MenuController) {
        let env = ProcessInfo.processInfo.environment
        guard let dir = env["APP_SNAPSHOT"], !dir.isEmpty else { return }
        // Snapshots never run against the real database or real windows.
        guard Store.isOverridden else {
            print("SNAPSHOT refused: set APP_STORE to a file in /tmp")
            NSApp.terminate(nil)
            return
        }
        let only = env["APP_SNAPSHOT_PAGES"].map { Set($0.split(separator: ",").map(String.init)) }
        guard let taskbar = bars.mainPanel else { return }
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
            let pinned = model.pinned
            let saved = (TaskbarSettings.shared.scale, TaskbarSettings.shared.appearance, TaskbarSettings.shared.iconPoints,
                         TaskbarSettings.shared.iconSpacing, TaskbarSettings.shared.iconLift)
            let savedTransparency = TaskbarSettings.shared.transparency
            let backdrop = Backdrop()
            for mode in ["light", "dark"] {
                NSApp.appearance = NSAppearance(named: mode == "light" ? .aqua : .darkAqua)
                for page in Page.allCases where only?.contains(page.rawValue) ?? true {
                    var window: NSWindow = taskbar
                    flyout.thumbnails.samples = true
                    model.picker.close()
                    model.endDrag()
                    model.canSeeWindows = true
                    model.setBadges([:])
                    let clock = widgets.widget(ClockWidget.self), media = widgets.widget(MediaWidget.self)
                    let players = media?.source as? SamplePlayers, events = clock?.calendar.source as? SampleEvents
                    widgets.close()
                    widgets.place([])
                    players?.states = [SamplePlayers.track]
                    players?.isDenied = false
                    events?.access = .allowed
                    media?.hidesWhenIdle = false
                    let both = [media?.id, clock?.id].compactMap { $0 }
                    let start = startPanel.start, samples = start.source as? SampleStartSource
                    start.close()
                    TaskbarSettings.shared.showStartButton = true
                    TaskbarSettings.shared.useWindowsLogo = false
                    TaskbarSettings.shared.showRecommended = true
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
                    // Transparency effects off on the -solid pages only (S-086).
                    TaskbarSettings.shared.transparency = .standard
                    TaskbarSettings.shared.transparency.isOn = ![.barSolid, .startSolid, .barMenuSolid].contains(page)
                    if [.barMica, .barMicaStrong, .startMica, .barMenuMica].contains(page) { TaskbarSettings.shared.transparency.kind = .mica }
                    // Strength at 100% (S-088).
                    if [.barMicaStrong, .barAcrylicStrong, .startAcrylicStrong].contains(page) { TaskbarSettings.shared.transparency.strength = 1 }
                    // Acrylic shows what is behind: a busy window, the same in every run.
                    if [.barAcrylic, .barAcrylicStrong, .startAcrylicStrong].contains(page) { backdrop.show(on: taskbar.screen) }
                    switch page {
                    case .barEmpty:
                        pinned.forEach(model.unpin)
                        model.apply(windows: [], active: nil)
                    case .barDefault, .barSolid, .barMica, .barMicaStrong, .barAcrylic, .barAcrylicStrong:
                        model.apply(windows: SeedData.windows, active: nil)
                    case .barActive:
                        model.apply(windows: SeedData.windows, active: SeedData.safari)
                    case .barLaunching:
                        model.apply(windows: SeedData.windows.filter { $0.bundleID != SeedData.safari }, active: nil)
                        if let safari = model.entries.first(where: { $0.bundleID == SeedData.safari }) { model.click(safari) }
                    case .barCrowded:
                        model.apply(windows: crowd, active: SeedData.safari)
                    case .barLarge:
                        TaskbarSettings.shared.scale = 1.5
                        model.apply(windows: SeedData.windows, active: SeedData.safari)
                    case .barIconsSmall, .barIconsLarge:
                        TaskbarSettings.shared.iconPoints = page == .barIconsSmall ? 26 : 37
                        model.apply(windows: SeedData.windows, active: SeedData.safari)
                    case .barIconsSpaced:
                        // The largest icons, with more room between them and the most lift.
                        TaskbarSettings.shared.iconPoints = 38
                        TaskbarSettings.shared.iconSpacing = 12
                        TaskbarSettings.shared.iconLift = 4
                        model.apply(windows: SeedData.windows, active: SeedData.safari)
                    case .barForcedDark:
                        TaskbarSettings.shared.appearance = .dark
                        model.apply(windows: SeedData.windows, active: SeedData.safari)
                    case .settings, .settingsAppIcons, .settingsApps, .settingsStart, .settingsWidgets, .settingsSystem:
                        TaskbarSettings.shared.scale = TaskbarSettings.defaultSize
                        TaskbarSettings.shared.settingsPage = switch page {
                        case .settingsAppIcons: .appIcons
                        case .settingsApps: .apps
                        case .settingsStart: .start
                        case .settingsWidgets: .widgets
                        case .settingsSystem: .system
                        default: .taskbar
                        }
                        settingsWindow.show()
                        window = settingsWindow.window ?? taskbar
                    case .flyoutOne, .flyoutMany, .flyoutNoPermission:
                        flyout.thumbnails.samples = page != .flyoutNoPermission
                        model.apply(windows: SeedData.windows, active: SeedData.safari)
                        let id = page == .flyoutOne ? "com.apple.finder" : SeedData.safari
                        if let entry = model.entries.first(where: { $0.bundleID == id }) {
                            // A click pins the picker for Safari; for one window, hover opens it.
                            if page == .flyoutOne { model.picker.hover(entry, on: model.mainDisplay, true) } else { model.click(entry) }
                        }
                        window = flyout.panel
                    case .barNoAccess:
                        model.canSeeWindows = false
                        model.apply(windows: [], active: nil)
                    case .barBadge, .barAttention:
                        model.apply(windows: SeedData.windows, active: SeedData.safari)
                        model.setBadges(page == .barBadge ? [:] : ["com.apple.mail": "2"])
                        model.apply(windows: SeedData.windows, active: page == .barBadge ? "com.apple.mail" : SeedData.safari)
                        model.setBadges(["com.apple.mail": "3", "com.apple.finder": "128"])
                    case .barProfiles, .barProfilesLarge, .barProfilesPictures:
                        // Large icons leave little room in the cell; the last profile icon's mark must not be cut.
                        if page == .barProfilesLarge { TaskbarSettings.shared.iconPoints = 38 }
                        TaskbarSettings.shared.profilePictures = page == .barProfilesPictures
                        for (id, picture) in SeedData.profilePictures { model.pictures.set(picture, for: id) }
                        model.apply(windows: SeedData.profileWindows.filter { $0.bundleID != "com.apple.mail" }, active: SeedData.edge)
                    case .barProfilesPinned:
                        // Work pinned and closed, beside a running Personal.
                        model.apply(windows: SeedData.profileWindows, active: SeedData.edge)
                        model.pin(AppEntry.iconID(bundleID: SeedData.edge, profile: SeedData.work))
                        model.apply(windows: SeedData.profileWindows.filter { $0.profile != SeedData.work }, active: "com.apple.finder")
                    case .barProfilesBadge:
                        // Mail active, so Edge's new badge asks for attention on its first icon only.
                        model.setBadges([:])
                        model.apply(windows: SeedData.profileWindows, active: "com.apple.mail")
                        model.setBadges([SeedData.edge: "4"])
                    case .barDrag:
                        model.apply(windows: SeedData.windows, active: nil)
                        if let mail = model.entries.first(where: { $0.bundleID == "com.apple.mail" }) {
                            model.drag(mail, translation: -70, pitch: Win11.cell + Win11.iconGap)
                        }
                    case .barWidgets, .barWidgetsIdle, .barWidgetsHidden, .barWidgetsNoAccess, .barWidgetsCrowded, .barWidgetsLarge, .barArrangingPlaced:
                        if page == .barWidgetsIdle || page == .barWidgetsHidden { players?.states = [] }
                        if page == .barWidgetsHidden { media?.hidesWhenIdle = true }
                        if page == .barWidgetsNoAccess { players?.isDenied = true }
                        if page == .barWidgetsLarge { TaskbarSettings.shared.scale = 1.5 }
                        widgets.place(both)
                        if page == .barArrangingPlaced { widgets.open(.drawer) }
                        model.apply(windows: page == .barWidgetsCrowded ? crowd : SeedData.windows, active: SeedData.safari)
                    case .barArranging, .widgetDrawer:
                        model.apply(windows: SeedData.windows, active: SeedData.safari)
                        if page == .widgetDrawer { widgets.place([clock?.id].compactMap { $0 }) }
                        widgets.open(.drawer)
                        if page == .widgetDrawer { window = popups.panel }
                    case .calendarPopup, .calendarNoAccess, .mediaPopup, .mediaPopupSeeking:
                        model.apply(windows: SeedData.windows, active: SeedData.safari)
                        if page == .calendarNoAccess { events?.access = .denied }
                        widgets.place(both)
                        await media?.refresh()
                        let showsMedia = page == .mediaPopup || page == .mediaPopupSeeking
                        if let id = showsMedia ? media?.id : clock?.id { widgets.open(.widget(id)) }
                        // The thumb held at 2:30 while the progress bar is dragged.
                        if page == .mediaPopupSeeking { media?.held = 150 }
                        window = popups.panel
                    case .barSecondary, .flyoutSecondary:
                        // Widgets are placed, and still only the main taskbar shows them.
                        widgets.place(both)
                        bars.showSecondSample()
                        model.apply(windows: SeedData.windows, active: SeedData.safari)
                        window = bars.panels[SeedData.secondDisplay] ?? taskbar
                        if page == .flyoutSecondary, let entry = model.entries(on: SeedData.secondDisplay).first(where: { $0.bundleID == SeedData.safari }) {
                            model.click(entry, on: SeedData.secondDisplay)
                            window = flyout.panel
                        }
                    case .barStartOpen, .barStartWindows, .barNoStart:
                        TaskbarSettings.shared.useWindowsLogo = page == .barStartWindows
                        TaskbarSettings.shared.showStartButton = page != .barNoStart
                        model.apply(windows: SeedData.windows, active: SeedData.safari)
                        if page == .barStartOpen { start.open(on: model.mainDisplay) }
                    case .startDefault, .startSolid, .startMica, .startAcrylicStrong, .startPinnedEmpty, .startPinnedAll, .startPinnedDrag, .startRecommendedEmpty, .startRecommendedAsk,
                         .startNoRecommended, .startAllCategory, .startCategoryOpen, .startAllGrid, .startAllList, .startViewMenu, .startAccountMenu, .startPowerMenu:
                        model.apply(windows: SeedData.windows, active: SeedData.safari)
                        if page == .startPinnedEmpty { start.shownPinned.forEach(start.unpin) }
                        if page == .startPinnedAll {
                            samples?.library.map(\.bundleID).forEach(start.pin)
                            start.showsAllPinned = true
                        }
                        if page == .startRecommendedAsk { samples?.needsFolderAccess = true }
                        if page == .startRecommendedEmpty || page == .startRecommendedAsk {
                            samples?.files = []
                            samples?.library = SampleStartSource.sampleApps.filter { $0.added == nil }
                        }
                        if page == .startNoRecommended { TaskbarSettings.shared.showRecommended = false }
                        if page == .startAllGrid { start.view = .grid }
                        if page == .startAllList { start.view = .list }
                        start.open(on: model.mainDisplay)
                        await start.refresh()
                        if page == .startPinnedDrag, let mail = start.shownPinned.dropFirst().first {
                            start.drag(mail, translation: CGSize(width: 250, height: 20), inside: true, columns: 8, count: start.shownPinned.count) // grid: ok a pointer movement
                        }
                        if page == .startCategoryOpen { start.openCategory = start.groups.first?.name }
                        if [.startAllCategory, .startCategoryOpen, .startAllGrid, .startAllList, .startViewMenu].contains(page) { start.scroll(to: .all) }
                        if page == .startViewMenu { start.menu = .view }
                        if page == .startAccountMenu { start.menu = .account }
                        if page == .startPowerMenu { start.menu = .power }
                        window = startPanel.panel
                    case .barSettingsOpen:
                        // Taskbar settings open and in front: Rebar's own app icon shows, active.
                        settingsWindow.show()
                        try? await Task.sleep(for: .seconds(0.3))
                        model.apply(windows: SeedData.windows, active: OwnWindows.bundleID)
                    case .barMenu, .barMenuSolid, .barMenuMica, .jumpMenu, .jumpMenuClosed, .jumpMenuProfile, .jumpMenuMinimized, .jumpMenuApp, .widgetMenu:
                        // Menus drawn like Windows 11 (S-081 to S-085). The frame is the taskbar's.
                        let bar = taskbar.frame
                        var windows = page == .jumpMenuProfile ? SeedData.profileWindows : SeedData.windows
                        if page == .jumpMenuMinimized, let index = windows.firstIndex(where: { $0.id == 22 }) { windows[index].isMinimized = true }
                        model.apply(windows: windows, active: "com.apple.mail")
                        if page == .widgetMenu { widgets.place(both) }
                        let target: MenuController.Target = switch page {
                        case .barMenu, .barMenuSolid, .barMenuMica: .taskbar(model.mainDisplay)
                        case .jumpMenuClosed: .app("com.apple.iCal", model.mainDisplay)
                        case .jumpMenuProfile: .app(AppEntry.iconID(bundleID: SeedData.edge, profile: SeedData.work), model.mainDisplay)
                        case .widgetMenu: .widget(clock?.id ?? "clock")
                        default: .app(SeedData.safari, model.mainDisplay)
                        }
                        menus.open(target, centeredOn: bar.midX, above: bar)
                        if page == .jumpMenuApp { menus.openMore(for: "app") }
                        // The row under the pointer, as a person would see it.
                        menus.state.highlighted = switch page {
                        case .jumpMenuApp: menus.more.first?.id
                        case .barMenu, .barMenuSolid, .barMenuMica, .widgetMenu: menus.items.first { $0.row != nil }?.id
                        default: "app"
                        }
                        menus.state.inMore = page == .jumpMenuApp
                        window = menus.panel
                    case .permissions, .permissionsAllowed:
                        permissions.override = page == .permissionsAllowed
                        permissionsWindow.show()
                        window = permissionsWindow.window ?? taskbar
                    }
                    await media?.refresh()
                    try? await Task.sleep(for: .seconds(1))
                    // A capture of the window alone blurs nothing behind it; Acrylic's pages take the screen there.
                    capture(window, to: "\(dir)/\(page.rawValue)-\(mode).png",
                            asOnScreen: [.barAcrylic, .barAcrylicStrong, .startAcrylicStrong].contains(page))
                    permissionsWindow.window?.orderOut(nil)
                    // Closed, not ordered out, so the next page opens calm as it does for a person.
                    settingsWindow.window?.close()
                    media?.held = nil
                    menus.close()
                    backdrop.hide()
                }
            }
            widgets.close()
            widgets.place([])
            startPanel.start.close()
            widgets.widget(MediaWidget.self)?.hidesWhenIdle = false
            (TaskbarSettings.shared.scale, TaskbarSettings.shared.appearance, TaskbarSettings.shared.iconPoints,
             TaskbarSettings.shared.iconSpacing, TaskbarSettings.shared.iconLift) = saved
            TaskbarSettings.shared.transparency = savedTransparency
            print("SNAPSHOT done \(dir)")
            NSApp.terminate(nil)
        }
    }

    /// Forty apps, to show how the cells shrink.
    private static var crowd: [WindowInfo] {
        let apps = ["com.apple.finder", "com.apple.Safari", "com.apple.mail", "com.apple.Notes", "com.apple.Terminal",
                    "com.apple.iCal", "com.apple.Music", "com.apple.Maps", "com.apple.Photos", "com.apple.TextEdit"]
        return (0..<40).map { index in
            WindowInfo(id: UInt32(1000 + index), pid: Int32(index), bundleID: index < apps.count ? apps[index] : "\(apps[index % apps.count]).copy\(index)")
        }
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

