import Carbon.HIToolbox
import RebarKit

/// Translates virtual key codes to display labels using the Mac's current
/// keyboard layout (so European/ISO layouts show their real keycaps), falling
/// back to `SwitcherShortcut.fallbackKeyLabel(for:)`.
enum KeyLabels {
    /// Special keys whose names do not depend on keyboard layout.
    private static let fixed: Set<UInt16> = [
        36, 48, 49, 51, 53, 76, 115, 116, 117, 119, 121, 123, 124, 125, 126,
        64, 79, 80, 90, 96, 97, 98, 99, 100, 101, 103, 105, 106, 107, 109, 111, 113, 118, 120, 122,
    ]

    static func label(for keyCode: UInt16) -> String {
        if fixed.contains(keyCode) { return SwitcherShortcut.fallbackKeyLabel(for: keyCode) }
        if let translated = translate(keyCode), !translated.isEmpty {
            return translated.uppercased()
        }
        return SwitcherShortcut.fallbackKeyLabel(for: keyCode)
    }

    static func display(_ shortcut: SwitcherShortcut) -> String {
        shortcut.displayString(keyLabel: label(for:))
    }

    static func spoken(_ shortcut: SwitcherShortcut) -> String {
        shortcut.spokenString(keyLabel: label(for:))
    }

    private static func translate(_ keyCode: UInt16) -> String? {
        guard let source = TISCopyCurrentKeyboardLayoutInputSource()?.takeRetainedValue(),
              let raw = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData) else { return nil }
        let data = Unmanaged<CFData>.fromOpaque(raw).takeUnretainedValue() as Data
        return data.withUnsafeBytes { bytes -> String? in
            guard let ptr = bytes.baseAddress?.assumingMemoryBound(to: UCKeyboardLayout.self) else { return nil }
            var deadKeyState: UInt32 = 0
            var chars = [UniChar](repeating: 0, count: 4)
            var length = 0
            let status = UCKeyTranslate(ptr, keyCode, UInt16(kUCKeyActionDown), 0,
                                        UInt32(LMGetKbdType()), OptionBits(kUCKeyTranslateNoDeadKeysBit),
                                        &deadKeyState, chars.count, &length, &chars)
            guard status == noErr, length > 0 else { return nil }
            let text = String(utf16CodeUnits: chars, count: length).trimmingCharacters(in: .whitespacesAndNewlines)
            return text.isEmpty ? nil : text
        }
    }
}
