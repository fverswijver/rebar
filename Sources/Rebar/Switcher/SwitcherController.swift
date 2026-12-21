import AppKit
import SwiftUI
import RebarKit

/// Shows the Windows 11-style window switcher panel centered on the chosen
/// display, keeps its thumbnails fresh while open, and closes on outside click.
final class SwitcherController {
    let panel: OverlayPanel
    let switcher: SwitcherModel
    private let model: TaskbarModel
    private let thumbnails: Thumbnails
    private let barFrame: (UInt32) -> CGRect
    private var host: NSHostingView<AnyView>!
    private var clickMonitors: [Any] = []
    private var hiding = false

    init(switcher: SwitcherModel, model: TaskbarModel, thumbnails: Thumbnails,
         barFrame: @escaping (UInt32) -> CGRect) {
        self.switcher = switcher
        self.model = model
        self.thumbnails = thumbnails
        self.barFrame = barFrame
        // Floats above taskbar, thumbnail picker, menus, and full-screen windows without stealing focus.
        let level = NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + 3)
        panel = OverlayPanel(level: level, shadow: true)
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
        panel.setAccessibilityTitle("Window switcher")
        if Store.isOverridden { panel.ignoresMouseEvents = true }

        let emptyLayout = SwitcherLayout.compute(count: 0, usableSize: CGSize(width: 1440, height: 900))
        host = NSHostingView(rootView: AnyView(SwitcherView(switcher: switcher, layout: emptyLayout)
            .environment(model).environment(thumbnails)))
        host.sizingOptions = []
        panel.contentView = host

        switcher.onPrepareThumbnails = { [weak self] windows in
            self?.thumbnails.prepare(windows, delay: .zero, maxHeight: Win11.switcherThumbHeight * 2)
        }
        track()
    }

    isolated deinit {
        setClickTracking(false)
    }

    /// Pre-warms the panel once off-screen after launch so the first open stays fast.
    func warmUp() {
        let sample = SwitcherLayout.compute(count: 1, usableSize: CGSize(width: 1440, height: 900))
        host.rootView = AnyView(SwitcherView(switcher: switcher, layout: sample)
            .environment(model).environment(thumbnails))
        panel.setFrame(CGRect(origin: .zero, size: sample.panelSize), display: false)
        panel.alphaValue = 0
        panel.orderFrontRegardless()
        DispatchQueue.main.asyncAfter(deadline: .now() + Win11.switcherFade) { [weak self] in
            guard let self, !self.switcher.isOpen else { return }
            self.panel.orderOut(nil)
            self.panel.alphaValue = 1
        }
    }

    private func track() {
        withObservationTracking {
            _ = switcher.phase
            _ = switcher.windows
            _ = switcher.display
            _ = TaskbarSettings.shared.switcherThumbnailScale
        } onChange: { [weak self] in
            Task { @MainActor in
                self?.update()
                self?.track()
            }
        }
    }

    private func update() {
        thumbnails.keep(only: model.windowIDs)
        guard switcher.isOpen, !switcher.windows.isEmpty else {
            setClickTracking(false)
            hide()
            return
        }
        let usable = usableArea(on: switcher.display)
        let metrics = SwitcherLayout.Metrics(
            pad: Win11.switcherPad,
            gap: Win11.switcherGap,
            idealCardWidth: Win11.switcherCardWidth,
            minCardWidth: Win11.switcherCardMinWidth,
            cardHeight: Win11.switcherCardHeight,
            maxWidthFraction: Win11.switcherMaxWidthFraction,
            maxHeightFraction: Win11.switcherMaxHeightFraction
        )
        let layout = SwitcherLayout.compute(count: switcher.windows.count, usableSize: usable.size, metrics: metrics)
        switcher.columns = layout.columns

        host.rootView = AnyView(SwitcherView(switcher: switcher, layout: layout)
            .environment(model).environment(thumbnails))
        let frame = SwitcherLayout.frame(size: layout.panelSize, in: usable)
        panel.setFrame(frame, display: true)
        panel.appearance = TaskbarSettings.shared.appearance.nsAppearance
        thumbnails.show(switcher.windows, maxHeight: Win11.switcherThumbHeight * 2)
        setClickTracking(true)
        hiding = false

        let still = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion || Store.isOverridden
        if still || (panel.isVisible && panel.alphaValue > 0.99) {
            panel.alphaValue = 1
            panel.orderFrontRegardless()
            return
        }
        panel.alphaValue = 0
        panel.orderFrontRegardless()
        NSAnimationContext.runAnimationGroup { context in
            context.duration = Win11.switcherFade
            context.timingFunction = CAMediaTimingFunction(name: .easeOut)
            panel.animator().alphaValue = 1
        }
    }

    private func hide() {
        thumbnails.stop()
        guard panel.isVisible, !hiding else { return }
        if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion || Store.isOverridden {
            panel.orderOut(nil)
            return
        }
        hiding = true
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = Win11.switcherFade
            panel.animator().alphaValue = 0
        }, completionHandler: { [weak self] in
            MainActor.assumeIsolated {
                guard let self, self.hiding else { return }
                self.hiding = false
                self.panel.orderOut(nil)
            }
        })
    }

    /// Computes the AppKit bottom-left usable rect of `display` (clear of menu bar and taskbar).
    private func usableArea(on displayID: UInt32) -> CGRect {
        if let screen = NSScreen.screens.first(where: {
            ($0.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value == displayID
        }) {
            let bar = barFrame(displayID)
            let bottom = model.covered.contains(displayID) ? screen.frame.minY : max(screen.frame.minY, bar.maxY)
            let top = screen.visibleFrame.maxY
            return CGRect(x: screen.frame.minX, y: bottom, width: screen.frame.width, height: max(0, top - bottom))
        }
        // Fallback for test runs with sample displays (`SeedData.displays`).
        if let sample = model.displays.first(where: { $0.id == displayID }),
           let main = model.displays.first(where: \.isMain) {
            let y = main.frame.height - sample.frame.maxY
            return CGRect(x: sample.frame.minX, y: y + Win11.barHeight,
                          width: sample.frame.width, height: max(0, sample.frame.height - Win11.barHeight))
        }
        return NSScreen.main?.visibleFrame ?? CGRect(x: 0, y: 0, width: 1440, height: 820)
    }

    /// Cancels the switcher if the user clicks outside the panel while it is open.
    private func setClickTracking(_ active: Bool) {
        guard !Store.isOverridden else { return }
        if active {
            guard clickMonitors.isEmpty else { return }
            if let global = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown], handler: { [weak self] _ in
                MainActor.assumeIsolated { self?.switcher.cancel() }
            }) { clickMonitors.append(global) }
            if let local = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown], handler: { [weak self] event in
                if let self, self.switcher.isOpen, event.window !== self.panel {
                    self.switcher.cancel()
                }
                return event
            }) { clickMonitors.append(local) }
        } else if !clickMonitors.isEmpty {
            for monitor in clickMonitors { NSEvent.removeMonitor(monitor) }
            clickMonitors.removeAll()
        }
    }
}
