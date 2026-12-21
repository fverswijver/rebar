import CoreGraphics
import Foundation

/// Modifier keys that can be held to open the window switcher.
/// Shift is intentionally excluded so Shift + shortcut always steps backward.
public struct SwitcherModifier: OptionSet, Hashable, Codable, Sendable {
    public let rawValue: Int

    public init(rawValue: Int) {
        self.rawValue = rawValue
    }

    public static let command = SwitcherModifier(rawValue: 1 << 0)
    public static let option = SwitcherModifier(rawValue: 1 << 1)
    public static let control = SwitcherModifier(rawValue: 1 << 2)

    public static let all: SwitcherModifier = [.command, .option, .control]

    /// Standard macOS modifier symbol order: Control, Option, Command.
    public var symbols: String {
        var result = ""
        if contains(.control) { result += "⌃" }
        if contains(.option) { result += "⌥" }
        if contains(.command) { result += "⌘" }
        return result
    }

    /// Spoken names for VoiceOver, in standard macOS order.
    public var spokenNames: [String] {
        var names: [String] = []
        if contains(.control) { names.append("Control") }
        if contains(.option) { names.append("Option") }
        if contains(.command) { names.append("Command") }
        return names
    }
}

/// The global keyboard shortcut that opens the window switcher and cycles windows.
public struct SwitcherShortcut: Equatable, Hashable, Codable, Sendable {
    public var keyCode: UInt16
    public var modifiers: SwitcherModifier

    /// Option-Tab by default, so Rebar works immediately without hijacking macOS Command-Tab.
    public static let defaultShortcut = SwitcherShortcut(keyCode: 48, modifiers: .option)

    /// Virtual key code for Escape, which always cancels recording or closes the switcher.
    public static let escapeKeyCode: UInt16 = 53

    public init(keyCode: UInt16, modifiers: SwitcherModifier) {
        self.keyCode = keyCode
        self.modifiers = modifiers
    }

    public enum ValidationError: Error, Equatable, Sendable {
        case missingModifier
        case shiftNotAllowed
        case reservedKey

        public var message: String {
            switch self {
            case .missingModifier:
                "Include Command, Option, or Control with a key."
            case .shiftNotAllowed:
                "Shift always steps backward. Include Command, Option, or Control without Shift."
            case .reservedKey:
                "Escape cancels the window switcher and cannot be used as its key."
            }
        }
    }

    /// Validates a newly recorded shortcut.
    public static func validate(keyCode: UInt16, modifiers: SwitcherModifier, hasShift: Bool) -> Result<SwitcherShortcut, ValidationError> {
        if keyCode == escapeKeyCode { return .failure(.reservedKey) }
        if hasShift { return .failure(.shiftNotAllowed) }
        let core = modifiers.intersection(.all)
        guard !core.isEmpty else { return .failure(.missingModifier) }
        return .success(SwitcherShortcut(keyCode: keyCode, modifiers: core))
    }

    /// Human-readable shortcut string (e.g., "⌥ Tab" or "⌘ Tab").
    public func displayString(keyLabel: (UInt16) -> String = Self.fallbackKeyLabel) -> String {
        let key = keyLabel(keyCode)
        return modifiers.isEmpty ? key : "\(modifiers.symbols) \(key)"
    }

    /// VoiceOver-friendly description (e.g., "Option Tab").
    public func spokenString(keyLabel: (UInt16) -> String = Self.fallbackKeyLabel) -> String {
        (modifiers.spokenNames + [keyLabel(keyCode)]).joined(separator: " ")
    }

    /// US ANSI + named special key fallback for virtual key codes (Carbon kVK_*).
    public static func fallbackKeyLabel(for keyCode: UInt16) -> String {
        switch keyCode {
        case 48: "Tab"
        case 49: "Space"
        case 36: "Return"
        case 76: "Enter"
        case 51: "Delete"
        case 117: "Forward Delete"
        case 53: "Escape"
        case 123: "←"
        case 124: "→"
        case 125: "↓"
        case 126: "↑"
        case 115: "Home"
        case 119: "End"
        case 116: "Page Up"
        case 121: "Page Down"
        case 50: "`"
        case 10: "§"
        case 122: "F1"
        case 120: "F2"
        case 99: "F3"
        case 118: "F4"
        case 96: "F5"
        case 97: "F6"
        case 98: "F7"
        case 100: "F8"
        case 101: "F9"
        case 109: "F10"
        case 103: "F11"
        case 111: "F12"
        case 105: "F13"
        case 107: "F14"
        case 113: "F15"
        case 106: "F16"
        case 64: "F17"
        case 79: "F18"
        case 80: "F19"
        case 90: "F20"
        case 0: "A"
        case 11: "B"
        case 8: "C"
        case 2: "D"
        case 14: "E"
        case 3: "F"
        case 5: "G"
        case 4: "H"
        case 34: "I"
        case 38: "J"
        case 40: "K"
        case 37: "L"
        case 46: "M"
        case 45: "N"
        case 31: "O"
        case 35: "P"
        case 12: "Q"
        case 15: "R"
        case 1: "S"
        case 17: "T"
        case 32: "U"
        case 9: "V"
        case 13: "W"
        case 7: "X"
        case 16: "Y"
        case 6: "Z"
        case 29: "0"
        case 18: "1"
        case 19: "2"
        case 20: "3"
        case 21: "4"
        case 23: "5"
        case 22: "6"
        case 26: "7"
        case 28: "8"
        case 25: "9"
        case 27: "-"
        case 24: "="
        case 33: "["
        case 30: "]"
        case 42: "\\"
        case 41: ";"
        case 39: "'"
        case 43: ","
        case 47: "."
        case 44: "/"
        default: "Key \(keyCode)"
        }
    }
}

/// Which display the window switcher opens on.
public enum SwitcherDisplay: String, CaseIterable, Identifiable, Codable, Sendable {
    case pointer
    case activeWindow
    case main

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .pointer: "Display with pointer"
        case .activeWindow: "Display with active window"
        case .main: "Main display"
        }
    }

    /// Picks the display index for the window switcher, falling back to `mainIndex`.
    public static func pick(preference: SwitcherDisplay, displays: [CGRect], mainIndex: Int,
                            pointer: CGPoint?, activeWindowFrame: CGRect?) -> Int {
        guard !displays.isEmpty else { return 0 }
        let safeMain = displays.indices.contains(mainIndex) ? mainIndex : 0
        switch preference {
        case .main:
            return safeMain
        case .pointer:
            if let pointer, let index = displays.firstIndex(where: { $0.contains(pointer) }) {
                return index
            }
            return safeMain
        case .activeWindow:
            if let frame = activeWindowFrame, let index = Taskbar.owner(of: frame, displays: displays) {
                return index
            }
            return safeMain
        }
    }
}

/// Tracks most-recently-used window order across open and minimized windows.
///
/// WindowServer reports visible layer-0 windows front to back (`stackOrder`),
/// while minimized windows leave that list. This keeps both in MRU order and
/// allows immediate optimistic promotion on switch so rapid back-to-back taps
/// never wait for the next Accessibility scan.
public struct WindowHistory: Equatable, Sendable {
    /// Window IDs from most recently used to least recently used.
    public private(set) var order: [UInt32] = []
    /// Last frontmost visible window ID reported by the window server, so we
    /// only promote when the window server's front window genuinely changed.
    private var lastServerFront: UInt32?

    public init() {}

    /// Reconciles history with the latest scanned windows and WindowServer stack.
    public mutating func update(windows: [WindowInfo], stackOrder: [UInt32], activeBundleID: String?) {
        let valid = Set(windows.map(\.id))
        order.removeAll { !valid.contains($0) }

        let visibleStack = stackOrder.filter { valid.contains($0) }
        if order.isEmpty {
            // First scan: seed directly from the WindowServer's front-to-back stack,
            // then any remaining windows (minimized or hidden) in scan order.
            var seen = Set<UInt32>()
            for id in visibleStack where seen.insert(id).inserted { order.append(id) }
            for window in windows where seen.insert(window.id).inserted { order.append(window.id) }
            lastServerFront = visibleStack.first
            return
        }

        // Append newly opened windows in stack order (or scan order if minimized/hidden).
        var known = Set(order)
        let newlyVisible = visibleStack.filter { known.insert($0).inserted }
        if !newlyVisible.isEmpty {
            // New visible windows near the front join at the front; others at the end.
            let frontNew = newlyVisible.first == visibleStack.first ? [newlyVisible[0]] : []
            let restNew = frontNew.isEmpty ? newlyVisible : Array(newlyVisible.dropFirst())
            if !frontNew.isEmpty { order.insert(contentsOf: frontNew, at: 0) }
            order.append(contentsOf: restNew)
        }
        for window in windows where known.insert(window.id).inserted {
            order.append(window.id)
        }

        // If the WindowServer reports a new frontmost visible window, promote it.
        if let front = visibleStack.first, front != lastServerFront {
            lastServerFront = front
            promote(front)
        } else if let activeBundleID,
                  let frontOfActive = windows.first(where: { $0.bundleID == activeBundleID && !$0.isMinimized }),
                  visibleStack.isEmpty {
            // In test runs (no WindowServer stack), keep the active app's front window at index 0.
            if frontOfActive.id != lastServerFront {
                lastServerFront = frontOfActive.id
                promote(frontOfActive.id)
            }
        }
    }

    /// Optimistically moves `id` to the front of MRU history.
    public mutating func promote(_ id: UInt32) {
        order.removeAll { $0 == id }
        order.insert(id, at: 0)
    }

    /// Returns `windows` ordered for the switcher: open windows first in MRU order,
    /// followed by minimized windows in MRU order.
    public func ordered(_ windows: [WindowInfo]) -> [WindowInfo] {
        let byID = Dictionary(windows.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        var open: [WindowInfo] = []
        var minimized: [WindowInfo] = []
        var seen = Set<UInt32>()
        for id in order {
            guard let window = byID[id], seen.insert(id).inserted else { continue }
            if window.isMinimized { minimized.append(window) } else { open.append(window) }
        }
        for window in windows where seen.insert(window.id).inserted {
            if window.isMinimized { minimized.append(window) } else { open.append(window) }
        }
        return open + minimized
    }
}

/// Pure keyboard navigation rules for the window switcher grid.
public enum SwitcherNavigation {
    /// Initial selected index when a switcher session begins.
    public static func initialIndex(count: Int, hasActiveWindow: Bool, reverse: Bool) -> Int? {
        guard count > 0 else { return nil }
        if count == 1 { return 0 }
        if reverse { return count - 1 }
        return hasActiveWindow ? 1 : 0
    }

    /// Moves forward (`+1`) or backward (`-1`) with wrap-around.
    public static func step(from index: Int, by delta: Int, count: Int) -> Int {
        guard count > 0 else { return 0 }
        return ((index + delta) % count + count) % count
    }

    /// Moves up or down one row in a grid with `columns` per row.
    /// Wraps from the top row to the bottom row (and vice versa), clamping to the
    /// last valid item when landing in a shorter final row.
    public static func moveVertically(from index: Int, down: Bool, count: Int, columns: Int) -> Int {
        guard count > 1, columns > 0 else { return 0 }
        let safeIndex = min(max(index, 0), count - 1)
        let rowCount = (count + columns - 1) / columns
        guard rowCount > 1 else { return safeIndex }
        let row = safeIndex / columns
        let col = safeIndex % columns
        let nextRow = (row + (down ? 1 : -1) + rowCount) % rowCount
        return min(nextRow * columns + col, count - 1)
    }
}

/// Pure layout calculations for the Windows 11-style window switcher grid.
///
/// Card widths are rounded down to multiples of 8 pt so that with an 8 pt gap,
/// centering a shorter final row shifts it by a multiple of 4 pt (staying on
/// Rebar's 4 pt layout grid).
public enum SwitcherLayout {
    public static let scaleRange: ClosedRange<Double> = 0.75...2.0
    public static let defaultScale: Double = 1.0

    /// Scales the switcher's ideal card width, rounded to a multiple of 8 pt
    /// so centered rows stay on Rebar's 4 pt layout grid (S-100).
    public static func scaledCardWidth(_ base: CGFloat = 240, by scale: Double) -> CGFloat {
        let clamped = min(max(scale, scaleRange.lowerBound), scaleRange.upperBound)
        return ((base * clamped) / 8).rounded() * 8
    }

    /// Scales the switcher's thumbnail height, rounded to a multiple of 4 pt (S-100).
    public static func scaledThumbHeight(_ base: CGFloat = 144, by scale: Double) -> CGFloat {
        let clamped = min(max(scale, scaleRange.lowerBound), scaleRange.upperBound)
        return ((base * clamped) / 4).rounded() * 4
    }

    public struct Metrics: Equatable, Sendable {
        public var pad: CGFloat
        public var gap: CGFloat
        public var idealCardWidth: CGFloat
        public var minCardWidth: CGFloat
        public var cardHeight: CGFloat
        public var maxWidthFraction: CGFloat
        public var maxHeightFraction: CGFloat

        public init(pad: CGFloat = 16, gap: CGFloat = 8, idealCardWidth: CGFloat = 240,
                    minCardWidth: CGFloat = 168, cardHeight: CGFloat = 192,
                    maxWidthFraction: CGFloat = 0.84, maxHeightFraction: CGFloat = 0.76) {
            self.pad = pad
            self.gap = gap
            self.idealCardWidth = idealCardWidth
            self.minCardWidth = minCardWidth
            self.cardHeight = cardHeight
            self.maxWidthFraction = maxWidthFraction
            self.maxHeightFraction = maxHeightFraction
        }
    }

    public struct Spec: Equatable, Sendable {
        public var columns: Int
        /// Indices into the window list, grouped row by row.
        public var rows: [[Int]]
        public var cardWidth: CGFloat
        public var cardHeight: CGFloat
        public var panelSize: CGSize
        public var scrolls: Bool
    }

    /// Computes grid columns, card width (multiple of 8 pt), rows, and panel size.
    public static func compute(count: Int, usableSize: CGSize, metrics: Metrics = Metrics()) -> Spec {
        guard count > 0 else {
            return Spec(columns: 1, rows: [], cardWidth: metrics.idealCardWidth,
                        cardHeight: metrics.cardHeight, panelSize: .zero, scrolls: false)
        }
        let maxPanelWidth = max(metrics.minCardWidth + 2 * metrics.pad,
                                floor((usableSize.width * metrics.maxWidthFraction) / 8) * 8)
        let innerMaxWidth = maxPanelWidth - 2 * metrics.pad
        let maxIdealCols = max(1, Int((innerMaxWidth + metrics.gap) / (metrics.idealCardWidth + metrics.gap)))

        let columns: Int
        let cardWidth: CGFloat
        if count <= maxIdealCols {
            columns = count
            let fit = floor((innerMaxWidth - CGFloat(columns - 1) * metrics.gap) / CGFloat(columns) / 8) * 8
            cardWidth = min(metrics.idealCardWidth, max(metrics.minCardWidth, fit))
        } else {
            // Try fitting up to `maxIdealCols` at ideal width; shrink down to minCardWidth only if
            // single-row display is very narrow (maxIdealCols == 1).
            columns = maxIdealCols
            let raw = (innerMaxWidth - CGFloat(columns - 1) * metrics.gap) / CGFloat(columns)
            let clamped = min(metrics.idealCardWidth, max(metrics.minCardWidth, raw))
            cardWidth = max(metrics.minCardWidth, floor(clamped / 8) * 8)
        }

        var rows: [[Int]] = []
        var cursor = 0
        while cursor < count {
            let end = min(cursor + columns, count)
            rows.append(Array(cursor..<end))
            cursor = end
        }

        let contentWidth = CGFloat(columns) * cardWidth + CGFloat(max(columns - 1, 0)) * metrics.gap
        let contentHeight = CGFloat(rows.count) * metrics.cardHeight + CGFloat(max(rows.count - 1, 0)) * metrics.gap
        let naturalHeight = contentHeight + 2 * metrics.pad
        let maxPanelHeight = max(metrics.cardHeight + 2 * metrics.pad,
                                 floor((usableSize.height * metrics.maxHeightFraction) / 4) * 4)
        let scrolls = naturalHeight > maxPanelHeight
        let panelHeight = scrolls ? maxPanelHeight : naturalHeight
        let panelWidth = contentWidth + 2 * metrics.pad
        return Spec(columns: columns, rows: rows, cardWidth: cardWidth, cardHeight: metrics.cardHeight,
                    panelSize: CGSize(width: panelWidth, height: panelHeight), scrolls: scrolls)
    }

    /// Centers `size` inside `usableArea`, rounded to whole points.
    public static func frame(size: CGSize, in usableArea: CGRect) -> CGRect {
        let x = (usableArea.midX - size.width / 2).rounded()
        let y = (usableArea.midY - size.height / 2).rounded()
        return CGRect(x: x, y: y, width: size.width, height: size.height)
    }
}
