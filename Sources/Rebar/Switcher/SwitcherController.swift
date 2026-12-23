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
    /// What the cards were last made from, by `warmUp` or an open. Nil until then.
    private var shown: (windows: [WindowInfo], layout: SwitcherLayout.Spec)?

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
        host = NSHostingView(rootView: content([], emptyLayout))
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

    /// Making a card costs about 3 ms, so the cards stay in the panel after it
    /// hides, and the next open only changes what is on them.
    ///
    /// Hidden cards show `still` pictures: following the live ones would draw
    /// every card again each time the thumbnail picker refreshes.
    private func content(_ windows: [WindowInfo], _ layout: SwitcherLayout.Spec, still: [UInt32: CGImage]? = nil) -> AnyView {
        AnyView(SwitcherView(switcher: switcher, windows: windows, layout: layout, still: still)
            .environment(model).environment(thumbnails))
    }

    /// Takes the panel off the screen and stops its cards following the live pictures.
    private func putAway() {
        panel.orderOut(nil)
        guard let shown else { return }
        let ids = Set(shown.windows.map(\.id))
        host.rootView = content(shown.windows, shown.layout, still: thumbnails.images.filter { ids.contains($0.key) })
    }

    /// Makes the cards of the windows open now, away from every display, so the
    /// first open stays fast. Right after launch it waits for the first windows.
    func warmUp() {
        let windows = withObservationTracking {
            model.switcherWindows
        } onChange: { [weak self] in
            Task { @MainActor in
                guard let self, self.shown == nil else { return }
                self.warmUp()
            }
        }
        guard !windows.isEmpty, shown == nil, !switcher.isOpen else { return }
        let layout = layout(count: windows.count, in: usableArea(on: model.mainDisplay).size)
        shown = (windows, layout)
        host.rootView = content(windows, layout)
        let away = NSScreen.screens.map(\.frame.minX).min() ?? 0
        panel.setFrame(CGRect(origin: CGPoint(x: away - layout.panelSize.width * 2, y: 0), size: layout.panelSize), display: false)
        panel.alphaValue = 0
        panel.orderFrontRegardless()
        DispatchQueue.main.asyncAfter(deadline: .now() + Win11.switcherFade) { [weak self] in
            guard let self, !self.switcher.isOpen else { return }
            self.putAway()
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
        let layout = layout(count: switcher.windows.count, in: usable.size)
        switcher.columns = layout.columns
        shown = (switcher.windows, layout)
        host.rootView = content(switcher.windows, layout)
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

    private func layout(count: Int, in size: CGSize) -> SwitcherLayout.Spec {
        let metrics = SwitcherLayout.Metrics(
            pad: Win11.switcherPad,
            gap: Win11.switcherGap,
            idealCardWidth: Win11.switcherCardWidth,
            minCardWidth: Win11.switcherCardMinWidth,
            cardHeight: Win11.switcherCardHeight,
            maxWidthFraction: Win11.switcherMaxWidthFraction,
            maxHeightFraction: Win11.switcherMaxHeightFraction
        )
        return SwitcherLayout.compute(count: count, usableSize: size, metrics: metrics)
    }

    private func hide() {
        thumbnails.stop()
        guard panel.isVisible, !hiding else { return }
        if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion || Store.isOverridden {
            putAway()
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
                self.putAway()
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
