import AppKit
import ApplicationServices
import SwiftUI

/// What WindifyBar may do on this Mac. macOS never calls back when a
/// permission changes, so this checks on a timer: often while one is
/// missing, rarely once everything is allowed.
@Observable
final class Permissions {
    private(set) var accessibility: Bool
    @ObservationIgnored var onChange: () -> Void = {}
    /// Snapshots show both states without touching System Settings.
    @ObservationIgnored var override: Bool? { didSet { check() } }
    @ObservationIgnored private var watcher: Task<Void, Never>?

    init() {
        accessibility = AXIsProcessTrusted()
    }

    var allAllowed: Bool { accessibility }

    func startWatching() {
        watcher = Task { [weak self] in
            while !Task.isCancelled {
                let allowed = self?.accessibility ?? true
                try? await Task.sleep(for: .seconds(allowed ? 20 : 1.5), tolerance: .seconds(allowed ? 5 : 0.3))
                self?.check()
            }
        }
    }

    func check() {
        let now = override ?? AXIsProcessTrusted()
        guard now != accessibility else { return }
        accessibility = now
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

/// The Permissions window: one row per permission, with its state and the
/// button that opens the right pane of System Settings.
struct PermissionsView: View {
    @Environment(Permissions.self) private var permissions

    var body: some View {
        Form {
            Section {
                LabeledContent {
                    if permissions.accessibility {
                        Label("Allowed", systemImage: "checkmark.circle.fill")
                            .foregroundStyle(.secondary)
                    } else {
                        Button("Open System Settings") { permissions.openAccessibilitySettings() }
                            .keyboardShortcut(.defaultAction)
                    }
                } label: {
                    Label {
                        Text("Accessibility")
                        Text(permissions.accessibility
                             ? "WindifyBar can show and switch your windows."
                             : "Not allowed. WindifyBar needs Accessibility to show and switch your windows.")
                    } icon: {
                        Image(systemName: "accessibility")
                    }
                }
                .accessibilityElement(children: .combine)
            } footer: {
                if !permissions.accessibility {
                    Text("In System Settings, turn on WindifyBar under Privacy & Security > Accessibility. This window updates by itself.")
                }
            }
        }
        .formStyle(.grouped)
        .frame(width: 520)
        .fixedSize(horizontal: false, vertical: true)
        .noInitialFocus()
    }
}

/// Shows the Permissions window, and closes it once everything is allowed.
final class PermissionsWindow {
    private let permissions: Permissions
    private(set) var window: NSWindow?

    init(permissions: Permissions) {
        self.permissions = permissions
    }

    func show() {
        if window == nil {
            let host = NSHostingController(rootView: PermissionsView().environment(permissions))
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
