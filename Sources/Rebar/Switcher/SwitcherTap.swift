import AppKit
import ApplicationServices
import RebarKit

/// Dedicated keyboard `CGEventTap` for the window switcher.
///
/// Runs only when `switcherEnabled` is true and Accessibility is allowed, and
/// tears itself down completely when disabled. While Settings is recording a
/// new shortcut, intercepts the next key press so even Command-Tab can be
/// recorded without macOS's built-in switcher stealing it.
final class SwitcherTap {
    typealias RecordHandler = (_ keyCode: UInt16, _ modifiers: SwitcherModifier, _ hasShift: Bool) -> Void

    private let switcher: SwitcherModel
    private var tap: CFMachPort?
    private var source: CFRunLoopSource?
    private var swallowedTriggerKey: UInt16?
    private var recordHandler: RecordHandler?
    private var tracking = false

    /// True while the global keyboard event tap is actively installed.
    var isRunning: Bool { tap != nil }

    init(switcher: SwitcherModel) {
        self.switcher = switcher
    }

    isolated deinit {
        stop()
    }

    /// Starts observing settings and installs the tap if enabled and allowed.
    func start() {
        sync()
        if !tracking {
            tracking = true
            trackSettings()
        }
    }

    /// Re-evaluates whether the keyboard event tap should be installed.
    func sync() {
        guard !Store.isOverridden else { return }
        let wantsTap = (TaskbarSettings.shared.switcherEnabled || recordHandler != nil) && AXIsProcessTrusted()
        if wantsTap {
            install()
        } else {
            switcher.cancel()
            stop()
        }
    }

    /// Temporarily routes the next keyDown straight to `ShortcutRecorder` (capturing even ⌘Tab).
    func beginRecording(_ handler: @escaping RecordHandler) {
        switcher.cancel()
        recordHandler = handler
        sync()
    }

    func endRecording() {
        recordHandler = nil
        sync()
    }

    private func trackSettings() {
        withObservationTracking {
            _ = TaskbarSettings.shared.switcherEnabled
            _ = TaskbarSettings.shared.switcherShortcut
        } onChange: { [weak self] in
            Task { @MainActor in
                self?.sync()
                self?.trackSettings()
            }
        }
    }

    private func install() {
        guard tap == nil else { return }
        let mask = (1 << CGEventType.keyDown.rawValue)
            | (1 << CGEventType.keyUp.rawValue)
            | (1 << CGEventType.flagsChanged.rawValue)
        let info = Unmanaged.passUnretained(self).toOpaque()
        guard let created = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap,
                                              options: .defaultTap, eventsOfInterest: CGEventMask(mask),
                                              callback: { _, type, event, userInfo in
            guard let userInfo else { return Unmanaged.passUnretained(event) }
            let controller = Unmanaged<SwitcherTap>.fromOpaque(userInfo).takeUnretainedValue()
            let swallow = MainActor.assumeIsolated { controller.handle(type: type, event: event) }
            return swallow ? nil : Unmanaged.passUnretained(event)
        }, userInfo: info) else { return }
        let runLoopSource = CFMachPortCreateRunLoopSource(nil, created, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), runLoopSource, .commonModes)
        CGEvent.tapEnable(tap: created, enable: true)
        tap = created
        source = runLoopSource
    }

    private func stop() {
        swallowedTriggerKey = nil
        if let tap { CGEvent.tapEnable(tap: tap, enable: false) }
        if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
        tap = nil
        source = nil
    }

    private func handle(type: CGEventType, event: CGEvent) -> Bool {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
            swallowedTriggerKey = nil
            switcher.cancel()
            return false
        }

        let flags = event.flags
        let coreModifiers = Self.modifiers(from: flags)
        let hasShift = flags.contains(.maskShift)

        // Shortcut recording intercepts the next keyDown cleanly (including ⌘Tab).
        if let recordHandler {
            switch type {
            case .keyDown:
                let keyCode = UInt16(event.getIntegerValueField(.keyboardEventKeycode))
                swallowedTriggerKey = keyCode
                recordHandler(keyCode, coreModifiers, hasShift)
                return true
            case .keyUp:
                let keyCode = UInt16(event.getIntegerValueField(.keyboardEventKeycode))
                if swallowedTriggerKey == keyCode {
                    swallowedTriggerKey = nil
                    return true
                }
                return false
            default:
                return false
            }
        }

        guard TaskbarSettings.shared.switcherEnabled else { return false }
        let shortcut = TaskbarSettings.shared.switcherShortcut

        switch type {
        case .keyDown:
            let keyCode = UInt16(event.getIntegerValueField(.keyboardEventKeycode))
            if keyCode == shortcut.keyCode && coreModifiers == shortcut.modifiers {
                swallowedTriggerKey = keyCode
                let pointer = Self.pointerInAccessibilityCoordinates()
                switcher.trigger(reverse: hasShift, pointer: pointer)
                return true
            }
            guard switcher.isActive else { return false }
            switch keyCode {
            case SwitcherShortcut.escapeKeyCode:
                switcher.cancel()
                return true
            case 36, 76, 49: // Return, Enter, Space
                switcher.commit()
                return true
            case 123:
                switcher.move(.left)
                return true
            case 124:
                switcher.move(.right)
                return true
            case 125:
                switcher.move(.down)
                return true
            case 126:
                switcher.move(.up)
                return true
            default:
                return false
            }

        case .keyUp:
            let keyCode = UInt16(event.getIntegerValueField(.keyboardEventKeycode))
            if swallowedTriggerKey == keyCode {
                swallowedTriggerKey = nil
                return true
            }
            return false

        case .flagsChanged:
            if switcher.isActive, coreModifiers.intersection(shortcut.modifiers) != shortcut.modifiers {
                switcher.commit()
            }
            return false

        default:
            return false
        }
    }

    static func modifiers(from flags: CGEventFlags) -> SwitcherModifier {
        var result: SwitcherModifier = []
        if flags.contains(.maskCommand) { result.insert(.command) }
        if flags.contains(.maskAlternate) { result.insert(.option) }
        if flags.contains(.maskControl) { result.insert(.control) }
        return result
    }

    static func modifiers(from flags: NSEvent.ModifierFlags) -> SwitcherModifier {
        var result: SwitcherModifier = []
        if flags.contains(.command) { result.insert(.command) }
        if flags.contains(.option) { result.insert(.option) }
        if flags.contains(.control) { result.insert(.control) }
        return result
    }

    /// Converts AppKit's bottom-left pointer to Accessibility top-left coordinates.
    private static func pointerInAccessibilityCoordinates() -> CGPoint? {
        guard let main = NSScreen.screens.first else { return nil }
        let p = NSEvent.mouseLocation
        return CGPoint(x: p.x, y: main.frame.height - p.y)
    }
}
