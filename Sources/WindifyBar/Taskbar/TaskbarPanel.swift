import AppKit
import SwiftUI

/// The taskbar's window: sits above normal windows on every Space, never
/// takes the keyboard, and never makes WindifyBar the active app.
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
        isMovable = false
        setAccessibilityTitle("Taskbar")
        let host = NSHostingView(rootView: content)
        host.sizingOptions = []
        contentView = host
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

/// Puts the taskbar at the bottom of the main display and keeps it there.
final class TaskbarController {
    let panel: TaskbarPanel
    private var token: NSObjectProtocol?

    init(model: TaskbarModel) {
        panel = TaskbarPanel(content: TaskbarView().environment(model))
        token = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.place() }
        }
        track()
    }

    /// Follows the Size and Appearance settings.
    private func track() {
        withObservationTracking {
            _ = TaskbarSettings.shared.scale
            _ = TaskbarSettings.shared.appearance
        } onChange: { [weak self] in
            Task { @MainActor in
                self?.place()
                self?.track()
            }
        }
    }

    func show() {
        place()
        panel.orderFrontRegardless()
    }

    private func place() {
        panel.appearance = TaskbarSettings.shared.appearance.nsAppearance
        guard let screen = NSScreen.screens.first else { return }
        var frame = screen.frame
        frame.size.height = Win11.barHeight
        // Snapshots use a short strip, so the app icons are readable in the PNG.
        if Snapshot.requested {
            frame.size.width = min(frame.width, Snapshot.barWidth)
            frame.origin.x = screen.frame.midX - frame.width / 2
        }
        panel.setFrame(frame, display: true)
    }
}
