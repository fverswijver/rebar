import AppKit

/// A borderless panel that floats above the taskbar and never takes focus.
/// The thumbnail picker, Peek, Start, widget popups, and the window switcher
/// use it. Each opens in its own way; closing is the same for all.
final class OverlayPanel: NSPanel {
    /// True while the panel fades out.
    private var leaving = false
    private var monitors: [Any] = []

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

    /// Panels appear and leave at once: Reduce motion is on, or this is a test run.
    static var isStill: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion || Store.isOverridden }

    /// Fades out, moving down by `sinking`, then leaves the screen and runs
    /// `gone`. Does neither when `cancelDismiss()` came first.
    func dismiss(over duration: TimeInterval, sinking: CGFloat = 0, timing: CAMediaTimingFunctionName? = nil,
                 then gone: @escaping @MainActor @Sendable () -> Void = {}) {
        guard isVisible, !leaving else { return }
        if Self.isStill {
            orderOut(nil)
            gone()
            return
        }
        leaving = true
        let end = frame.offsetBy(dx: 0, dy: -sinking)
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = duration
            if let timing { context.timingFunction = CAMediaTimingFunction(name: timing) }
            if sinking != 0 { animator().setFrame(end, display: true) }
            animator().alphaValue = 0
        }, completionHandler: { [weak self] in
            MainActor.assumeIsolated {
                // Opened again while fading: leave it up.
                guard let self, self.leaving else { return }
                self.leaving = false
                self.orderOut(nil)
                gone()
            }
        })
    }

    /// Calls `onOutsideClick` for a click in another app and `onEscape` for
    /// the Escape key, open or not, for as long as Rebar runs. In a test run
    /// the panel ignores the mouse instead: it must not react to the real
    /// mouse and keyboard of whoever is using the Mac.
    func closes(onOutsideClick: @escaping () -> Void, onEscape: @escaping () -> Void) {
        guard !Store.isOverridden else {
            ignoresMouseEvents = true
            return
        }
        if let click = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown], handler: { _ in
            MainActor.assumeIsolated { onOutsideClick() }
        }) { monitors.append(click) }
        if let escape = NSEvent.addGlobalMonitorForEvents(matching: .keyDown, handler: { event in
            let code = event.keyCode
            MainActor.assumeIsolated { if code == 53 { onEscape() } }
        }) { monitors.append(escape) }
    }

    /// The panel opens again: a fade out still running no longer takes it away.
    func cancelDismiss() {
        leaving = false
    }
}
