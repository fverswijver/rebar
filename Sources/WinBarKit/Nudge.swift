import CoreGraphics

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
}
