import CoreGraphics
import Foundation

/// Stable left-to-right window order per app icon for the thumbnail picker.
///
/// macOS Accessibility reports an app's windows in dynamic Z-order (front to
/// back), so thumbnails reshuffle whenever focus changes. Windows 11 keeps an
/// app's taskbar thumbnails in creation order (oldest left, newest right) and
/// never reshuffles them on focus or minimize. `CGWindowID` increases
/// monotonically as windows are created, so seeding and appending by ascending
/// ID matches creation order, while keeping each existing window in place.
public struct WindowOrder: Equatable, Sendable {
    /// Window IDs left to right for each app icon (`iconID`).
    public private(set) var order: [String: [UInt32]] = [:]

    public init() {}

    /// Reconciles stored order with the latest scanned windows across all icons.
    /// Existing windows keep their slots; newly seen windows append at the right
    /// ordered by ascending `CGWindowID`; closed windows are removed.
    public mutating func update(with windows: [WindowInfo]) {
        let grouped = Dictionary(grouping: windows, by: \.iconID)
        var next: [String: [UInt32]] = [:]
        for (iconID, list) in grouped {
            let valid = Set(list.map(\.id))
            var slots = (order[iconID] ?? []).filter { valid.contains($0) }
            let known = Set(slots)
            let newcomers = valid.subtracting(known).sorted()
            slots.append(contentsOf: newcomers)
            next[iconID] = slots
        }
        order = next
    }

    /// Returns `windows` (all windows of `iconID`, or one display's subset)
    /// in the icon's stable left-to-right order.
    public func ordered(_ windows: [WindowInfo], for iconID: String) -> [WindowInfo] {
        guard windows.count > 1 else { return windows }
        let byID = Dictionary(windows.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        var result: [WindowInfo] = []
        result.reserveCapacity(windows.count)
        var seen = Set<UInt32>()
        for id in order[iconID] ?? [] {
            if let window = byID[id], seen.insert(id).inserted {
                result.append(window)
            }
        }
        let remaining = windows.filter { !seen.contains($0.id) }.sorted { $0.id < $1.id }
        for window in remaining where seen.insert(window.id).inserted {
            result.append(window)
        }
        return result
    }

    /// Moves `id` to `targetIndex` within `visibleIDs` (all windows of `iconID`
    /// on the main taskbar, or one display's subset on a secondary taskbar),
    /// updating `order[iconID]` in-place while keeping every other window's slot.
    public mutating func move(_ id: UInt32, in iconID: String, among visibleIDs: [UInt32], to targetIndex: Int) {
        guard visibleIDs.count > 1, let from = visibleIDs.firstIndex(of: id) else { return }
        let clamped = min(max(targetIndex, 0), visibleIDs.count - 1)
        guard from != clamped else { return }

        var reordered = visibleIDs
        reordered.remove(at: from)
        reordered.insert(id, at: clamped)

        var current = order[iconID] ?? []
        var known = Set(current)
        for visible in visibleIDs where known.insert(visible).inserted {
            current.append(visible)
        }
        let visibleSet = Set(visibleIDs)
        var cursor = 0
        for index in current.indices where visibleSet.contains(current[index]) {
            current[index] = reordered[cursor]
            cursor += 1
        }
        order[iconID] = current
    }
}

/// Pure layout calculations for the taskbar thumbnail picker (S-099).
public enum ThumbnailLayout {
    public static let scaleRange: ClosedRange<Double> = 0.75...2.0
    public static let defaultScale: Double = 1.0

    public struct Spec: Equatable, Sendable {
        public var panelSize: CGSize
        public var cardWidth: CGFloat
        public var thumbHeight: CGFloat
    }

    /// Scales a base point size by `scale`, rounded to whole points.
    public static func scaled(_ base: CGFloat, by scale: Double) -> CGFloat {
        (base * scale).rounded()
    }

    /// Computes panel size, card width, and thumbnail height for `count` windows
    /// within `maxWidth` at `scale`, clamping card width down to `minCardWidth`
    /// when many windows are open.
    public static func compute(count: Int, maxWidth: CGFloat, scale: Double = defaultScale,
                               baseCardWidth: CGFloat = 208, minCardWidth: CGFloat = 120,
                               baseThumbHeight: CGFloat = 116, flyoutPad: CGFloat = 8,
                               cardPad: CGFloat = 8, cardHeader: CGFloat = 24) -> Spec {
        let clampedScale = min(max(scale, scaleRange.lowerBound), scaleRange.upperBound)
        let idealWidth = scaled(baseCardWidth, by: clampedScale)
        let thumbHeight = scaled(baseThumbHeight, by: clampedScale)
        let n = CGFloat(max(count, 1))
        let room = floor((maxWidth - 2 * flyoutPad) / n)
        let cardWidth = min(idealWidth, max(minCardWidth, room))
        let panelWidth = min(maxWidth, n * cardWidth + 2 * flyoutPad)
        let panelHeight = 2 * flyoutPad + 2 * cardPad + cardHeader + cardPad + thumbHeight
        return Spec(panelSize: CGSize(width: panelWidth, height: panelHeight),
                    cardWidth: cardWidth, thumbHeight: thumbHeight)
    }
}
