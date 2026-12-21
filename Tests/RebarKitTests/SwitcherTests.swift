import CoreGraphics
import Foundation
import Testing
@testable import RebarKit

private func makeWindow(_ id: UInt32, app: String = "com.apple.Safari", title: String = "",
                        minimized: Bool = false, frame: CGRect = CGRect(x: 100, y: 100, width: 800, height: 600)) -> WindowInfo {
    WindowInfo(id: id, pid: Int32(id), bundleID: app, title: title, frame: frame, isMinimized: minimized)
}

// MARK: - SwitcherShortcut

@Test("Shortcut validation accepts Command, Option, Control, and multi-modifier combos")
func shortcutValidatesAccepted() {
    #expect(SwitcherShortcut.defaultShortcut == SwitcherShortcut(keyCode: 48, modifiers: .option))
    #expect(SwitcherShortcut.defaultShortcut.displayString() == "⌥ Tab")
    #expect(SwitcherShortcut.defaultShortcut.spokenString() == "Option Tab")

    let cmdTab = SwitcherShortcut.validate(keyCode: 48, modifiers: .command, hasShift: false)
    #expect(cmdTab == .success(SwitcherShortcut(keyCode: 48, modifiers: .command)))
    #expect(try! cmdTab.get().displayString() == "⌘ Tab")

    let ctrlOptTick = SwitcherShortcut.validate(keyCode: 50, modifiers: [.control, .option], hasShift: false)
    #expect(ctrlOptTick == .success(SwitcherShortcut(keyCode: 50, modifiers: [.control, .option])))
    #expect(try! ctrlOptTick.get().displayString() == "⌃⌥ `")

    let isoSection = SwitcherShortcut.validate(keyCode: 10, modifiers: .option, hasShift: false)
    #expect(try! isoSection.get().displayString() == "⌥ §")
}

@Test("Shortcut validation rejects bare keys, Shift, and Escape")
func shortcutValidatesRejected() {
    #expect(SwitcherShortcut.validate(keyCode: 48, modifiers: [], hasShift: false) == .failure(.missingModifier))
    #expect(SwitcherShortcut.validate(keyCode: 48, modifiers: [], hasShift: true) == .failure(.shiftNotAllowed))
    #expect(SwitcherShortcut.validate(keyCode: 48, modifiers: .option, hasShift: true) == .failure(.shiftNotAllowed))
    #expect(SwitcherShortcut.validate(keyCode: 53, modifiers: .command, hasShift: false) == .failure(.reservedKey))
}

@Test("Shortcut Codable round-trip preserves keyCode and modifiers")
func shortcutCodable() throws {
    let original = SwitcherShortcut(keyCode: 48, modifiers: [.command, .control])
    let data = try JSONEncoder().encode(original)
    let decoded = try JSONDecoder().decode(SwitcherShortcut.self, from: data)
    #expect(decoded == original)
}

// MARK: - WindowHistory

@Test("WindowHistory seeds from WindowServer stack and places minimized windows at the end")
func historySeedsAndSeparatesMinimized() {
    let w1 = makeWindow(1, app: "com.apple.Safari")
    let w2 = makeWindow(2, app: "com.apple.Terminal")
    let w3 = makeWindow(3, app: "com.apple.Notes", minimized: true)
    let w4 = makeWindow(4, app: "com.apple.mail")
    let windows = [w1, w2, w3, w4]

    var history = WindowHistory()
    // WindowServer reports w4 in front, then w2, then w1 (w3 is minimized so absent).
    history.update(windows: windows, stackOrder: [4, 2, 1], activeBundleID: "com.apple.mail")
    #expect(history.ordered(windows).map(\.id) == [4, 2, 1, 3])
}

@Test("WindowHistory optimistic promote lets rapid quick-taps bounce immediately")
func historyOptimisticBounce() {
    let w1 = makeWindow(1, app: "com.apple.Safari")
    let w2 = makeWindow(2, app: "com.apple.Terminal")
    let w3 = makeWindow(3, app: "com.apple.mail")
    let windows = [w1, w2, w3]

    var history = WindowHistory()
    history.update(windows: windows, stackOrder: [1, 2, 3], activeBundleID: "com.apple.Safari")
    #expect(history.ordered(windows).map(\.id) == [1, 2, 3])

    // First quick-tap switches to index 1 (w2) and promotes optimistically before next scan.
    history.promote(2)
    #expect(history.ordered(windows).map(\.id) == [2, 1, 3])

    // Immediate second quick-tap picks index 1 (w1) and bounces right back.
    history.promote(1)
    #expect(history.ordered(windows).map(\.id) == [1, 2, 3])
}

@Test("WindowHistory keeps minimized windows in MRU order and prunes closed windows")
func historyMinimizedAndClosed() {
    let w1 = makeWindow(1)
    let w2 = makeWindow(2)
    let w3 = makeWindow(3)
    var history = WindowHistory()
    history.update(windows: [w1, w2, w3], stackOrder: [1, 2, 3], activeBundleID: "com.apple.Safari")

    // Minimize w1: w2 becomes front, w1 moves to minimized tail.
    let min1 = makeWindow(1, minimized: true)
    history.update(windows: [min1, w2, w3], stackOrder: [2, 3], activeBundleID: "com.apple.Safari")
    #expect(history.ordered([min1, w2, w3]).map(\.id) == [2, 3, 1])

    // Restore w1: promoting it brings it right back to index 0.
    history.promote(1)
    history.update(windows: [w1, w2, w3], stackOrder: [1, 2, 3], activeBundleID: "com.apple.Safari")
    #expect(history.ordered([w1, w2, w3]).map(\.id) == [1, 2, 3])

    // Close w2: pruned cleanly.
    history.update(windows: [w1, w3], stackOrder: [1, 3], activeBundleID: "com.apple.Safari")
    #expect(history.ordered([w1, w3]).map(\.id) == [1, 3])
}

// MARK: - SwitcherNavigation

@Test("Initial selection handles empty, single, all-minimized, forward, and reverse")
func navigationInitialIndex() {
    #expect(SwitcherNavigation.initialIndex(count: 0, hasActiveWindow: false, reverse: false) == nil)
    #expect(SwitcherNavigation.initialIndex(count: 1, hasActiveWindow: true, reverse: false) == 0)
    #expect(SwitcherNavigation.initialIndex(count: 1, hasActiveWindow: false, reverse: true) == 0)
    // Normal forward starts on previous window (index 1); reverse starts on last window.
    #expect(SwitcherNavigation.initialIndex(count: 5, hasActiveWindow: true, reverse: false) == 1)
    #expect(SwitcherNavigation.initialIndex(count: 5, hasActiveWindow: true, reverse: true) == 4)
    // All windows minimized (no active window): forward starts on index 0 so it restores.
    #expect(SwitcherNavigation.initialIndex(count: 3, hasActiveWindow: false, reverse: false) == 0)
    #expect(SwitcherNavigation.initialIndex(count: 3, hasActiveWindow: false, reverse: true) == 2)
}

@Test("Step wraps forward and backward")
func navigationStepWraps() {
    #expect(SwitcherNavigation.step(from: 0, by: 1, count: 4) == 1)
    #expect(SwitcherNavigation.step(from: 3, by: 1, count: 4) == 0)
    #expect(SwitcherNavigation.step(from: 0, by: -1, count: 4) == 3)
    #expect(SwitcherNavigation.step(from: 2, by: -1, count: 4) == 1)
}

@Test("Vertical grid navigation handles full and shorter bottom rows with wrap")
func navigationVerticalGrid() {
    // 7 items in 4 columns: row 0 = [0,1,2,3], row 1 = [4,5,6]
    #expect(SwitcherNavigation.moveVertically(from: 1, down: true, count: 7, columns: 4) == 5)
    #expect(SwitcherNavigation.moveVertically(from: 5, down: false, count: 7, columns: 4) == 1)
    // Column 3 down into shorter bottom row clamps to last item (6).
    #expect(SwitcherNavigation.moveVertically(from: 3, down: true, count: 7, columns: 4) == 6)
    // Wrapping from bottom row down returns to top row.
    #expect(SwitcherNavigation.moveVertically(from: 5, down: true, count: 7, columns: 4) == 1)
    // Wrapping from top row up lands on bottom row (clamped if shorter).
    #expect(SwitcherNavigation.moveVertically(from: 3, down: false, count: 7, columns: 4) == 6)
    // Single row stays put.
    #expect(SwitcherNavigation.moveVertically(from: 2, down: true, count: 3, columns: 4) == 2)
}

// MARK: - SwitcherLayout

@Test("SwitcherLayout keeps cardWidth multiple of 8 and centered rows on the 4 pt grid")
func layoutGridAlignment() {
    let usable = CGSize(width: 1440, height: 820)
    let spec = SwitcherLayout.compute(count: 7, usableSize: usable)
    #expect(Int(spec.cardWidth) % 8 == 0)
    #expect(spec.rows.count == 2)
    #expect(spec.rows[0].count == spec.columns)
    #expect(spec.rows[1].count == 7 - spec.columns)
    #expect(!spec.scrolls)

    // Verify centering offset of shorter final row is a multiple of 4 pt.
    let gap: CGFloat = 8
    let row0Width = CGFloat(spec.rows[0].count) * spec.cardWidth + CGFloat(spec.rows[0].count - 1) * gap
    let row1Width = CGFloat(spec.rows[1].count) * spec.cardWidth + CGFloat(spec.rows[1].count - 1) * gap
    let centeringOffset = (row0Width - row1Width) / 2
    #expect(Int(centeringOffset) % 4 == 0)
}

@Test("SwitcherLayout enables scrolling when many windows exceed usable height")
func layoutScrollsWhenMany() {
    let usable = CGSize(width: 1440, height: 820)
    let spec = SwitcherLayout.compute(count: 24, usableSize: usable)
    #expect(spec.scrolls)
    #expect(spec.panelSize.height <= usable.height * 0.76 + 1)
    #expect(Int(spec.cardWidth) % 8 == 0)
}

// MARK: - SwitcherDisplay

@Test("SwitcherDisplay picks pointer, active window, or main display with main fallback")
func displaySelection() {
    let displays = [
        CGRect(x: 0, y: 0, width: 1440, height: 900),
        CGRect(x: 1440, y: 0, width: 1440, height: 900),
    ]
    let pointerOnSecond = CGPoint(x: 2000, y: 400)
    let activeOnSecond = CGRect(x: 1500, y: 100, width: 800, height: 600)

    #expect(SwitcherDisplay.pick(preference: .pointer, displays: displays, mainIndex: 0,
                                 pointer: pointerOnSecond, activeWindowFrame: nil) == 1)
    #expect(SwitcherDisplay.pick(preference: .activeWindow, displays: displays, mainIndex: 0,
                                 pointer: CGPoint(x: 100, y: 100), activeWindowFrame: activeOnSecond) == 1)
    #expect(SwitcherDisplay.pick(preference: .main, displays: displays, mainIndex: 0,
                                 pointer: pointerOnSecond, activeWindowFrame: activeOnSecond) == 0)
    // Fallback to main when pointer/window is outside known displays.
    #expect(SwitcherDisplay.pick(preference: .pointer, displays: displays, mainIndex: 0,
                                 pointer: CGPoint(x: -500, y: -500), activeWindowFrame: nil) == 0)
}

@Test("SwitcherLayout scaled metrics stay on the 8 pt width / 4 pt height grid across 75%-200%")
func layoutScaling() {
    for scale in [0.75, 1.0, 1.37, 1.5, 2.0] {
        let width = SwitcherLayout.scaledCardWidth(by: scale)
        let thumb = SwitcherLayout.scaledThumbHeight(by: scale)
        let cardHeight = 48 + thumb
        #expect(Int(width) % 8 == 0)
        #expect(Int(thumb) % 4 == 0)
        #expect(Int(cardHeight) % 4 == 0)

        let metrics = SwitcherLayout.Metrics(idealCardWidth: width, cardHeight: cardHeight)
        let spec = SwitcherLayout.compute(count: 8, usableSize: CGSize(width: 1440, height: 820), metrics: metrics)
        #expect(Int(spec.cardWidth) % 8 == 0)
        #expect(spec.panelSize.width <= 1440 * metrics.maxWidthFraction + 1)
        #expect(spec.panelSize.height <= 820 * metrics.maxHeightFraction + 1)
    }

    // At 100%, defaults match Windows 11 values exactly; at 150%, cards scale 1.5x.
    #expect(SwitcherLayout.scaledCardWidth(by: 1.0) == 240)
    #expect(SwitcherLayout.scaledThumbHeight(by: 1.0) == 144)
    #expect(SwitcherLayout.scaledCardWidth(by: 1.5) == 360)
    #expect(SwitcherLayout.scaledThumbHeight(by: 1.5) == 216)

    // Even a single card at 200% clamps cleanly on a narrow display.
    let bigMetrics = SwitcherLayout.Metrics(idealCardWidth: SwitcherLayout.scaledCardWidth(by: 2.0),
                                            cardHeight: 48 + SwitcherLayout.scaledThumbHeight(by: 2.0))
    let narrow = SwitcherLayout.compute(count: 1, usableSize: CGSize(width: 480, height: 600), metrics: bigMetrics)
    #expect(narrow.panelSize.width <= 480)
    #expect(Int(narrow.cardWidth) % 8 == 0)
}
