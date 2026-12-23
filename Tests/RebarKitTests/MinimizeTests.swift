import CoreGraphics
import Foundation
import Testing
@testable import RebarKit

private let edge = "com.microsoft.edgemac"

private func browserWindow(_ id: UInt32, _ profile: String?, minimized: Bool = false) -> WindowInfo {
    WindowInfo(id: id, pid: 9, bundleID: edge, isMinimized: minimized, profile: profile)
}

@Test("Minimizing a browser profile window hands focus to the app behind it, not another profile further back")
func nextWindowAfterMinimize() {
    let personal = browserWindow(10, "Personal Profile") // pid 9
    let appB = WindowInfo(id: 20, pid: 2, bundleID: "com.apple.mail")
    let appC = WindowInfo(id: 25, pid: 3, bundleID: "com.apple.Terminal")
    let work = browserWindow(30, "Work Profile") // pid 9
    let terminal1 = WindowInfo(id: 40, pid: 3, bundleID: "com.apple.Terminal")
    let terminal2 = WindowInfo(id: 41, pid: 3, bundleID: "com.apple.Terminal")

    // Edge Personal -> App B -> Edge Work: minimizing Personal keeps App B in front.
    let interleaved = [personal, appB, work]
    #expect(Minimize.nextWindow(after: personal.id, in: interleaved, displays: [])?.id == appB.id)
    // With another app between App B and Edge Work, App B still takes focus.
    #expect(Minimize.nextWindow(after: personal.id, in: [personal, appB, appC, work], displays: [])?.id == appB.id)
    // Any multi-window app interleaved with another app behaves the same way.
    #expect(Minimize.nextWindow(after: terminal1.id, in: [terminal1, appB, terminal2], displays: [])?.id == appB.id)
    // Edge Personal -> Edge Work -> App B: Work really was directly behind Personal.
    #expect(Minimize.nextWindow(after: personal.id, in: [personal, work, appB], displays: []) == nil)
    // No second open window of Edge: macOS already hands focus to App B.
    #expect(Minimize.nextWindow(after: personal.id, in: [personal, appB], displays: []) == nil)
    // Only open window: nothing behind it.
    #expect(Minimize.nextWindow(after: personal.id, in: [personal], displays: []) == nil)
    // Minimizing an inactive window behind App C does not steal focus from App C.
    #expect(Minimize.nextWindow(after: personal.id, in: [appC, personal, appB, work], displays: []) == nil)

    // Ordering drops minimized windows, ignores unknown window server ids, and tolerates duplicates.
    let hiddenWork = browserWindow(30, "Work Profile", minimized: true)
    let ordered = Minimize.ordered([work, appB, personal, personal], by: [999, personal.id, 888, appB.id, work.id])
    #expect(ordered.map(\.id) == [personal.id, appB.id, work.id])
    let withHidden = Minimize.ordered([hiddenWork, appB, personal], by: [personal.id, appB.id, hiddenWork.id])
    #expect(withHidden.map(\.id) == [personal.id, appB.id])
    #expect(Minimize.nextWindow(after: personal.id, in: withHidden, displays: []) == nil)

    // Detecting when another window of the minimized process still landed ahead of App B.
    #expect(Minimize.obscured(appB.id, by: personal.pid, in: [work, appB], displays: []))
    #expect(!Minimize.obscured(appB.id, by: personal.pid, in: [appB, work], displays: []))
    #expect(!Minimize.obscured(appB.id, by: personal.pid, in: [appC, appB, work], displays: []))
    #expect(!Minimize.obscured(appB.id, by: personal.pid, in: [work], displays: []))
}

@Test("Yellow minimize button hit-test keeps clear of red and green buttons and yields to floating windows")
func minimizeButtonHitTest() {
    // Standard macOS traffic lights: 12x12 pt with 8 pt gaps (red at 20, yellow at 40, green at 60).
    let yellow = CGRect(x: 40, y: 14, width: 12, height: 12)
    #expect(Minimize.hitsButton(yellow, at: CGPoint(x: 46, y: 20)))
    #expect(Minimize.hitsButton(yellow, at: CGPoint(x: 38, y: 12)))
    #expect(Minimize.hitsButton(yellow, at: CGPoint(x: 53.5, y: 27.5)))
    // Red (x 20..32) and green (x 60..72) buttons must never match yellow.
    #expect(!Minimize.hitsButton(yellow, at: CGPoint(x: 32, y: 20)))
    #expect(!Minimize.hitsButton(yellow, at: CGPoint(x: 60, y: 20)))
    // A floating window over the button suppresses intercepting clicks there.
    #expect(Minimize.isButtonCovered(yellow, by: [CGRect(x: 0, y: 0, width: 200, height: 150)]))
    #expect(!Minimize.isButtonCovered(yellow, by: [CGRect(x: 400, y: 400, width: 200, height: 150)]))
    #expect(!Minimize.isButtonCovered(yellow, by: []))
}

private let left = CGRect(x: 0, y: 0, width: 1000, height: 800)
private let right = CGRect(x: 1000, y: 0, width: 1000, height: 800)

private func placed(_ id: UInt32, _ app: String, pid: Int32, on display: CGRect, minimized: Bool = false) -> WindowInfo {
    WindowInfo(id: id, pid: pid, bundleID: app, frame: display.insetBy(dx: 100, dy: 100), isMinimized: minimized)
}

@Test("A window of the same app on another display does not hide the app behind on this one")
func nextWindowAcrossDisplays() {
    let front = placed(1, edge, pid: 9, on: left), elsewhere = placed(2, edge, pid: 9, on: right)
    let claude = placed(3, "claude", pid: 2, on: left), buried = placed(4, edge, pid: 9, on: left)
    let displays = [left, right]
    // Edge | Edge on the other display | Claude | Edge: Claude is what the person sees behind.
    #expect(Minimize.nextWindow(after: 1, in: [front, elsewhere, claude, buried], displays: displays)?.id == 3)
    #expect(Minimize.nextWindow(after: 1, in: [front, elsewhere, claude], displays: displays)?.id == 3)
    // On this display the app's own window is next: macOS already brings that one.
    #expect(Minimize.nextWindow(after: 1, in: [front, elsewhere, buried, claude], displays: displays) == nil)
    // Another app on the other display is not what was behind it either.
    let mail = placed(5, "mail", pid: 3, on: right)
    #expect(Minimize.nextWindow(after: 1, in: [front, mail, claude, buried], displays: displays)?.id == 3)
    #expect(Minimize.nextWindow(after: 1, in: [front, mail, buried, claude], displays: displays) == nil)
    // Nothing else on this display: the next window anywhere, as before.
    #expect(Minimize.nextWindow(after: 1, in: [front, mail, elsewhere], displays: displays)?.id == 5)
    #expect(Minimize.nextWindow(after: 1, in: [front, elsewhere, mail], displays: displays) == nil)
}

@Test("Only a window on the same display counts as jumping ahead of the target")
func obscuredAcrossDisplays() {
    let elsewhere = placed(2, edge, pid: 9, on: right), claude = placed(3, "claude", pid: 2, on: left)
    let buried = placed(4, edge, pid: 9, on: left)
    #expect(!Minimize.obscured(3, by: 9, in: [elsewhere, claude, buried], displays: [left, right]))
    #expect(Minimize.obscured(3, by: 9, in: [elsewhere, buried, claude], displays: [left, right]))
}

@Test("With a window of the app on another display, the yellow button and Command-M go through Rebar")
func minimizeWatchAcrossDisplays() {
    let front = placed(1, edge, pid: 9, on: left), elsewhere = placed(2, edge, pid: 9, on: right)
    let claude = placed(3, "claude", pid: 2, on: left), buried = placed(4, edge, pid: 9, on: left)
    var watch = MinimizeWatch()
    let step = watch.scanned([front, elsewhere, claude, buried], own: [], order: [1, 2, 3, 4], displays: [left, right],
                             frontmost: { 9 }, now: Date())
    #expect(step.readButton?.id == 1)
    #expect(watch.miniaturized(1, pid: 9, own: [], order: [4, 2, 3], displays: [left, right], frontmost: { 9 }, now: Date())?.id == 3)
}

/// Edge Personal in front of Mail, with Edge Work behind it: the stack in
/// which macOS brings Edge Work over Mail when Edge Personal minimizes.
private struct Stage {
    static let start = Date(timeIntervalSinceReferenceDate: 0)
    static let displays = [left, right]
    let personal = browserWindow(10, "Personal Profile")
    let mail = WindowInfo(id: 20, pid: 2, bundleID: "com.apple.mail")
    let work = browserWindow(30, "Work Profile")
    var minimized: WindowInfo { browserWindow(10, "Personal Profile", minimized: true) }
    var watch = MinimizeWatch()

    init() {
        _ = scan([personal, mail, work], order: [10, 20, 30])
    }

    mutating func scan(_ windows: [WindowInfo], order: [UInt32], own: [WindowInfo] = [], frontmost: Int32? = 9,
                       after seconds: TimeInterval = 0) -> MinimizeWatch.Step {
        watch.scanned(windows, own: own, order: order, displays: Self.displays, frontmost: { frontmost }, now: Self.start.addingTimeInterval(seconds))
    }

    mutating func notified(order: [UInt32], frontmost: Int32? = 9, after seconds: TimeInterval = 0) -> UInt32? {
        watch.miniaturized(10, pid: 9, own: [], order: order, displays: Self.displays, frontmost: { frontmost },
                           now: Self.start.addingTimeInterval(seconds))?.id
    }

    /// Rebar minimizes Edge Personal, after bringing Mail forward.
    mutating func rebarMinimizes(succeeds: Bool = true) {
        watch.began(10)
        watch.ended(10, pid: 9, minimized: succeeds, target: succeeds ? mail : nil, now: Self.start)
    }
}

@Test("Command-M brings the app behind forward once, when Accessibility reports it before the scan")
func minimizeNotifiedFirst() {
    var stage = Stage()
    #expect(stage.notified(order: [30, 20]) == 20)
    #expect(stage.scan([stage.minimized, stage.mail, stage.work], order: [30, 20]).focus.isEmpty)
    #expect(stage.notified(order: [30, 20]) == nil)
}

@Test("Command-M brings the app behind forward once, when the scan sees it before Accessibility reports it")
func minimizeScannedFirst() {
    var stage = Stage()
    let step = stage.scan([stage.minimized, stage.mail, stage.work], order: [30, 20])
    #expect(step.focus.map(\.id) == [20])
    #expect(step.leftFront == 10)
    #expect(stage.notified(order: [30, 20]) == nil)
}

@Test("A minimize leaves the front alone when the person already went to another app")
func minimizeWhileElsewhere() {
    var stage = Stage()
    #expect(stage.notified(order: [20, 30], frontmost: 2) == nil)
    #expect(stage.scan([stage.minimized, stage.mail, stage.work], order: [20, 30], frontmost: 2).focus.isEmpty)
}

@Test("While Rebar minimizes a window, neither Accessibility nor a scan acts on it too")
func minimizeInProgress() {
    var stage = Stage()
    stage.watch.began(10)
    #expect(stage.notified(order: [30, 20]) == nil)
    #expect(stage.scan([stage.minimized, stage.mail, stage.work], order: [30, 20]).focus.isEmpty)
}

@Test("After Rebar's minimize, a window of the same app that still jumped ahead is put back once")
func minimizeObscured() {
    var notified = Stage()
    notified.rebarMinimizes()
    #expect(notified.notified(order: [30, 20]) == 20)
    #expect(notified.scan([notified.minimized, notified.mail, notified.work], order: [30, 20]).focus.isEmpty)

    var scanned = Stage()
    scanned.rebarMinimizes()
    #expect(scanned.scan([scanned.minimized, scanned.mail, scanned.work], order: [30, 20]).focus.map(\.id) == [20])
    #expect(scanned.notified(order: [30, 20]) == nil)
}

@Test("After Rebar's minimize, nothing moves when the right window is in front")
func minimizeClean() {
    var stage = Stage()
    stage.rebarMinimizes()
    #expect(stage.notified(order: [20, 30]) == nil)
    #expect(stage.scan([stage.minimized, stage.mail, stage.work], order: [20, 30]).focus.isEmpty)
}

@Test("The check after Rebar's minimize ends after 1.5 seconds")
func minimizeCheckExpires() {
    var inTime = Stage()
    inTime.rebarMinimizes()
    #expect(inTime.notified(order: [30, 20], after: 1.4) == 20)

    var late = Stage()
    late.rebarMinimizes()
    #expect(late.notified(order: [30, 20], after: MinimizeWatch.settleTime) == nil)
    #expect(late.scan([late.minimized, late.mail, late.work], order: [30, 20], after: MinimizeWatch.settleTime).focus.isEmpty)
}

@Test("The check after Rebar's minimize waits for a scan that shows the window minimized")
func minimizeCheckWaits() {
    var stage = Stage()
    stage.rebarMinimizes()
    // This scan was read before the window went.
    #expect(stage.scan([stage.personal, stage.mail, stage.work], order: [20, 10, 30], frontmost: 2).focus.isEmpty)
    #expect(stage.scan([stage.minimized, stage.mail, stage.work], order: [30, 20], frontmost: 2, after: 0.1).focus.map(\.id) == [20])
}

@Test("A window that refused to minimize is acted on when it minimizes later")
func minimizeRefused() {
    var stage = Stage()
    stage.rebarMinimizes(succeeds: false)
    #expect(stage.notified(order: [30, 20]) == 20)
}

@Test("A window minimized, restored, and minimized again is acted on both times")
func minimizeAgain() {
    var stage = Stage()
    #expect(stage.notified(order: [30, 20]) == 20)
    _ = stage.scan([stage.minimized, stage.mail, stage.work], order: [20, 30], frontmost: 2)
    _ = stage.scan([stage.personal, stage.mail, stage.work], order: [10, 20, 30])
    #expect(stage.notified(order: [30, 20]) == 20)
}

@Test("After a change of Space, a minimize from the last one brings nothing forward")
func minimizeAcrossSpaces() {
    var stage = Stage()
    stage.rebarMinimizes()
    stage.watch.spaceChanged()
    #expect(stage.watch.stack.isEmpty)
    #expect(stage.notified(order: [30, 20]) == nil)
    let step = stage.scan([stage.minimized, stage.mail, stage.work], order: [30, 20])
    #expect(step.focus.isEmpty && step.leftFront == nil)
}

@Test("The yellow button goes through Rebar only while another app sits between two windows of one app")
func minimizeReadsButton() {
    var stage = Stage()
    #expect(stage.scan([stage.personal, stage.mail, stage.work], order: [10, 20, 30]).readButton?.id == 10)
    #expect(stage.scan([stage.personal, stage.mail, stage.work], order: [10, 30, 20]).readButton == nil)
    #expect(stage.scan([stage.personal, stage.mail], order: [10, 20]).readButton == nil)
}

@Test("Rebar's own windows count in the stack, and can be the one brought forward")
func minimizeOwnWindow() {
    var stage = Stage()
    let settings = WindowInfo(id: 50, pid: 1, bundleID: "com.verswfi.rebar")
    #expect(stage.scan([stage.personal, stage.work], order: [10, 50, 30], own: [settings]).readButton?.id == 10)
    #expect(stage.watch.windows.map(\.id) == [10, 30])
    #expect(stage.notified(order: [30, 50]) == 50)
}

@Test("The active app is asked for only when the cheaper checks pass")
func minimizeAsksLate() {
    var stage = Stage()
    var asked = 0
    _ = stage.watch.scanned([stage.personal, stage.mail, stage.work], own: [], order: [10, 20, 30], displays: Stage.displays,
                            frontmost: { asked += 1; return 9 }, now: Stage.start)
    stage.watch.began(10)
    _ = stage.watch.miniaturized(10, pid: 9, own: [], order: [30, 20], displays: Stage.displays, frontmost: { asked += 1; return 9 }, now: Stage.start)
    #expect(asked == 0)
}
