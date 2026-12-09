import AppKit
import RebarKit

/// What each Rebar menu holds: the taskbar menu (S-081), an app icon's jump
/// list (S-082 to S-084), and a widget's menu (S-085).
struct MenuContents {
    let model: TaskbarModel
    let widgets: WidgetStore
    let start: StartModel
    /// Quits Rebar; replaced in test runs, which must keep running.
    var quitRebar: () -> Void = { NSApp.terminate(nil) }

    func items(for target: MenuController.Target) -> [MenuItem] {
        switch target {
        case .taskbar: taskbar
        case .app(let id, let display): model.entries(on: display).first { $0.id == id }.map { jumpList($0, on: display) } ?? []
        case .widget(let id): widget(id)
        }
    }

    // MARK: - Taskbar menu

    var taskbar: [MenuItem] {
        [
            .row(MenuRow(id: "widgets", title: "Widgets", picture: .symbol("rectangle.3.group")) { [widgets] in widgets.open(.drawer) }),
            .row(MenuRow(id: "settings", title: "Taskbar settings", picture: .symbol("gearshape")) { [model] in model.showSettings() }),
            .row(MenuRow(id: "permissions", title: "Permissions", picture: .symbol("checkmark.shield")) { [model] in model.showPermissions() }),
            .separator("quit"),
            .row(MenuRow(id: "quit", title: "Quit Rebar", picture: .symbol("power"), action: quitRebar)),
        ]
    }

    // MARK: - Jump list

    func jumpList(_ entry: AppEntry, on display: UInt32) -> [MenuItem] {
        let own = entry.bundleID == OwnWindows.bundleID
        var items: [MenuItem] = []
        // Windows, front to back, when there is more than one to choose from (S-083).
        if entry.windows.count > 1 {
            items.append(.heading("Windows"))
            for window in entry.windows.prefix(Win11.menuWindows) {
                let title = window.title.isEmpty ? AppCatalog.shared.name(for: entry.bundleID) : window.title
                items.append(.row(MenuRow(id: "window/\(window.id)", title: title,
                                          picture: .symbol(window.isMinimized ? "dock.arrow.down.rectangle" : "macwindow"),
                                          truncation: .middle) { [model] in model.show(window) }))
            }
            items.append(.separator("windows"))
        }
        // The app's name and its actions, nearest the app icon (S-082). The name opens
        // its second menu, however it is chosen, as every row with a chevron does.
        var name = MenuRow(id: "app", title: own ? "Rebar" : model.title(entry), picture: .app(entry.bundleID),
                           mark: model.profileMark(entry)) {}
        name.more = more(for: entry, own: own, on: display)
        items.append(.row(name))
        if !own {
            let pinned = model.isPinned(entry.id)
            items.append(.row(MenuRow(id: "pin", title: pinned ? "Unpin from taskbar" : "Pin to taskbar",
                                      picture: .symbol(pinned ? "pin.slash" : "pin")) { [model] in
                if pinned { model.unpin(entry.id) } else { model.pin(entry.id) }
            }))
        }
        if entry.isRunning {
            items.append(.row(MenuRow(id: "close", title: entry.windows.count == 1 ? "Close window" : "Close all windows",
                                      picture: .symbol("xmark")) { [model] in model.closeAll(entry.id) }))
        }
        return items
    }

    /// The second menu beside the app's name (S-084): a new window (or Open, or
    /// Taskbar settings for Rebar), Pin to Start, and Quit.
    private func more(for entry: AppEntry, own: Bool, on display: UInt32) -> [MenuItem] {
        var items: [MenuItem] = []
        if own {
            items.append(.row(MenuRow(id: "newWindow", title: "Taskbar settings", picture: .symbol("gearshape")) { [model] in model.showSettings() }))
        } else if entry.isRunning {
            items.append(.row(MenuRow(id: "newWindow", title: "New window", picture: .symbol("macwindow.badge.plus")) { [model] in model.newWindow(entry) }))
        } else {
            items.append(.row(MenuRow(id: "open", title: "Open", picture: .symbol("arrow.up.forward.app")) { [model] in
                model.click(entry, on: display)
            }))
        }
        if !own, TaskbarSettings.shared.showStartButton {
            let pinned = start.isPinned(entry.bundleID)
            items.append(.row(MenuRow(id: "start", title: pinned ? "Unpin from Start" : "Pin to Start",
                                      picture: .symbol(pinned ? "pin.slash" : "square.grid.2x2")) { [start] in
                if pinned { start.unpin(entry.bundleID) } else { start.pin(entry.bundleID) }
            }))
        }
        // Finder always runs, so it has no Quit.
        if entry.isRunning, entry.bundleID != "com.apple.finder" {
            let name = own ? "Rebar" : AppCatalog.shared.name(for: entry.bundleID)
            items.append(.row(MenuRow(id: "quitApp", title: "Quit \(name)", picture: .symbol("power")) { [model] in
                model.quit(entry.bundleID)
            }))
        }
        return items
    }

    // MARK: - Widget menu

    func widget(_ id: String) -> [MenuItem] {
        [
            .row(MenuRow(id: "remove", title: "Remove from taskbar", picture: .symbol("minus.circle")) { [widgets] in widgets.remove(id) }),
            .separator("drawer"),
            .row(MenuRow(id: "widgets", title: "Widgets", picture: .symbol("rectangle.3.group")) { [widgets] in widgets.open(.drawer) }),
        ]
    }
}
