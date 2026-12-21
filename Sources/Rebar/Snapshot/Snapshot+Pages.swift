import AppKit
import RebarKit

extension Snapshot {
    /// Sets up `page` and returns the window to capture.
    static func prepare(_ page: Page, rig: Rig, pinned: [String], taskbar: NSWindow) async -> NSWindow {
        switch page {
        case .barEmpty, .barDefault, .barSolid, .barMica, .barMicaStrong, .barAcrylic, .barAcrylicStrong,
             .barActive, .barLaunching, .barCrowded, .barLarge, .barForcedDark,
             .barIconsSmall, .barIconsLarge, .barIconsSpaced, .barSettingsOpen, .barNoAccess,
             .barBadge, .barAttention, .barDrag,
             .barProfiles, .barProfilesLarge, .barProfilesBadge, .barProfilesPinned, .barProfilesPictures:
            return await prepareTaskbar(page, rig: rig, pinned: pinned, taskbar: taskbar)
        case .settings, .settingsAppIcons, .settingsApps, .settingsSwitcher, .settingsStart, .settingsWidgets, .settingsSystem,
             .permissions, .permissionsAllowed:
            return prepareWindows(page, rig: rig, taskbar: taskbar)
        case .flyoutOne, .flyoutMany, .flyoutLarge, .flyoutDrag, .flyoutNoPermission, .barSecondary, .flyoutSecondary:
            return prepareFlyoutAndDisplays(page, rig: rig, taskbar: taskbar)
        case .switcherDefault, .switcherLarge, .switcherSolid, .switcherMica, .switcherProfiles, .switcherMany, .switcherNoPermission:
            return prepareSwitcher(page, rig: rig, taskbar: taskbar)
        case .barWidgets, .barWidgetsIdle, .barWidgetsHidden, .barWidgetsNoAccess,
             .barWidgetsCrowded, .barWidgetsLarge, .barArranging, .barArrangingPlaced,
             .widgetDrawer, .calendarPopup, .calendarNoAccess, .mediaPopup, .mediaPopupSeeking:
            return await prepareWidgets(page, rig: rig, taskbar: taskbar)
        case .barStartOpen, .barStartWindows, .barNoStart,
             .startDefault, .startSolid, .startMica, .startAcrylicStrong,
             .startPinnedEmpty, .startPinnedAll, .startPinnedDrag,
             .startRecommendedEmpty, .startRecommendedAsk, .startNoRecommended,
             .startAllCategory, .startCategoryOpen, .startAllGrid, .startAllList,
             .startViewMenu, .startAccountMenu, .startPowerMenu:
            return await prepareStart(page, rig: rig, taskbar: taskbar)
        case .barMenu, .barMenuSolid, .barMenuMica,
             .jumpMenu, .jumpMenuClosed, .jumpMenuProfile, .jumpMenuMinimized, .jumpMenuApp, .widgetMenu:
            return prepareMenu(page, rig: rig, taskbar: taskbar)
        }
    }

    private static func prepareTaskbar(_ page: Page, rig: Rig, pinned: [String], taskbar: NSWindow) async -> NSWindow {
        let model = rig.model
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
        case .barSettingsOpen:
            // Taskbar settings open and in front: Rebar's own app icon shows, active.
            rig.settingsWindow.show()
            try? await Task.sleep(for: .seconds(0.3))
            model.apply(windows: SeedData.windows, active: OwnWindows.bundleID)
        default:
            break
        }
        return taskbar
    }

    private static func prepareWindows(_ page: Page, rig: Rig, taskbar: NSWindow) -> NSWindow {
        switch page {
        case .settings, .settingsAppIcons, .settingsApps, .settingsSwitcher, .settingsStart, .settingsWidgets, .settingsSystem:
            TaskbarSettings.shared.scale = TaskbarSettings.defaultSize
            TaskbarSettings.shared.settingsPage = switch page {
            case .settingsAppIcons: .appIcons
            case .settingsApps: .apps
            case .settingsSwitcher: .switcher
            case .settingsStart: .start
            case .settingsWidgets: .widgets
            case .settingsSystem: .system
            default: .taskbar
            }
            rig.settingsWindow.show()
            return rig.settingsWindow.window ?? taskbar
        case .permissions, .permissionsAllowed:
            rig.permissions.override = page == .permissionsAllowed
            rig.permissionsWindow.show()
            return rig.permissionsWindow.window ?? taskbar
        default:
            return taskbar
        }
    }

    private static func prepareFlyoutAndDisplays(_ page: Page, rig: Rig, taskbar: NSWindow) -> NSWindow {
        let model = rig.model
        switch page {
        case .flyoutOne, .flyoutMany, .flyoutLarge, .flyoutDrag, .flyoutNoPermission:
            rig.flyout.thumbnails.samples = page != .flyoutNoPermission
            if page == .flyoutLarge { TaskbarSettings.shared.thumbnailScale = 1.5 }
            model.apply(windows: SeedData.windows, active: SeedData.safari)
            let id = page == .flyoutOne ? "com.apple.finder" : SeedData.safari
            if let entry = model.entries.first(where: { $0.bundleID == id }) {
                // A click pins the picker for Safari; for one window, hover opens it.
                if page == .flyoutOne { model.picker.hover(entry, on: model.mainDisplay, true) } else { model.click(entry) }
            }
            if page == .flyoutDrag, let last = model.picker.windows.last {
                model.picker.drag(last, translation: -1.18 * Win11.cardWidth, pitch: Win11.cardWidth)
            }
            return rig.flyout.panel
        case .barSecondary, .flyoutSecondary:
            // Widgets are placed, and still only the main taskbar shows them.
            rig.widgets.place(rig.bothWidgets)
            rig.taskbar.showSecondSample()
            model.apply(windows: SeedData.windows, active: SeedData.safari)
            if page == .flyoutSecondary,
               let entry = model.entries(on: SeedData.secondDisplay).first(where: { $0.bundleID == SeedData.safari }) {
                model.click(entry, on: SeedData.secondDisplay)
                return rig.flyout.panel
            }
            return rig.taskbar.panels[SeedData.secondDisplay] ?? taskbar
        default:
            return taskbar
        }
    }

    private static func prepareSwitcher(_ page: Page, rig: Rig, taskbar: NSWindow) -> NSWindow {
        let model = rig.model
        rig.flyout.thumbnails.samples = page != .switcherNoPermission
        switch page {
        case .switcherProfiles:
            model.apply(windows: SeedData.profileWindows, active: SeedData.edge)
            rig.switcher.switcher.showImmediately(selected: 1, on: model.mainDisplay)
        case .switcherMany:
            let many = (0..<24).map { index in
                let apps = ["com.apple.Safari", "com.apple.finder", "com.apple.mail", "com.apple.Terminal",
                            "com.apple.Notes", "com.apple.iCal", "com.apple.Music", "com.apple.TextEdit"]
                return WindowInfo(id: UInt32(2000 + index), pid: Int32(index + 1),
                                  bundleID: apps[index % apps.count],
                                  title: "Window \(index + 1)",
                                  frame: CGRect(x: 80, y: 80, width: 900, height: 600),
                                  isMinimized: index >= 21)
            }
            model.apply(windows: many, active: "com.apple.Safari")
            rig.switcher.switcher.showImmediately(selected: 1, on: model.mainDisplay)
        default:
            if page == .switcherLarge { TaskbarSettings.shared.switcherThumbnailScale = 1.5 }
            model.apply(windows: SeedData.windows, active: SeedData.safari)
            rig.switcher.switcher.showImmediately(selected: 1, on: model.mainDisplay)
        }
        return rig.switcher.panel
    }

    private static func prepareWidgets(_ page: Page, rig: Rig, taskbar: NSWindow) async -> NSWindow {
        let model = rig.model, widgets = rig.widgets
        let clock = rig.clock, media = rig.media
        let players = media?.source as? SamplePlayers, events = clock?.calendar.source as? SampleEvents
        switch page {
        case .barWidgets, .barWidgetsIdle, .barWidgetsHidden, .barWidgetsNoAccess,
             .barWidgetsCrowded, .barWidgetsLarge, .barArrangingPlaced:
            if page == .barWidgetsIdle || page == .barWidgetsHidden { players?.states = [] }
            if page == .barWidgetsHidden { media?.hidesWhenIdle = true }
            if page == .barWidgetsNoAccess { players?.isDenied = true }
            if page == .barWidgetsLarge { TaskbarSettings.shared.scale = 1.5 }
            widgets.place(rig.bothWidgets)
            if page == .barArrangingPlaced { widgets.open(.drawer) }
            model.apply(windows: page == .barWidgetsCrowded ? crowd : SeedData.windows, active: SeedData.safari)
            return taskbar
        case .barArranging, .widgetDrawer:
            model.apply(windows: SeedData.windows, active: SeedData.safari)
            if page == .widgetDrawer { widgets.place([clock?.id].compactMap { $0 }) }
            widgets.open(.drawer)
            return page == .widgetDrawer ? rig.popups.panel : taskbar
        case .calendarPopup, .calendarNoAccess, .mediaPopup, .mediaPopupSeeking:
            model.apply(windows: SeedData.windows, active: SeedData.safari)
            if page == .calendarNoAccess { events?.access = .denied }
            widgets.place(rig.bothWidgets)
            await media?.refresh()
            let showsMedia = page == .mediaPopup || page == .mediaPopupSeeking
            if let id = showsMedia ? media?.id : clock?.id { widgets.open(.widget(id)) }
            // The thumb held at 2:30 while the progress bar is dragged.
            if page == .mediaPopupSeeking { media?.held = 150 }
            return rig.popups.panel
        default:
            return taskbar
        }
    }

    private static func prepareStart(_ page: Page, rig: Rig, taskbar: NSWindow) async -> NSWindow {
        let model = rig.model, start = rig.start.start
        let samples = start.source as? SampleStartSource
        switch page {
        case .barStartOpen, .barStartWindows, .barNoStart:
            TaskbarSettings.shared.useWindowsLogo = page == .barStartWindows
            TaskbarSettings.shared.showStartButton = page != .barNoStart
            model.apply(windows: SeedData.windows, active: SeedData.safari)
            if page == .barStartOpen { start.open(on: model.mainDisplay) }
            return taskbar
        default:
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
            return rig.start.panel
        }
    }

    private static func prepareMenu(_ page: Page, rig: Rig, taskbar: NSWindow) -> NSWindow {
        let model = rig.model, menus = rig.menus
        // Menus drawn like Windows 11 (S-081 to S-085). The frame is the taskbar's.
        let bar = taskbar.frame
        var windows = page == .jumpMenuProfile ? SeedData.profileWindows : SeedData.windows
        if page == .jumpMenuMinimized, let index = windows.firstIndex(where: { $0.id == 22 }) { windows[index].isMinimized = true }
        model.apply(windows: windows, active: "com.apple.mail")
        if page == .widgetMenu { rig.widgets.place(rig.bothWidgets) }
        let target: MenuController.Target = switch page {
        case .barMenu, .barMenuSolid, .barMenuMica: .taskbar(model.mainDisplay)
        case .jumpMenuClosed: .app("com.apple.iCal", model.mainDisplay)
        case .jumpMenuProfile: .app(AppEntry.iconID(bundleID: SeedData.edge, profile: SeedData.work), model.mainDisplay)
        case .widgetMenu: .widget(rig.clock?.id ?? "clock")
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
        return menus.panel
    }

    /// Forty apps, to show how the cells shrink.
    private static var crowd: [WindowInfo] {
        let apps = ["com.apple.finder", "com.apple.Safari", "com.apple.mail", "com.apple.Notes", "com.apple.Terminal",
                    "com.apple.iCal", "com.apple.Music", "com.apple.Maps", "com.apple.Photos", "com.apple.TextEdit"]
        return (0..<40).map { index in
            WindowInfo(id: UInt32(1000 + index), pid: Int32(index), bundleID: index < apps.count ? apps[index] : "\(apps[index % apps.count]).copy\(index)")
        }
    }
}
