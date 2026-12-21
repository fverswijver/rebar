import AppKit
import SwiftUI
import RebarKit

/// A borderless panel that floats above the taskbar and never takes focus.
final class OverlayPanel: NSPanel {
    init(level: NSWindow.Level, shadow: Bool) {
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        isFloatingPanel = true
        self.level = level
        hidesOnDeactivate = false
        collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        isOpaque = false
        backgroundColor = .clear
        hasShadow = shadow
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

/// Shows the thumbnail picker above its app icon, keeps its pictures fresh,
/// closes it on Escape or a click elsewhere, and runs Peek.
final class FlyoutController {
    let panel = OverlayPanel(level: NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + 1), shadow: true)
    private let peekPanel = OverlayPanel(level: NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue - 1), shadow: false)
    private let model: TaskbarModel
    let thumbnails: Thumbnails
    private let barFrame: (UInt32) -> CGRect
    private var monitors: [Any] = []
    /// Mouse-move monitors kept only while an unpinned picker is open (S-091).
    private var moveMonitors: [Any] = []
    private var peekTask: Task<Void, Never>?
    private var host: NSHostingView<AnyView>?
    private var shownIDSet: Set<UInt32> = []
    private var shownCardWidth: CGFloat = 0
    private var shownThumbHeight: CGFloat = 0
    private var hiding = false

    init(model: TaskbarModel, thumbnails: Thumbnails = Thumbnails(), barFrame: @escaping (UInt32) -> CGRect) {
        self.model = model
        self.thumbnails = thumbnails
        self.barFrame = barFrame
        peekPanel.ignoresMouseEvents = true
        model.picker.willHover = { [weak self] windows in
            self?.thumbnails.prepare(windows, maxHeight: Win11.thumbHeight * 2)
        }
        track()
        trackPeek()
        // Test runs must not react to the real mouse and keyboard of whoever is using the Mac.
        guard !Store.isOverridden else {
            panel.ignoresMouseEvents = true
            return
        }
        panel.acceptsMouseMovedEvents = true
        model.picker.pointerLocation = { NSEvent.mouseLocation }
        // Clicks in other apps, and Escape, close the picker. Middle-clicks on the taskbar act.
        if let outside = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown], handler: { [weak self] _ in
            MainActor.assumeIsolated {
                if self?.model.picker.dragging == nil { self?.model.picker.close() }
            }
        }) { monitors.append(outside) }
        if let escape = NSEvent.addGlobalMonitorForEvents(matching: .keyDown, handler: { [weak self] event in
            let code = event.keyCode
            MainActor.assumeIsolated { if code == 53 { self?.model.picker.close() } }
        }) { monitors.append(escape) }
        if let middle = NSEvent.addLocalMonitorForEvents(matching: .otherMouseUp, handler: { [weak self] event in
            if event.buttonNumber == 2 { self?.model.middleClick() }
            return event
        }) { monitors.append(middle) }
    }

    private func track() {
        withObservationTracking {
            _ = model.picker.open
            _ = model.picker.windows
            _ = TaskbarSettings.shared.thumbnailScale
        } onChange: { [weak self] in
            Task { @MainActor in
                self?.update()
                self?.track()
            }
        }
    }

    private func update() {
        let windows = model.picker.windows
        thumbnails.keep(only: model.windowIDs)
        guard let flyout = model.picker.open, !windows.isEmpty else {
            model.picker.pickerFrame = nil
            setMoveTracking(false)
            hide()
            return
        }
        let bar = barFrame(flyout.display)
        let screen = NSScreen.screens.first { $0.frame.intersects(bar) }?.frame ?? bar
        let layout = FlyoutView.layout(count: windows.count, maxWidth: screen.width - 2 * Win11.flyoutGap)
        let x = min(max(bar.minX + flyout.anchor - layout.panelSize.width / 2, screen.minX + Win11.flyoutGap),
                    screen.maxX - Win11.flyoutGap - layout.panelSize.width)
        let frame = CGRect(x: x, y: bar.maxY + Win11.flyoutGap, width: layout.panelSize.width, height: layout.panelSize.height)
        model.picker.pickerFrame = frame
        setMoveTracking(!flyout.isPinned)
        let idSet = Set(windows.map(\.id))
        let sizeChanged = shownCardWidth != layout.cardWidth || shownThumbHeight != layout.thumbHeight
        if panel.contentView == nil || host == nil {
            let newHost = NSHostingView(rootView: AnyView(FlyoutView(cardWidth: layout.cardWidth, thumbHeight: layout.thumbHeight)
                .environment(model).environment(thumbnails)))
            newHost.sizingOptions = []
            host = newHost
            panel.contentView = newHost
            shownCardWidth = layout.cardWidth
            shownThumbHeight = layout.thumbHeight
        } else if sizeChanged {
            shownCardWidth = layout.cardWidth
            shownThumbHeight = layout.thumbHeight
            host?.rootView = AnyView(FlyoutView(cardWidth: layout.cardWidth, thumbHeight: layout.thumbHeight)
                .environment(model).environment(thumbnails))
        }
        if idSet != shownIDSet || sizeChanged {
            shownIDSet = idSet
            thumbnails.show(windows, maxHeight: layout.thumbHeight * 2)
        }
        panel.appearance = TaskbarSettings.shared.appearance.nsAppearance
        hiding = false
        let still = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion || Store.isOverridden || TaskbarSettings.shared.isAdjusting
        if panel.isVisible && panel.alphaValue > 0 {
            // Already open: glide to the next app icon.
            if still {
                panel.setFrame(frame, display: true)
            } else {
                NSAnimationContext.runAnimationGroup({ context in
                    context.duration = Win11.flyoutIn
                    context.timingFunction = CAMediaTimingFunction(name: .easeOut)
                    panel.animator().setFrame(frame, display: true)
                    panel.animator().alphaValue = 1
                }, completionHandler: nil)
            }
            return
        }
        // Opening: fade in while rising into place.
        if still {
            panel.setFrame(frame, display: true)
            panel.alphaValue = 1
            panel.orderFrontRegardless()
            return
        }
        panel.setFrame(frame.offsetBy(dx: 0, dy: -Win11.flyoutRise), display: true)
        panel.alphaValue = 0
        panel.orderFrontRegardless()
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = Win11.flyoutIn
            context.timingFunction = CAMediaTimingFunction(name: .easeOut)
            panel.animator().setFrame(frame, display: true)
            panel.animator().alphaValue = 1
        }, completionHandler: nil)
    }

    /// Tracks pointer movement only while an unpinned thumbnail picker is open (S-091).
    private func setMoveTracking(_ active: Bool) {
        guard !Store.isOverridden else { return }
        if active {
            guard moveMonitors.isEmpty else { return }
            if let global = NSEvent.addGlobalMonitorForEvents(matching: .mouseMoved, handler: { [weak self] _ in
                MainActor.assumeIsolated { self?.model.picker.pointerMoved(to: NSEvent.mouseLocation) }
            }) { moveMonitors.append(global) }
            if let local = NSEvent.addLocalMonitorForEvents(matching: .mouseMoved, handler: { [weak self] event in
                self?.model.picker.pointerMoved(to: NSEvent.mouseLocation)
                return event
            }) { moveMonitors.append(local) }
        } else if !moveMonitors.isEmpty {
            for monitor in moveMonitors { NSEvent.removeMonitor(monitor) }
            moveMonitors.removeAll()
        }
    }

    /// Fades the picker out, then takes it off screen.
    private func hide() {
        thumbnails.stop()
        shownIDSet = []
        shownCardWidth = 0
        shownThumbHeight = 0
        guard panel.isVisible, !hiding else { return }
        if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion || Store.isOverridden {
            panel.orderOut(nil)
            panel.contentView = nil
            host = nil
            return
        }
        hiding = true
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = Win11.flyoutOut
            panel.animator().alphaValue = 0
        }, completionHandler: { [weak self] in
            MainActor.assumeIsolated {
                // Reopened while fading: leave it up.
                guard let self, self.hiding else { return }
                self.hiding = false
                self.panel.orderOut(nil)
                self.panel.contentView = nil
                self.host = nil
            }
        })
    }

    // MARK: - Peek

    private func trackPeek() {
        withObservationTracking {
            _ = model.picker.hoveredWindow
            _ = model.picker.dragging
        } onChange: { [weak self] in
            Task { @MainActor in
                self?.updatePeek()
                self?.trackPeek()
            }
        }
    }

    /// After a moment on a thumbnail, shows that window at full size where it
    /// really is and dims everything else. Nothing is focused or moved, so
    /// leaving the thumbnail puts everything back.
    private func updatePeek() {
        peekTask?.cancel()
        guard model.picker.dragging == nil,
              let id = model.picker.hoveredWindow, let window = model.picker.windows.first(where: { $0.id == id }),
              !window.isMinimized, !thumbnails.samples else {
            peekPanel.orderOut(nil)
            return
        }
        peekTask = Task { [weak self] in
            try? await Task.sleep(for: Win11.peekDelay)
            guard !Task.isCancelled, let image = await Thumbnails.fullSize(id) else { return }
            guard !Task.isCancelled, let self, self.model.picker.hoveredWindow == id,
                  let main = NSScreen.screens.first else { return }
            // Accessibility frames have a top-left origin on the main display.
            let frame = CGRect(x: window.frame.minX, y: main.frame.height - window.frame.maxY,
                               width: window.frame.width, height: window.frame.height)
            let screen = NSScreen.screens.first { $0.frame.intersects(frame) } ?? main
            let host = NSHostingView(rootView: PeekView(image: image, frame: frame.offsetBy(dx: -screen.frame.minX, dy: -screen.frame.minY), screen: screen.frame.size))
            host.sizingOptions = []
            self.peekPanel.contentView = host
            self.peekPanel.setFrame(screen.frame, display: true)
            self.peekPanel.alphaValue = 0
            self.peekPanel.orderFrontRegardless()
            if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
                self.peekPanel.alphaValue = 1
            } else {
                self.peekPanel.animator().alphaValue = 1
            }
        }
    }
}

/// The dimmed display with one window shown at full size.
struct PeekView: View {
    let image: CGImage
    /// The window's frame on its display, origin bottom left.
    let frame: CGRect
    let screen: CGSize

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color.black.opacity(Win11.peekDim)
            Image(decorative: image, scale: 1)
                .resizable()
                .frame(width: frame.width, height: frame.height)
                .shadow(radius: Win11.flyoutGap)
                .padding(.leading, frame.minX) // grid: ok the real window's position
                .padding(.top, screen.height - frame.maxY) // grid: ok the real window's position
        }
        .frame(width: screen.width, height: screen.height, alignment: .topLeading)
    }
}
