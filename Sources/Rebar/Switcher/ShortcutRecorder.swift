import AppKit
import RebarKit
import SwiftUI

/// Native macOS shortcut recorder for the window switcher.
///
/// While recording, routes key presses through `SwitcherTap` when available so
/// even Command-Tab can be captured cleanly without macOS intercepting it, with
/// a local `NSEvent` monitor fallback when Accessibility is off or in tests.
struct ShortcutRecorder: View {
    @Binding var shortcut: SwitcherShortcut
    @Binding var validationError: String?
    var tap: SwitcherTap?
    @State private var recording = false
    @State private var localMonitor: Any?

    private var label: String {
        recording ? "Press shortcut…" : KeyLabels.display(shortcut)
    }

    var body: some View {
        HStack(spacing: Space.sm) {
            Button {
                if recording { stopRecording() } else { startRecording() }
            } label: {
                HStack(spacing: Space.xs) {
                    Text(label)
                        .monospacedDigit()
                        .foregroundStyle(recording ? Color.accentColor : Color.primary)
                    if recording {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.horizontal, Space.sm)
                .padding(.vertical, Space.xs)
                .frame(minWidth: 120)
                .background(
                    RoundedRectangle(cornerRadius: Space.xs)
                        .fill(recording ? Color.accentColor.opacity(0.12) : Color.primary.opacity(0.06))
                )
                .overlay {
                    RoundedRectangle(cornerRadius: Space.xs)
                        .strokeBorder(recording ? Color.accentColor : Color.primary.opacity(0.18), lineWidth: 1)
                }
            }
            .buttonStyle(.plain)
            .help("Record the modifier and key that open the window switcher")
            .accessibilityLabel("Shortcut")
            .accessibilityValue(recording ? "Press shortcut" : KeyLabels.spoken(shortcut))

            if shortcut != .defaultShortcut {
                Button("Reset") {
                    stopRecording()
                    validationError = nil
                    shortcut = .defaultShortcut
                }
                .help("Restore Option-Tab")
            }
        }
        .onDisappear { stopRecording() }
    }

    private func startRecording() {
        validationError = nil
        recording = true
        if let tap, tap.isRunning || AXIsProcessTrusted() {
            tap.beginRecording { keyCode, modifiers, hasShift in
                handleRecorded(keyCode: keyCode, modifiers: modifiers, hasShift: hasShift)
            }
            return
        }
        // Fallback when Accessibility is not allowed yet or during test runs.
        localMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            let mods = SwitcherTap.modifiers(from: event.modifierFlags)
            let hasShift = event.modifierFlags.contains(.shift)
            handleRecorded(keyCode: event.keyCode, modifiers: mods, hasShift: hasShift)
            return nil
        }
    }

    private func stopRecording() {
        guard recording else { return }
        recording = false
        tap?.endRecording()
        if let localMonitor {
            NSEvent.removeMonitor(localMonitor)
            self.localMonitor = nil
        }
    }

    private func handleRecorded(keyCode: UInt16, modifiers: SwitcherModifier, hasShift: Bool) {
        // Escape with no modifiers cancels recording without error.
        if keyCode == SwitcherShortcut.escapeKeyCode && modifiers.isEmpty && !hasShift {
            validationError = nil
            stopRecording()
            return
        }
        switch SwitcherShortcut.validate(keyCode: keyCode, modifiers: modifiers, hasShift: hasShift) {
        case .success(let valid):
            shortcut = valid
            validationError = nil
            stopRecording()
        case .failure(let error):
            validationError = error.message
        }
    }
}
