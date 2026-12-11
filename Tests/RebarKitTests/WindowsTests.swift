import Foundation
import Testing
import RebarKit

@Test("QuitTimer quits an app once its last window has been gone for the grace period, and only once")
func quitTimerGracePeriodAndOnce() {
    var timer = QuitTimer()
    let t0 = Date(timeIntervalSinceReferenceDate: 1000)

    // App 10 has never shown a window: ignored.
    #expect(timer.step(now: t0, running: [10], windowsHere: [:], windowsElsewhere: [:], kept: [], enabled: true)
            == .init(quit: [], lookAgain: false))

    // App 10 shows a window.
    #expect(timer.step(now: t0.addingTimeInterval(1), running: [10], windowsHere: [10: 1], windowsElsewhere: [:], kept: [], enabled: true)
            == .init(quit: [], lookAgain: false))

    // Window closes at t=2: timer starts and asks to look again.
    #expect(timer.step(now: t0.addingTimeInterval(2), running: [10], windowsHere: [:], windowsElsewhere: [:], kept: [], enabled: true)
            == .init(quit: [], lookAgain: true))

    // Still inside the grace period at t=4.9.
    #expect(timer.step(now: t0.addingTimeInterval(4.9), running: [10], windowsHere: [:], windowsElsewhere: [:], kept: [], enabled: true)
            == .init(quit: [], lookAgain: true))

    // Grace period expires at t=5.0: quit once, no further scan needed.
    #expect(timer.step(now: t0.addingTimeInterval(5.0), running: [10], windowsHere: [:], windowsElsewhere: [:], kept: [], enabled: true)
            == .init(quit: [10], lookAgain: false))

    // App stays open (e.g. unsaved document sheet): not asked to quit a second time.
    #expect(timer.step(now: t0.addingTimeInterval(10.0), running: [10], windowsHere: [:], windowsElsewhere: [:], kept: [], enabled: true)
            == .init(quit: [], lookAgain: false))
}

@Test("QuitTimer resets when a window reopens before the grace period ends")
func quitTimerResetsOnReopen() {
    var timer = QuitTimer()
    let t0 = Date(timeIntervalSinceReferenceDate: 2000)

    _ = timer.step(now: t0, running: [10], windowsHere: [10: 1], windowsElsewhere: [:], kept: [], enabled: true)
    #expect(timer.step(now: t0.addingTimeInterval(1), running: [10], windowsHere: [:], windowsElsewhere: [:], kept: [], enabled: true)
            == .init(quit: [], lookAgain: true))

    // Reopens at t=3: cancels the pending quit.
    #expect(timer.step(now: t0.addingTimeInterval(3), running: [10], windowsHere: [10: 1], windowsElsewhere: [:], kept: [], enabled: true)
            == .init(quit: [], lookAgain: false))

    // Closes again at t=4: needs a full grace period from t=4, not t=1.
    #expect(timer.step(now: t0.addingTimeInterval(4), running: [10], windowsHere: [:], windowsElsewhere: [:], kept: [], enabled: true)
            == .init(quit: [], lookAgain: true))
    #expect(timer.step(now: t0.addingTimeInterval(6.9), running: [10], windowsHere: [:], windowsElsewhere: [:], kept: [], enabled: true)
            == .init(quit: [], lookAgain: true))
    #expect(timer.step(now: t0.addingTimeInterval(7.0), running: [10], windowsHere: [:], windowsElsewhere: [:], kept: [], enabled: true)
            == .init(quit: [10], lookAgain: false))
}

@Test("QuitTimer does not quit an app with a window on another Space and resets its timer")
func quitTimerWindowElsewhere() {
    var timer = QuitTimer()
    let t0 = Date(timeIntervalSinceReferenceDate: 3000)

    _ = timer.step(now: t0, running: [10], windowsHere: [10: 1], windowsElsewhere: [:], kept: [], enabled: true)
    // Appears empty briefly at t=1.
    #expect(timer.step(now: t0.addingTimeInterval(1), running: [10], windowsHere: [:], windowsElsewhere: [:], kept: [], enabled: true)
            == .init(quit: [], lookAgain: true))
    // Found on another Space at t=2: timer clears and no follow-up scan is needed.
    #expect(timer.step(now: t0.addingTimeInterval(2), running: [10], windowsHere: [:], windowsElsewhere: [10: 1], kept: [], enabled: true)
            == .init(quit: [], lookAgain: false))
    // Closes on the other Space at t=10: starts a fresh grace period.
    #expect(timer.step(now: t0.addingTimeInterval(10), running: [10], windowsHere: [:], windowsElsewhere: [:], kept: [], enabled: true)
            == .init(quit: [], lookAgain: true))
    #expect(timer.step(now: t0.addingTimeInterval(13), running: [10], windowsHere: [:], windowsElsewhere: [:], kept: [], enabled: true)
            == .init(quit: [10], lookAgain: false))
}

@Test("QuitTimer spares kept apps without scheduling follow-up scans")
func quitTimerKeptRunning() {
    var timer = QuitTimer()
    let t0 = Date(timeIntervalSinceReferenceDate: 4000)

    _ = timer.step(now: t0, running: [10, 20], windowsHere: [10: 1, 20: 1], windowsElsewhere: [:], kept: [10], enabled: true)
    #expect(timer.step(now: t0.addingTimeInterval(1), running: [10, 20], windowsHere: [20: 1], windowsElsewhere: [:], kept: [10], enabled: true)
            == .init(quit: [], lookAgain: false))
    #expect(timer.step(now: t0.addingTimeInterval(10), running: [10, 20], windowsHere: [20: 1], windowsElsewhere: [:], kept: [10], enabled: true)
            == .init(quit: [], lookAgain: false))
}

@Test("QuitTimer clears pending timers when disabled while still remembering apps that had windows")
func quitTimerToggledOff() {
    var timer = QuitTimer()
    let t0 = Date(timeIntervalSinceReferenceDate: 5000)

    // App 10 opens a window while quit-on-last-window is off.
    #expect(timer.step(now: t0, running: [10], windowsHere: [10: 1], windowsElsewhere: [:], kept: [], enabled: false)
            == .init(quit: [], lookAgain: false))

    // Enabled at t=1 and window closes: timer starts.
    #expect(timer.step(now: t0.addingTimeInterval(1), running: [10], windowsHere: [:], windowsElsewhere: [:], kept: [], enabled: true)
            == .init(quit: [], lookAgain: true))

    // Disabled at t=2: timer clears.
    #expect(timer.step(now: t0.addingTimeInterval(2), running: [10], windowsHere: [:], windowsElsewhere: [:], kept: [], enabled: false)
            == .init(quit: [], lookAgain: false))

    // Re-enabled at t=10: starts fresh rather than quitting immediately from t=1.
    #expect(timer.step(now: t0.addingTimeInterval(10), running: [10], windowsHere: [:], windowsElsewhere: [:], kept: [], enabled: true)
            == .init(quit: [], lookAgain: true))
    #expect(timer.step(now: t0.addingTimeInterval(13), running: [10], windowsHere: [:], windowsElsewhere: [:], kept: [], enabled: true)
            == .init(quit: [10], lookAgain: false))
}

@Test("QuitTimer forgets apps that exited so a reused pid starts clean")
func quitTimerForgetsExitedApps() {
    var timer = QuitTimer()
    let t0 = Date(timeIntervalSinceReferenceDate: 6000)

    _ = timer.step(now: t0, running: [10], windowsHere: [10: 1], windowsElsewhere: [:], kept: [], enabled: true)
    _ = timer.step(now: t0.addingTimeInterval(1), running: [10], windowsHere: [:], windowsElsewhere: [:], kept: [], enabled: true)
    // Process 10 exits.
    #expect(timer.step(now: t0.addingTimeInterval(2), running: [], windowsHere: [:], windowsElsewhere: [:], kept: [], enabled: true)
            == .init(quit: [], lookAgain: false))
    // A new process with pid 10 starts with no window yet: not quit.
    #expect(timer.step(now: t0.addingTimeInterval(10), running: [10], windowsHere: [:], windowsElsewhere: [:], kept: [], enabled: true)
            == .init(quit: [], lookAgain: false))
}
