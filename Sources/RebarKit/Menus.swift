import CoreGraphics
import Foundation

/// How a Rebar menu is driven with the keyboard and the right button.
public enum MenuNavigation {
    /// How long the right button must be held, or how far moved, before
    /// letting go over a row chooses it. A quick right-click leaves the menu open.
    public static let holdToChoose: TimeInterval = 0.35
    public static let dragToChoose: CGFloat = 4

    /// The next row `step` places from `current` (rows only: `selectable`
    /// is false for headings and separators), wrapping at both ends. With
    /// nothing highlighted, Down starts at the first row and Up at the last.
    public static func next(from current: Int?, by step: Int, selectable: [Bool]) -> Int? {
        let rows = selectable.indices.filter { selectable[$0] }
        guard !rows.isEmpty else { return nil }
        guard let current, let at = rows.firstIndex(of: current) else {
            return step >= 0 ? rows.first : rows.last
        }
        let count = rows.count
        return rows[((at + step) % count + count) % count]
    }

    /// The next row after `current` whose title starts with `letter`, wrapping;
    /// case and accents are ignored. Nil titles are headings and separators.
    public static func jump(to letter: Character, titles: [String?], from current: Int?) -> Int? {
        let wanted = String(letter).folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
        let count = titles.count
        guard count > 0 else { return nil }
        let start = (current ?? -1) + 1
        for offset in 0..<count {
            let index = (start + offset) % count
            guard let title = titles[index]?.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil) else { continue }
            if title.hasPrefix(wanted) { return index }
        }
        return nil
    }

    /// Letting go of the right button over a row chooses it only after a hold or a drag.
    public static func releaseChooses(held: TimeInterval, moved: CGFloat) -> Bool {
        held >= holdToChoose || moved >= dragToChoose
    }
}
