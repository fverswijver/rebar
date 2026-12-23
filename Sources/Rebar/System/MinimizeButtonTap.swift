import AppKit
import RebarKit

/// Takes clicks on the front window's yellow minimize button when another
/// window of the same process sits behind a different app, so Rebar can
/// deactivate the minimizing app *before* `miniaturize:` starts. Every other
/// click passes through. Needs only Accessibility (already required by Rebar).
final class MinimizeButtonTap {
    struct Target {
        let window: WindowInfo
        let buttonFrame: CGRect
    }

    /// The button to watch, or nil while macOS handles a minimize well by itself.
    var target: Target?
    /// The button the mouse went down on.
    private var pressed: Target?
    private var tap: CFMachPort?
    private var source: CFRunLoopSource?
    private let isFront: (UInt32) -> Bool
    private let clicked: (WindowInfo) -> Void

    /// `isFront` says whether a window is still the front one; `clicked` gets
    /// the window whose yellow button was clicked, which then stays open
    /// until Rebar minimizes it.
    init(isFront: @escaping (UInt32) -> Bool, clicked: @escaping (WindowInfo) -> Void) {
        self.isFront = isFront
        self.clicked = clicked
    }

    isolated deinit {
        if let tap { CGEvent.tapEnable(tap: tap, enable: false) }
        if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
    }

    /// Starts watching, once Accessibility is allowed. Never in test runs.
    func ensure() {
        guard tap == nil, !Store.isOverridden, AXIsProcessTrusted() else { return }
        let mask = (1 << CGEventType.leftMouseDown.rawValue) | (1 << CGEventType.leftMouseUp.rawValue)
        let info = Unmanaged.passUnretained(self).toOpaque()
        guard let made = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap,
                                           options: .defaultTap, eventsOfInterest: CGEventMask(mask),
                                           callback: { _, type, event, userInfo in
            guard let userInfo else { return Unmanaged.passUnretained(event) }
            let button = Unmanaged<MinimizeButtonTap>.fromOpaque(userInfo).takeUnretainedValue()
            let swallow = MainActor.assumeIsolated { button.handle(type: type, event: event) }
            return swallow ? nil : Unmanaged.passUnretained(event)
        }, userInfo: info) else { return }
        let loop = CFMachPortCreateRunLoopSource(nil, made, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), loop, .commonModes)
        CGEvent.tapEnable(tap: made, enable: true)
        tap = made
        source = loop
    }

    /// Another app or Space came forward between mouse down and mouse up.
    func forgetPress() {
        pressed = nil
    }

    /// True when the click is Rebar's to handle.
    private func handle(type: CGEventType, event: CGEvent) -> Bool {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
            pressed = nil
            return false
        }
        switch type {
        case .leftMouseDown:
            guard let target, isFront(target.window.id),
                  NSWorkspace.shared.frontmostApplication?.processIdentifier == target.window.pid,
                  !Self.isOverOwnWindow(NSEvent.mouseLocation),
                  Minimize.hitsButton(target.buttonFrame, at: event.location) else {
                pressed = nil
                return false
            }
            pressed = target
            return true
        case .leftMouseUp:
            guard let target = pressed else { return false }
            pressed = nil
            if isFront(target.window.id), Minimize.hitsButton(target.buttonFrame, at: event.location) {
                let window = target.window
                Task { @MainActor [clicked] in clicked(window) }
            }
            return true
        default:
            return false
        }
    }

    private static func isOverOwnWindow(_ point: CGPoint) -> Bool {
        NSApp.windows.contains { $0.isVisible && $0.frame.contains(point) }
    }
}
