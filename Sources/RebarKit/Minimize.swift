import CoreGraphics
import Foundation

/// Decides which window takes focus after the front window minimizes.
///
/// When a multi-window app (such as a browser with several profiles) minimizes
/// its front window, macOS keeps the app active and pulls another of its
/// windows forward — even over another app's window that sat directly behind
/// the minimized one.
public enum Minimize {
    /// The non-minimized windows in front-to-back order, matching the window
    /// server's list on the Spaces now showing.
    public static func ordered(_ windows: [WindowInfo], by order: [UInt32]) -> [WindowInfo] {
        let open = Dictionary(windows.filter { !$0.isMinimized }.map { ($0.id, $0) },
                              uniquingKeysWith: { first, _ in first })
        return order.compactMap { open[$0] }
    }

    /// The window directly behind `minimized` on its own display, when
    /// another window of `minimized`'s process, on any display, would
    /// otherwise jump in front of it. Nil when macOS will already leave the
    /// right window in front.
    ///
    /// Windows on other displays do not count as behind it: the person sees
    /// them beside it. With nothing else on its display, the next window
    /// anywhere counts.
    public static func nextWindow(after minimized: UInt32, in stack: [WindowInfo], displays: [CGRect]) -> WindowInfo? {
        guard let front = stack.first, front.id == minimized else { return nil }
        let rest = stack.dropFirst()
        guard rest.contains(where: { $0.pid == front.pid }) else { return nil }
        let home = Taskbar.owner(of: front.frame, displays: displays)
        let behind = rest.first { Taskbar.owner(of: $0.frame, displays: displays) == home } ?? rest.first
        guard let behind, behind.pid != front.pid else { return nil }
        return behind
    }

    /// True when a window of `pid` sits ahead of `target` on the same display
    /// in the front-to-back window stack.
    public static func obscured(_ target: UInt32, by pid: Int32, in stack: [WindowInfo], displays: [CGRect]) -> Bool {
        guard let index = stack.firstIndex(where: { $0.id == target }) else { return false }
        let home = Taskbar.owner(of: stack[index].frame, displays: displays)
        return stack[..<index].contains { $0.pid == pid && Taskbar.owner(of: $0.frame, displays: displays) == home }
    }

    /// Hit-test margin around the yellow minimize button (2 pt stays clear of
    /// the red and green traffic lights, which sit 8 pt to either side).
    public static let buttonSlop: CGFloat = 2

    /// True when `point` (Accessibility coordinates) hits `buttonFrame`.
    public static func hitsButton(_ buttonFrame: CGRect, at point: CGPoint) -> Bool {
        buttonFrame.insetBy(dx: -buttonSlop, dy: -buttonSlop).contains(point)
    }

    /// True when any floating window covers the center of `buttonFrame`, so
    /// clicks there belong to the floating window instead of the title bar.
    public static func isButtonCovered(_ buttonFrame: CGRect, by floatingFrames: [CGRect]) -> Bool {
        let center = CGPoint(x: buttonFrame.midX, y: buttonFrame.midY)
        return floatingFrames.contains { $0.contains(center) }
    }
}

/// Follows minimizing windows and says which window to bring forward, so
/// macOS does not leave another window of the minimized window's app in front.
///
/// Three sources report in any order: Rebar's own minimize (`began`, `ended`),
/// Accessibility (`miniaturized`), and the scans (`scanned`). Each minimize is
/// acted on once, whichever comes first.
public struct MinimizeWatch: Sendable {
    /// What a scan asks for.
    public struct Step: Equatable, Sendable {
        /// The window that was in front and no longer is: its picture is taken
        /// while it is still visible.
        public var leftFront: UInt32?
        /// Windows to bring forward, in this order.
        public var focus: [WindowInfo]
        /// The front window, when a click on its yellow button has to go
        /// through Rebar. Nil when macOS handles it well by itself.
        public var readButton: WindowInfo?

        public init(leftFront: UInt32? = nil, focus: [WindowInfo] = [], readButton: WindowInfo? = nil) {
            self.leftFront = leftFront
            self.focus = focus
            self.readButton = readButton
        }
    }

    /// The window that should be in front right after a minimize.
    private struct Expected: Sendable {
        let minimizedID: UInt32
        let minimizedPID: Int32
        let target: WindowInfo
        let until: Date
    }

    /// How long after a minimize its app may still order another window forward.
    public static let settleTime: TimeInterval = 1.5

    /// The windows of the last scan, without Rebar's own.
    public private(set) var windows: [WindowInfo] = []
    /// The open windows of the last scan, front to back, Rebar's own included.
    public private(set) var stack: [WindowInfo] = []
    /// Windows Rebar is minimizing now.
    private var minimizing: Set<UInt32> = []
    /// Minimized windows already acted on.
    private var handled: Set<UInt32> = []
    private var expected: Expected?

    public init() {}

    /// Rebar starts minimizing a window.
    public mutating func began(_ id: UInt32) {
        minimizing.insert(id)
    }

    /// Rebar's minimize is over. `target` is the window it brought forward first, if any.
    public mutating func ended(_ id: UInt32, pid: Int32, minimized: Bool, target: WindowInfo?, now: Date) {
        minimizing.remove(id)
        guard minimized else { return }
        handled.insert(id)
        if let target {
            expected = Expected(minimizedID: id, minimizedPID: pid, target: target,
                                until: now.addingTimeInterval(Self.settleTime))
        }
    }

    /// Accessibility says a window was minimized. Returns the window to bring
    /// forward, if any. `own` are Rebar's own windows, `order` the window
    /// server's order now, `displays` their frames, `frontmost` the active app,
    /// asked only when needed.
    public mutating func miniaturized(_ id: UInt32, pid: Int32, own: [WindowInfo], order: [UInt32], displays: [CGRect],
                                      frontmost: () -> Int32?, now: Date) -> WindowInfo? {
        if let expected, expected.minimizedID == id, now < expected.until {
            self.expected = nil
            let live = Minimize.ordered(windows + own, by: order)
            return Minimize.obscured(expected.target.id, by: expected.minimizedPID, in: live, displays: displays) ? expected.target : nil
        }
        guard !minimizing.contains(id), !handled.contains(id), frontmost() == pid,
              let next = Minimize.nextWindow(after: id, in: stack, displays: displays) else { return nil }
        handled.insert(id)
        return next
    }

    /// Takes the windows of a scan. Catches a minimize the scan saw before
    /// Accessibility reported it.
    public mutating func scanned(_ next: [WindowInfo], own: [WindowInfo], order: [UInt32], displays: [CGRect],
                                 frontmost: () -> Int32?, now: Date) -> Step {
        let all = next + own
        let previous = stack
        windows = next
        stack = Minimize.ordered(all, by: order)
        var step = Step()
        if let front = previous.first, front.id != stack.first?.id, !front.isMinimized { step.leftFront = front.id }
        let minimized = Set(all.filter(\.isMinimized).map(\.id))
        handled.formIntersection(minimized.union(minimizing))
        if let expected {
            if now >= expected.until {
                self.expected = nil
            } else if minimized.contains(expected.minimizedID) {
                self.expected = nil
                if Minimize.obscured(expected.target.id, by: expected.minimizedPID, in: stack, displays: displays) {
                    step.focus.append(expected.target)
                }
            }
        }
        if let front = previous.first, minimized.contains(front.id),
           !minimizing.contains(front.id), !handled.contains(front.id),
           frontmost() == front.pid,
           let next = Minimize.nextWindow(after: front.id, in: previous, displays: displays),
           stack.contains(where: { $0.id == next.id }) {
            handled.insert(front.id)
            step.focus.append(next)
        }
        if let front = stack.first, Minimize.nextWindow(after: front.id, in: stack, displays: displays) != nil { step.readButton = front }
        return step
    }

    /// Another Space shows: its windows have nothing to do with the last stack.
    public mutating func spaceChanged() {
        stack = []
        expected = nil
    }
}
