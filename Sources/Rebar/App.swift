import AppKit
import SwiftData
import SwiftUI
import RebarKit

// Rebar
//   Rebar                      the taskbar
//   APP_STORE=<file> Rebar     use another database; no real windows are read or touched
//   APP_SNAPSHOT=<dir> Rebar   save PNGs of the taskbar and the Permissions window in light and dark, then quit
//   APP_SEED=1 Rebar           sample pins and windows on a /tmp store (tools/snap.sh)
//   Rebar --selftest           run the self-test on a /tmp store and quit with 0 or 1 (tools/selftest.sh)
//   Rebar --windows            print the windows Accessibility reports, then quit
//   Rebar --perf               ask the running copy to time Start and its live thumbnails, print the numbers
//   Rebar --perf start         the same, Start only
//   Rebar --perf menu          time the taskbar menu and a jump list only
//   Rebar --perf switcher      time the window switcher only
//   Rebar --perf windows       time the window scans only
//   Rebar --version            print the version and build number, then quit

@main
struct RebarApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate

    var body: some Scene {
        // The taskbar and the Permissions window are AppKit windows. A SwiftUI
        // app needs one scene; this one opens nothing until Settings exists.
        Settings { EmptyView() }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    private(set) var model: TaskbarModel!
    private(set) var permissions = Permissions()
    private var taskbar: TaskbarController!
    private var permissionsWindow: PermissionsWindow!
    private var settingsWindow: AuxWindow<SettingsView>!
    private var live: LiveWindows?
    private var own: OwnWindows!
    private var flyout: FlyoutController!
    private var thumbnails: Thumbnails!
    private var switcher: SwitcherController!
    private var switcherTap: SwitcherTap!
    private var widgets: WidgetStore!
    private var popups: WidgetPopups!
    private var start: StartController!
    private var menus: MenuController!
    private let overlays = Overlays()
    private var perfToken: NSObjectProtocol?

    func applicationDidFinishLaunching(_ notification: Notification) {
        if CommandLine.arguments.contains("--version") { return AppVersion.run() }
        if CommandLine.arguments.contains("--windows") { return WindowDump.run() }
        if CommandLine.arguments.contains("--perf") { return PerfProbe.run() }
        let container = Store.makeContainer()
        let pins = PinStore(container: container)
        if SeedData.isRequested, Store.isOverridden, pins.load().isEmpty { pins.save(SeedData.pinned) }
        model = TaskbarModel(pins: pins)
        widgets = WidgetStore(widgets: WidgetRegistry.make(host: WidgetHost(bringForward: { [weak self] id in
            self?.model.bringForward(id)
        })))
        thumbnails = Thumbnails()
        thumbnails.samples = Store.isOverridden
        let switcherModel = SwitcherModel(model: model)
        switcherTap = SwitcherTap(switcher: switcherModel)
        settingsWindow = AuxWindow(title: TaskbarSettings.shared.settingsPage.title, size: SettingsView.openSize) { [weak self, widgets, permissions, switcherTap] in
            SettingsView(widgets: widgets, switcherTap: switcherTap, permissions: permissions,
                         showPermissions: { self?.permissionsWindow.show() })
        }
        permissionsWindow = PermissionsWindow(permissions: permissions, widgets: widgets)
        model.showPermissions = { [weak self] in self?.permissionsWindow.show() }
        model.showSettings = { [weak self] in self?.settingsWindow.show() }
        own = OwnWindows(model: model)
        own.showSettings = { [weak self] in self?.settingsWindow.show() }
        model.ownActions = own
        let isTest = Store.isOverridden
        let startModel = StartModel(source: isTest ? SampleStartSource() : LiveStartSource(),
                                    system: isTest ? RecordingSystemActions() : LiveSystemActions(), taskbarPins: model.pinned)
        menus = MenuController()
        var contents = MenuContents(model: model, widgets: widgets, start: startModel)
        if isTest { contents.quitRebar = {} }
        menus.build = { contents.items(for: $0) }
        connectOverlays(start: startModel, switcher: switcherModel)
        taskbar = TaskbarController(model: model, widgets: widgets, start: startModel, menus: menus)
        widgets.barFrame = { [weak self] in self?.taskbar.mainPanel?.frame ?? .zero }
        popups = WidgetPopups(store: widgets)
        flyout = FlyoutController(model: model, thumbnails: thumbnails) { [weak self] display in self?.taskbar.frame(on: display) ?? .zero }
        switcher = SwitcherController(switcher: switcherModel, model: model, thumbnails: thumbnails) { [weak self] display in
            self?.taskbar.frame(on: display) ?? .zero
        }
        start = StartController(start: startModel, model: model) { [weak self] display in
            self?.taskbar.frame(on: display) ?? .zero
        }

        if Store.isOverridden {
            // Test runs: sample windows, and clicks are only recorded.
            model.actions = RecordingActions()
            model.displays = SeedData.displays
            if SeedData.isRequested { model.apply(windows: SeedData.windows, active: nil) }
        } else {
            let live = LiveWindows(model: model)
            live.onWindowResignedFront = { [weak self] id in self?.thumbnails.snapshot(id) }
            model.actions = live
            live.start()
            self.live = live
            switcherTap.start()
            model.canSeeWindows = permissions.accessibility
            permissions.onChange = { [weak self] in
                self?.model.canSeeWindows = self?.permissions.accessibility ?? true
                self?.live?.scheduleScan()
                self?.switcherTap.sync()
                self?.permissionsWindow.closeIfDone()
            }
            permissions.startWatching()
            DockHider.sync()
            trackDock()
            perfToken = DistributedNotificationCenter.default().addObserver(forName: PerfProbe.request, object: nil, queue: .main) { [weak self] note in
                let only = (note.object as? String).flatMap(PerfProbe.Part.init)
                MainActor.assumeIsolated {
                    guard let self else { return }
                    Task {
                        switch only {
                        case .windows: if let live = self.live { await PerfProbe.measureWindows(live) }
                        case .menu: await PerfProbe.measureMenus(self.menus, model: self.model, bar: self.taskbar)
                        case .switcher: await PerfProbe.measureSwitcher(self.switcher, model: self.model)
                        case .start, nil:
                            await PerfProbe.measure(model: self.model, thumbnails: self.flyout.thumbnails, start: self.start,
                                                    startOnly: only == .start)
                        }
                    }
                }
            }
            // Screen Recording only improves thumbnails, so only Accessibility opens the window by itself.
            if !permissions.accessibility { permissionsWindow.show() }
        }
        taskbar.show()
        if !isTest {
            menus.warmUp()
            switcher.warmUp()
        }
        warmIcons()

        Snapshot.runIfRequested(Snapshot.Rig(model: model, permissions: permissions, taskbar: taskbar,
                                             permissionsWindow: permissionsWindow, settingsWindow: settingsWindow,
                                             flyout: flyout, switcher: switcher, widgets: widgets, popups: popups,
                                             start: start, menus: menus))
        SelfTest.runIfRequested {
            guard let actions = model.actions as? RecordingActions else { return nil }
            return SelfTest.Rig(model: model, pins: pins, actions: actions, flyout: flyout, switcher: switcher,
                                taskbar: taskbar, menus: menus, widgets: widgets, popups: popups, start: start, own: own)
        }
    }

    /// One overlay at a time: the thumbnail picker, a menu, a widget popup, Start, and the window switcher.
    private func connectOverlays(start: StartModel, switcher: SwitcherModel) {
        let picker = model.picker, menus = menus!, widgets = widgets!
        overlays.register(.picker, isOpen: { picker.open != nil }, close: { picker.close() })
        overlays.register(.menu, isOpen: { menus.isOpen }, close: { menus.close() })
        overlays.register(.popup, isOpen: { widgets.popup != nil }, close: { widgets.close() })
        overlays.register(.start, isOpen: { start.isOpen }, close: { start.close() })
        overlays.register(.switcher, isOpen: { switcher.isOpen }, close: { switcher.cancel() })
        let overlays = overlays
        picker.willOpen = { overlays.opening(.picker) }
        picker.mayOpen = { overlays.allowsHoverPicker }
        menus.willOpen = { overlays.opening(.menu) }
        widgets.willOpenPopup = { overlays.opening(.popup) }
        start.willOpen = { overlays.opening(.start) }
        switcher.willOpen = { overlays.opening(.switcher) }
    }

    /// Draws the app icons of the jump list and the window switcher ahead of
    /// time, off the main thread, whenever the taskbar's app icons change.
    private func warmIcons() {
        let apps = withObservationTracking {
            Set(model.entries.map(\.bundleID))
        } onChange: { [weak self] in
            Task { @MainActor in self?.warmIcons() }
        }
        Task {
            for dark in [false, true] {
                await IconPictures.shared.warm(apps.map { .app($0) }, sizes: [Win11.menuIcon, Win11.titleIcon, Win11.cell], dark: dark)
            }
        }
    }

    /// Hides or shows the Dock when the setting changes.
    private func trackDock() {
        withObservationTracking {
            _ = TaskbarSettings.shared.hideDock
        } onChange: { [weak self] in
            Task { @MainActor in
                DockHider.sync()
                self?.trackDock()
            }
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    /// The self-test's result becomes the exit code, after a normal quit.
    func applicationWillTerminate(_ notification: Notification) {
        DockHider.restore()
        if SelfTest.requested { exit(SelfTest.exitCode) }
    }
}

/// Rebar was called WinBar. On the first run under the new name, the pins
/// and settings saved under the old one move over. Never in test runs.
enum FormerName {
    static let carryOver: Void = {
        guard !Store.isOverridden else { return }
        let files = FileManager.default
        let support = URL.applicationSupportDirectory
        let old = support.appending(path: "WinBar", directoryHint: .isDirectory)
        let new = support.appending(path: "Rebar", directoryHint: .isDirectory)
        if files.fileExists(atPath: old.path), !files.fileExists(atPath: new.path),
           (try? files.moveItem(at: old, to: new)) != nil {
            // The database is three files: .store, .store-shm, .store-wal.
            for file in (try? files.contentsOfDirectory(atPath: new.path)) ?? [] where file.hasPrefix("WinBar.store") {
                let renamed = "Rebar.store" + file.dropFirst("WinBar.store".count)
                try? files.moveItem(at: new.appending(path: file), to: new.appending(path: renamed))
            }
        }
        let defaults = UserDefaults.standard
        if !defaults.bool(forKey: "formerName.carriedOver") {
            for (key, value) in defaults.persistentDomain(forName: "com.verswfi.winbar") ?? [:]
            where defaults.object(forKey: key) == nil && !key.hasPrefix("NS") {
                defaults.set(value, forKey: key)
            }
            defaults.set(true, forKey: "formerName.carriedOver")
        }
    }()
}

/// Where the data lives: ~/Library/Application Support/Rebar/Rebar.store
enum Store {
    /// True when APP_STORE points somewhere else (tests, snapshots, seed data).
    static let isOverridden: Bool = !(ProcessInfo.processInfo.environment["APP_STORE"] ?? "").isEmpty

    static var url: URL {
        if let path = ProcessInfo.processInfo.environment["APP_STORE"], !path.isEmpty {
            return URL(fileURLWithPath: path)
        }
        let dir = URL.applicationSupportDirectory.appending(path: "Rebar", directoryHint: .isDirectory)
        FormerName.carryOver
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appending(path: "Rebar.store")
    }

    static func makeContainer() -> ModelContainer {
        do {
            return try ModelContainer(for: PinnedApp.self, configurations: ModelConfiguration(url: url))
        } catch {
            fatalError("Could not open the database at \(url.path): \(error)")
        }
    }
}
