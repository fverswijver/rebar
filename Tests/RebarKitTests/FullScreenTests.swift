import CoreGraphics
import Testing
@testable import RebarKit

// S-076 and S-077: windows on a new desktop, and windows that cover a display.

private let main = CGRect(x: 0, y: 0, width: 1440, height: 900)
private let second = CGRect(x: 1440, y: 0, width: 1440, height: 900)
private let displays = [Cover.Display(frame: main), Cover.Display(frame: second)]
/// A window zoomed below the menu bar on the main display.
private let zoomed = CGRect(x: 0, y: 25, width: 1440, height: 815)

@Test("A window that settled is checked again after the Space changes")
func checksAgainOnAnotherSpace() {
    var memory = NudgeMemory()
    let under = CGRect(x: 0, y: 30, width: 1440, height: 870)
    // Refused three times: left alone where it is.
    let r1 = memory.record(7, final: under, limit: 840)
    #expect(!r1)
    let r2 = memory.record(7, final: under, limit: 840)
    #expect(!r2)
    let r3 = memory.record(7, final: under, limit: 840)
    #expect(r3)
    #expect(memory.isSettled(7, frame: under, limit: 840))
    // A new desktop: the same window at the same frame is asked again, three times.
    memory.forgetAll()
    #expect(!memory.isSettled(7, frame: under, limit: 840))
    let r4 = memory.record(7, final: under, limit: 840)
    #expect(!r4)
}

@Test("A window that leaves the Space and comes back is checked again")
func checksAgainWhenBack() {
    var memory = NudgeMemory()
    let clear = CGRect(x: 0, y: 30, width: 800, height: 500)
    let r5 = memory.record(3, final: clear, limit: 840)
    #expect(r5)
    memory.keep(only: [4])
    #expect(!memory.isSettled(3, frame: clear, limit: 840))
}

@Test("A larger taskbar checks a settled window again")
func checksAgainForANewSize() {
    var memory = NudgeMemory()
    let frame = CGRect(x: 0, y: 30, width: 800, height: 500)
    let r6 = memory.record(3, final: frame, limit: 840)
    #expect(r6)
    #expect(!memory.isSettled(3, frame: frame, limit: 828))
}

@Test("A floating window, such as a call's, is kept clear but gets no app icon")
func floatingWindows() {
    #expect(WindowRule.keptClear(subrole: WindowRule.floating, isMinimized: false))
    #expect(!WindowRule.keptClear(subrole: WindowRule.floating, isMinimized: true))
    #expect(!WindowRule.keptClear(subrole: "AXSystemDialog", isMinimized: false))
    #expect(!WindowRule.counts(subrole: WindowRule.floating, isMinimized: false, countedBefore: false))
}

@Test("A window covering the whole display, menu bar area included, is full screen")
func coversDisplay() {
    #expect(Cover.covers(main, display: displays[0]))
    #expect(Cover.covers(CGRect(x: 0.5, y: 0, width: 1439.5, height: 900), display: displays[0]))
    #expect(!Cover.covers(zoomed, display: displays[0]))
    #expect(!Cover.covers(CGRect(x: 0, y: 0, width: 1440, height: 840), display: displays[0]))
    // Where the menu bar hides, a zoomed window fills the display too: only full screen counts.
    let hiding = Cover.Display(frame: main, menuBarHides: true)
    #expect(!Cover.covers(main, display: hiding))
    #expect(Cover.covers(main, isFullScreen: true, display: hiding))
}

/// Apps, by process id.
private let player: pid_t = 101
private let browser: pid_t = 102
private let calls: pid_t = 103

@Test("The taskbar hides while the front window covers its display")
func hidesUnderFullScreen() {
    let video = Cover.Window(app: player, frame: main)
    let page = Cover.Window(app: browser, frame: CGRect(x: 100, y: 100, width: 800, height: 600))
    #expect(Cover.covered(displays: displays, windows: [video, page]) == [0])
    // Another app's window comes to the front: the taskbar shows again.
    #expect(Cover.covered(displays: displays, windows: [page, video]).isEmpty)
    // The video leaves full screen.
    #expect(Cover.covered(displays: displays, windows: [Cover.Window(app: player, frame: zoomed), page]).isEmpty)
    // A window that fills only the area above the taskbar does not hide it.
    #expect(Cover.covered(displays: displays, windows: [Cover.Window(app: player, frame: zoomed)]).isEmpty)
}

@Test("A browser's own window in front of its full-screen video keeps the taskbar hidden")
func passesOverTheAppsOwnWindows() {
    // Edge full screen puts its hidden toolbar in a window across the top, in front of the video.
    let toolbar = Cover.Window(app: browser, frame: CGRect(x: 0, y: 0, width: 1440, height: 109))
    let video = Cover.Window(app: browser, frame: main)
    let page = Cover.Window(app: player, frame: CGRect(x: 100, y: 100, width: 800, height: 600))
    #expect(Cover.covered(displays: displays, windows: [toolbar, video, page]) == [0])
    // Another app's window between them: that window is in front, and the taskbar shows.
    #expect(Cover.covered(displays: displays, windows: [toolbar, page, video]).isEmpty)
    // Another app's small window in front of the browser's video: the taskbar shows.
    #expect(Cover.covered(displays: displays, windows: [page, toolbar, video]).isEmpty)
}

@Test("Each display's taskbar follows its own front window")
func hidesPerDisplay() {
    let video = Cover.Window(app: player, frame: second)
    let editor = Cover.Window(app: browser, frame: CGRect(x: 100, y: 100, width: 800, height: 600))
    #expect(Cover.covered(displays: displays, windows: [editor, video]) == [1])
}

@Test("A small floating window over a full-screen video keeps the taskbar hidden")
func passesOverFloatingWindows() {
    let call = Cover.Window(app: calls, frame: CGRect(x: 1000, y: 600, width: 300, height: 200), layer: 3)
    let video = Cover.Window(app: player, frame: main)
    #expect(Cover.covered(displays: displays, windows: [call, video]) == [0])
    // A floating window that covers the display hides it on its own.
    #expect(Cover.covered(displays: displays, windows: [Cover.Window(app: calls, frame: main, layer: 3), Cover.Window(app: player, frame: zoomed)]) == [0])
}

@Test("A full-screen Space hides the taskbar even where the menu bar hides")
func hidesOnFullScreenSpace() {
    let hiding = [Cover.Display(frame: main, menuBarHides: true)]
    #expect(Cover.covered(displays: hiding, windows: [Cover.Window(app: player, frame: main, isFullScreen: true)]) == [0])
    #expect(Cover.covered(displays: hiding, windows: [Cover.Window(app: player, frame: main)]).isEmpty)
}
