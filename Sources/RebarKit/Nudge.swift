import CoreGraphics
import Foundation

/// Keeps windows out from behind the taskbar. All rects use a top-left
/// origin, so a larger y is lower on the display.
public enum Nudge {
    /// The frame a window should get so its bottom edge clears the taskbar,
    /// or nil when it is already clear or would get too short. Keeps the top
    /// edge and the width, and only shrinks the height.
    /// - Parameters:
    ///   - limit: the y of the taskbar's top edge.
    ///   - minHeight: below this the window is moved up instead of shrunk.
    public static func shrunk(_ window: CGRect, limit: CGFloat, minHeight: CGFloat = 160) -> CGRect? {
        guard window.maxY > limit + 0.5, window.minY < limit else { return nil }
        let height = limit - window.minY
        guard height >= minHeight else { return nil }
        return CGRect(x: window.minX, y: window.minY, width: window.width, height: height)
    }

    /// For a window that cannot shrink: the same size moved up so it clears
    /// the taskbar, but never above `top` (the bottom of the menu bar).
    public static func moved(_ window: CGRect, limit: CGFloat, top: CGFloat) -> CGRect? {
        guard window.maxY > limit + 0.5 else { return nil }
        let y = max(top, limit - window.height)
        guard y < window.minY else { return nil }
        return CGRect(x: window.minX, y: y, width: window.width, height: window.height)
    }

    /// How often a window that stays under the taskbar is asked again, and
    /// how long to wait in between. Some apps (Claude) ignore a resize while
    /// they are busy zooming, and take it a moment later.
    public static let tries = 3
    public static let retryDelay: TimeInterval = 0.5

    /// Whether to leave a window alone after a nudge left it at `final`: it
    /// clears the taskbar, or it was asked `tries` times and will not move.
    public static func settles(_ final: CGRect, limit: CGFloat, tries: Int) -> Bool {
        final.maxY <= limit + 0.5 || tries >= Self.tries
    }
}

/// What the nudge remembers about each window: where it was left, and how
/// often it refused. A window that refuses is not asked again until it moves,
/// the taskbar changes size, or the Space changes.
public struct NudgeMemory: Sendable {
    private struct Settled: Equatable, Sendable {
        var frame: CGRect
        /// The strip's top edge then: a larger taskbar nudges the window again.
        var limit: CGFloat
    }
    private var settled: [UInt32: Settled] = [:]
    private var refused: [UInt32: Int] = [:]

    public init() {}

    /// Whether the window was already left at this frame for this taskbar.
    public func isSettled(_ id: UInt32, frame: CGRect, limit: CGFloat) -> Bool {
        settled[id] == Settled(frame: frame, limit: limit)
    }

    /// Records where a nudge left a window. True when it is done with,
    /// false when it should be asked again.
    public mutating func record(_ id: UInt32, final: CGRect, limit: CGFloat) -> Bool {
        let tries = (refused[id] ?? 0) + 1
        guard Nudge.settles(final, limit: limit, tries: tries) else {
            refused[id] = tries
            return false
        }
        settled[id] = Settled(frame: final, limit: limit)
        refused[id] = nil
        return true
    }

    /// Forgets windows that are gone from the Space now showing.
    public mutating func keep(only ids: Set<UInt32>) {
        settled = settled.filter { ids.contains($0.key) }
        refused = refused.filter { ids.contains($0.key) }
    }

    /// The Space changed: every window there is checked again, even one
    /// that refused before or settled on another Space.
    public mutating func forgetAll() {
        settled = [:]
        refused = [:]
    }
}
