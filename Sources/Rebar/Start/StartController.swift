import AppKit
import SwiftUI

/// Shows Start above the taskbar it was opened from, and closes it on
/// Escape, a click elsewhere, or when another flyout opens.
final class StartController {
    let panel = OverlayPanel(level: NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + 1), shadow: true)
    let start: StartModel
    private let model: TaskbarModel
    private let barFrame: (UInt32) -> CGRect
    private var monitors: [Any] = []

    init(start: StartModel, model: TaskbarModel, barFrame: @escaping (UInt32) -> CGRect) {
        self.start = start
        self.model = model
        self.barFrame = barFrame
        panel.setAccessibilityTitle("Start")
        // Built once, ahead of time: the first click on the Start button only has to show it.
        let host = NSHostingView(rootView: StartView().environment(start).environment(model))
        host.sizingOptions = []
        panel.contentView = host
        start.openApp = { [weak self] id in self?.model.bringForward(id) }
        track()
        trackButton()
        panel.closes(onOutsideClick: { [weak self] in
            self?.start.wasOpenAtMouseDown = false
            self?.start.close()
        }, onEscape: { [weak self] in self?.start.close() })
        // Test runs must not react to the real mouse and keyboard of whoever is using the Mac.
        guard !Store.isOverridden else { return }
        if let inside = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown], handler: { [weak self] event in
            self?.mouseDown(in: event.window)
            return event
        }) { monitors.append(inside) }
    }

    /// A click in one of Rebar's own windows other than Start closes
    /// Start. The Start button then knows not to open it again.
    private func mouseDown(in window: NSWindow?) {
        guard window !== panel else { return }
        start.wasOpenAtMouseDown = start.isOpen
        start.close()
        // Only a click on the Start button uses the note; any other click must not leave it behind.
        Task { @MainActor [start] in
            try? await Task.sleep(for: .milliseconds(400))
            start.wasOpenAtMouseDown = false
        }
    }

    private func track() {
        withObservationTracking {
            _ = start.display
        } onChange: { [weak self] in
            Task { @MainActor in
                self?.update()
                self?.track()
            }
        }
    }

    /// Start goes with its button. (`Overlays` keeps it apart from the
    /// picker, menus, and popups.)
    private func trackButton() {
        withObservationTracking {
            _ = TaskbarSettings.shared.showStartButton
        } onChange: { [weak self] in
            Task { @MainActor in
                guard let self else { return }
                if !TaskbarSettings.shared.showStartButton {
                    self.start.close()
                }
                self.trackButton()
            }
        }
    }

    /// Start's frame: centered on its display, just above the taskbar.
    func frame(on display: UInt32) -> CGRect {
        let bar = barFrame(display)
        let screen = NSScreen.screens.first { $0.frame.intersects(bar) }
        let area = screen?.frame ?? bar
        let top = screen?.visibleFrame.maxY ?? bar.maxY + Win11.startHeight + 2 * Win11.flyoutGap
        let width = min(Win11.startWidth, area.width - 2 * Win11.flyoutGap)
        let height = min(Win11.startHeight, max(top - bar.maxY - 2 * Win11.flyoutGap, Win11.startFooter * 4))
        return CGRect(x: (area.midX - width / 2).rounded(), y: bar.maxY + Win11.flyoutGap, width: width, height: height)
    }

    private func update() {
        guard let display = start.display else { return hide() }
        let frame = frame(on: display)
        panel.appearance = TaskbarSettings.shared.appearance.nsAppearance
        panel.cancelDismiss()
        if OverlayPanel.isStill {
            panel.setFrame(frame, display: true)
            panel.alphaValue = 1
            panel.orderFrontRegardless()
            return
        }
        // Slides up from the taskbar while it fades in.
        if !panel.isVisible || panel.alphaValue == 0 {
            panel.setFrame(frame.offsetBy(dx: 0, dy: -Win11.startRise), display: true)
            panel.alphaValue = 0
        }
        panel.orderFrontRegardless()
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = Win11.startIn
            context.timingFunction = CAMediaTimingFunction(name: .easeOut)
            panel.animator().setFrame(frame, display: true)
            panel.animator().alphaValue = 1
        }, completionHandler: nil)
    }

    /// Slides back down and fades out, then leaves the screen.
    private func hide() {
        panel.dismiss(over: Win11.startOut, sinking: Win11.startRise, timing: .easeIn)
    }
}
