import AppKit
import SwiftUI

/// The taskbar's window: sits above normal windows on every Space, never
/// takes the keyboard, and never makes Rebar the active app.
final class TaskbarPanel: NSPanel {
    init(content: some View) {
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                   backing: .buffered, defer: false)
        isFloatingPanel = true
        level = .statusBar
        hidesOnDeactivate = false
        // No .fullScreenAuxiliary: the taskbar stays off full-screen Spaces.
        collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        // Hiding for a full-screen window is instant, with no shrinking.
        animationBehavior = .none
        isMovable = false
        // Test runs must not react to the real pointer of whoever is using the Mac.
        ignoresMouseEvents = Store.isOverridden
        acceptsMouseMovedEvents = !Store.isOverridden
        setAccessibilityTitle("Taskbar")
        let host = NSHostingView(rootView: content)
        host.sizingOptions = []
        contentView = host
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

/// Keeps one taskbar at the bottom of every display.
final class TaskbarController {
    private let model: TaskbarModel
    private let widgets: WidgetStore
    private let start: StartModel
    private let menus: MenuController
    private(set) var panels: [UInt32: TaskbarPanel] = [:]
    private var screens: [UInt32: NSScreen] = [:]
    private var token: NSObjectProtocol?
    /// Test runs use one made-up main display, and a second one on request.
    private let isTest = Store.isOverridden

    var mainPanel: TaskbarPanel? { panels[model.mainDisplay] }

    init(model: TaskbarModel, widgets: WidgetStore, start: StartModel, menus: MenuController) {
        self.model = model
        self.widgets = widgets
        self.start = start
        self.menus = menus
        token = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.sync() }
        }
        track()
    }

    /// Follows the Size and Appearance settings, and full-screen windows.
    private func track() {
        withObservationTracking {
            _ = TaskbarSettings.shared.scale
            _ = TaskbarSettings.shared.appearance
            // A window covering a display hides its taskbar (S-077).
            _ = model.covered
        } onChange: { [weak self] in
            Task { @MainActor in
                self?.sync()
                self?.track()
            }
        }
    }

    func show() {
        sync()
    }

    /// The taskbar's frame on a display, for placing the thumbnail picker.
    func frame(on display: UInt32) -> CGRect {
        panels[display]?.frame ?? .zero
    }

    /// Adds, removes, and places taskbars to match the connected displays.
    func sync() {
        guard let main = NSScreen.screens.first else { return }
        if isTest {
            screens = [SeedData.mainDisplay: main]
            if panels[SeedData.secondDisplay] != nil { screens[SeedData.secondDisplay] = main }
        } else {
            screens = [:]
            var displays: [BarDisplay] = []
            for screen in NSScreen.screens {
                guard let id = (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value else { continue }
                screens[id] = screen
                // Accessibility frames have a top-left origin on the main display.
                let frame = CGRect(x: screen.frame.minX, y: main.frame.height - screen.frame.maxY,
                                   width: screen.frame.width, height: screen.frame.height)
                displays.append(BarDisplay(id: id, frame: frame, isMain: screen == main))
            }
            model.displays = displays
        }
        for (id, panel) in panels where screens[id] == nil {
            panel.orderOut(nil)
            panels[id] = nil
        }
        for (id, screen) in screens {
            let panel = panels[id] ?? TaskbarPanel(content: TaskbarView(display: id).environment(model).environment(widgets).environment(start).environment(menus))
            panels[id] = panel
            panel.appearance = TaskbarSettings.shared.appearance.nsAppearance
            var frame = screen.frame
            frame.size.height = Win11.barHeight
            // Snapshots use a short strip, so the app icons are readable in the PNG.
            if Snapshot.requested {
                frame.size.width = min(frame.width, Snapshot.barWidth)
                frame.origin.x = screen.frame.midX - frame.width / 2
            }
            // The made-up second display's taskbar sits above the first one.
            if isTest, id == SeedData.secondDisplay { frame.origin.y += 2 * Win11.barHeight }
            panel.setFrame(frame, display: true)
            if model.covered.contains(id) {
                // A menu never stays over a full-screen window.
                menus.close()
                panel.orderOut(nil)
            } else {
                panel.orderFrontRegardless()
            }
        }
    }

    /// Test runs: adds the taskbar of the made-up second display.
    func showSecondSample() {
        guard isTest, let main = NSScreen.screens.first else { return }
        screens[SeedData.secondDisplay] = main
        panels[SeedData.secondDisplay] = TaskbarPanel(content: TaskbarView(display: SeedData.secondDisplay).environment(model).environment(widgets).environment(start).environment(menus))
        sync()
    }
}
