import CoreGraphics

/// When a taskbar steps aside: while the front window on its display covers
/// all of it, as Windows 11 hides its taskbar for a video or a game played
/// full screen. Rects use a top-left origin, like Accessibility frames.
public enum Cover {
    /// A window the window server shows, listed front to back.
    public struct Window: Equatable, Sendable {
        /// The process that owns it.
        public var app: pid_t
        public var frame: CGRect
        /// The window server's layer: 0 for ordinary windows, higher for
        /// windows that float above them.
        public var layer: Int
        /// Accessibility reports it as full screen.
        public var isFullScreen: Bool

        public init(app: pid_t, frame: CGRect, layer: Int = 0, isFullScreen: Bool = false) {
            self.app = app
            self.frame = frame
            self.layer = layer
            self.isFullScreen = isFullScreen
        }
    }

    public struct Display: Equatable, Sendable {
        public var frame: CGRect
        /// The menu bar hides on this display (set to hide, or a full-screen
        /// Space), so a zoomed window reaches the top edge too.
        public var menuBarHides: Bool

        public init(frame: CGRect, menuBarHides: Bool = false) {
            self.frame = frame
            self.menuBarHides = menuBarHides
        }
    }

    /// How far a window may stop short of a display's edges and still cover it.
    public static let slack: CGFloat = 1

    /// Whether a window with this frame is full screen on `display`: it
    /// covers all of it, menu bar area included. Where the menu bar hides,
    /// a zoomed window covers it too, so there only a window Accessibility
    /// calls full screen counts.
    public static func covers(_ frame: CGRect, isFullScreen: Bool = false, display: Display) -> Bool {
        guard frame.insetBy(dx: -slack, dy: -slack).contains(display.frame) else { return false }
        return isFullScreen || !display.menuBarHides
    }

    /// The indexes of `displays` whose taskbar hides. The front ordinary
    /// window on a display decides, together with that app's windows right
    /// behind it: a browser full screen keeps its hidden toolbar in a window
    /// of its own in front of the video. A window floating above them (a
    /// call, Picture in Picture) is passed over unless it covers the display
    /// itself.
    public static func covered(displays: [Display], windows: [Window]) -> Set<Int> {
        let frames = displays.map(\.frame)
        var result: Set<Int> = []
        for (index, display) in displays.enumerated() {
            var front: pid_t?
            for window in windows where Taskbar.owner(of: window.frame, displays: frames) == index {
                if let front, window.app != front { break }
                if covers(window.frame, isFullScreen: window.isFullScreen, display: display) {
                    result.insert(index)
                    break
                }
                if window.layer <= 0 { front = window.app }
            }
        }
        return result
    }
}
