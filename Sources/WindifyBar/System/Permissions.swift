import AppKit
import ApplicationServices
import SwiftUI

/// What WindifyBar may do on this Mac. macOS never calls back when a
/// permission changes, so this checks on a timer: often while one is
/// missing, rarely once everything is allowed.
@Observable
final class Permissions {
    private(set) var accessibility: Bool
    private(set) var screenRecording: Bool
    @ObservationIgnored var onChange: () -> Void = {}
    /// Snapshots show both states without touching System Settings.
    @ObservationIgnored var override: Bool? { didSet { check() } }
    @ObservationIgnored private var watcher: Task<Void, Never>?

    init() {
        accessibility = AXIsProcessTrusted()
        screenRecording = CGPreflightScreenCaptureAccess()
    }

    var allAllowed: Bool { accessibility && screenRecording }

    func startWatching() {
        watcher = Task { [weak self] in
            while !Task.isCancelled {
                let allowed = self?.allAllowed ?? true
                try? await Task.sleep(for: .seconds(allowed ? 20 : 1.5), tolerance: .seconds(allowed ? 5 : 0.3))
                self?.check()
            }
        }
    }

    func check() {
        let access = override ?? AXIsProcessTrusted()
        let recording = override ?? CGPreflightScreenCaptureAccess()
        guard access != accessibility || recording != screenRecording else { return }
        accessibility = access
        screenRecording = recording
        onChange()
    }

    /// Adds WindifyBar to the Accessibility list and opens that pane.
    func openAccessibilitySettings() {
        let options = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }
}

extension Permissions {
    /// Asks macOS for Screen Recording, which adds WindifyBar to the list, and opens that pane.
    func openScreenRecordingSettings() {
        CGRequestScreenCaptureAccess()
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") {
            NSWorkspace.shared.open(url)
        }
    }
}

/// The Permissions window: one row per permission, with its state and the
/// button that opens the right pane of System Settings.
struct PermissionsView: View {
    @Environment(Permissions.self) private var permissions
    /// Permissions that widgets need, each listed by its own widget.
    var widgets: WidgetStore?

    var body: some View {
        Form {
            Section {
                row("Accessibility", symbol: "accessibility", allowed: permissions.accessibility,
                    yes: "WindifyBar can show and switch your windows.",
                    no: "Not allowed. WindifyBar needs Accessibility to show and switch your windows.",
                    isDefault: true) { permissions.openAccessibilitySettings() }
                row("Screen Recording", symbol: "rectangle.dashed.badge.record", allowed: permissions.screenRecording,
                    yes: "Thumbnails show what is in each window.",
                    no: "Not allowed. Without it, thumbnails show the app's icon in place of the window.",
                    isDefault: permissions.accessibility) { permissions.openScreenRecordingSettings() }
                ForEach(widgets?.all.compactMap(\.permission) ?? [], id: \.title) { extra in
                    row(extra.title, symbol: extra.symbol, allowed: extra.allowed, yes: extra.yes, no: extra.no,
                        isDefault: false, button: extra.button, open: extra.ask)
                }
            } footer: {
                if !permissions.allAllowed {
                    Text("In System Settings, turn on WindifyBar under Privacy & Security. This window updates by itself; macOS may ask to reopen WindifyBar for Screen Recording.")
                }
            }
        }
        .formStyle(.grouped)
        .frame(width: 520)
        .fixedSize(horizontal: false, vertical: true)
        .noInitialFocus()
    }
}

extension PermissionsView {
    private func row(_ title: String, symbol: String, allowed: Bool, yes: String, no: String,
                     isDefault: Bool, button: String = "Open System Settings", open: @escaping () -> Void) -> some View {
        LabeledContent {
            if allowed {
                Label("Allowed", systemImage: "checkmark.circle.fill")
                    .foregroundStyle(.secondary)
            } else if isDefault {
                Button(button, action: open).keyboardShortcut(.defaultAction)
            } else {
                Button(button, action: open)
            }
        } label: {
            Label {
                Text(title)
                Text(allowed ? yes : no)
            } icon: {
                Image(systemName: symbol)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// Shows the Permissions window, and closes it once everything is allowed.
final class PermissionsWindow {
    private let permissions: Permissions
    private let widgets: WidgetStore
    private(set) var window: NSWindow?

    init(permissions: Permissions, widgets: WidgetStore) {
        self.permissions = permissions
        self.widgets = widgets
    }

    func show() {
        if window == nil {
            let host = NSHostingController(rootView: PermissionsView(widgets: widgets).environment(permissions))
            let window = NSWindow(contentViewController: host)
            window.title = "Permissions"
            window.styleMask = [.titled, .closable]
            window.isReleasedWhenClosed = false
            window.center()
            self.window = window
        }
        NSApp.activate()
        window?.makeKeyAndOrderFront(nil)
    }

    /// Called when a permission changes: a moment to show the checkmark, then close.
    func closeIfDone() {
        guard permissions.allAllowed, window?.isVisible == true else { return }
        Task {
            try? await Task.sleep(for: .seconds(1.2))
            if permissions.allAllowed { window?.close() }
        }
    }
}
