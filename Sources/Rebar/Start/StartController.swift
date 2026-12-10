import AppKit
import SwiftUI

/// Shows Start above the taskbar it was opened from, and closes it on
/// Escape, a click elsewhere, or when another flyout opens.
final class StartController {
    let panel = OverlayPanel(level: NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + 1), shadow: true)
    let start: StartModel
    private let model: TaskbarModel
    private let widgets: WidgetStore
    private let barFrame: (UInt32) -> CGRect
    private var monitors: [Any] = []
    private var hiding = false

    init(start: StartModel, model: TaskbarModel, widgets: WidgetStore, barFrame: @escaping (UInt32) -> CGRect) {
        self.start = start
        self.model = model
        self.widgets = widgets
        self.barFrame = barFrame
        panel.setAccessibilityTitle("Start")
        // Built once, ahead of time: the first click on the Start button only has to show it.
        let host = NSHostingView(rootView: StartView().environment(start).environment(model))
        host.sizingOptions = []
        panel.contentView = host
        start.willOpen = { [weak self] in
            self?.model.picker.close()
            self?.widgets.close()
        }
        start.openApp = { [weak self] id in self?.model.bringForward(id) }
        track()
        trackOthers()
        // Test runs must not react to the real mouse and keyboard of whoever is using the Mac.
        guard !Store.isOverridden else {
            panel.ignoresMouseEvents = true
            return
        }
        if let outside = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown], handler: { [weak self] _ in
            MainActor.assumeIsolated {
                self?.start.wasOpenAtMouseDown = false
                self?.start.close()
            }
        }) { monitors.append(outside) }
        if let escape = NSEvent.addGlobalMonitorForEvents(matching: .keyDown, handler: { [weak self] event in
            let code = event.keyCode
            MainActor.assumeIsolated { if code == 53 { self?.start.close() } }
        }) { monitors.append(escape) }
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

    /// The thumbnail picker, a widget popup, and Start never show together,
    /// and Start goes with its button.
    private func trackOthers() {
        withObservationTracking {
            _ = model.picker.open
            _ = widgets.popup
            _ = TaskbarSettings.shared.showStartButton
        } onChange: { [weak self] in
            Task { @MainActor in
                guard let self else { return }
                if self.model.picker.open != nil || self.widgets.popup != nil || !TaskbarSettings.shared.showStartButton {
                    self.start.close()
                }
                self.trackOthers()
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
        hiding = false
        if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion || Store.isOverridden {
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
        guard panel.isVisible, !hiding else { return }
        if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion || Store.isOverridden {
            panel.orderOut(nil)
            return
        }
        hiding = true
        let frame = panel.frame.offsetBy(dx: 0, dy: -Win11.startRise)
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = Win11.startOut
            context.timingFunction = CAMediaTimingFunction(name: .easeIn)
            panel.animator().setFrame(frame, display: true)
            panel.animator().alphaValue = 0
        }, completionHandler: { [weak self] in
            MainActor.assumeIsolated {
                // Reopened while closing: leave it up.
                guard let self, self.hiding else { return }
                self.hiding = false
                self.panel.orderOut(nil)
            }
        })
    }
}
