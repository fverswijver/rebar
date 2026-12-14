import AppKit
import SwiftData
import RebarKit

/// Self-test for agents: runs the taskbar's real model on sample windows and
/// a test store, prints PASS or FAIL per check, and quits with 0 or 1.
///   APP_STORE=/tmp/Rebar-self.store ~/Applications/Rebar.app/Contents/MacOS/Rebar --selftest
/// (tools/selftest.sh does this.) Clicks are recorded, never sent to real windows.
enum SelfTest {
    struct Rig {
        let model: TaskbarModel
        let pins: PinStore
        let actions: RecordingActions
        let flyout: FlyoutController
        let switcher: SwitcherController
        let taskbar: TaskbarController
        let menus: MenuController
        let widgets: WidgetStore
        let popups: WidgetPopups
        let start: StartController
        let own: OwnWindows
    }

    static var requested: Bool { CommandLine.arguments.contains("--selftest") }
    /// Read by AppDelegate.applicationWillTerminate.
    static var exitCode: Int32 = 0
    private static var failures = 0
    private static var count = 0
    static let restartPins = ["com.apple.Notes", "com.apple.finder", "com.apple.mail"]
    static let startPins = ["com.apple.Safari", "com.apple.mail", "com.apple.Notes"]

    static func runIfRequested(_ makeRig: () -> Rig?) {
        guard requested else { return }
        // Print each line at once, so a crash keeps the lines before it.
        setvbuf(stdout, nil, _IOLBF, 0)
        guard Store.isOverridden, let rig = makeRig() else {
            print("SELFTEST refused: set APP_STORE to a file in /tmp")
            finish(code: 1)
            return
        }
        // Second run of tools/selftest.sh: the pin the first run left must still be there.
        if CommandLine.arguments.contains("--after-restart") {
            testAfterRestart(rig)
            reportAndFinish()
            return
        }
        Task {
            try? await Task.sleep(for: .seconds(0.5))
            await testTaskbar(rig)
            await testWidgets(rig)
            await testStart(rig)
            await testOwnWindows(rig)
            await testMenus(rig)
            await testOverlays(rig)
            await testSwitcher(rig)
            testVersion()
            await testTransparency(rig)
            await testSettings(rig)
            reportAndFinish()
        }
    }

    static func check(_ name: String, _ ok: Bool, _ detail: String = "") {
        count += 1
        if !ok { failures += 1 }
        print(ok ? "PASS \(name)" : "FAIL \(name)\(detail.isEmpty ? "" : ": \(detail)")")
    }

    private static func reportAndFinish() {
        print(failures == 0 ? "SELFTEST PASS \(count) checks" : "SELFTEST FAIL \(failures) of \(count) checks")
        finish(code: failures == 0 ? 0 : 1)
    }

    /// Quits through NSApp.terminate, never exit(), and closes sheets first:
    /// an open sheet refuses terminate, and the run would wait forever.
    static func finish(code: Int32) {
        exitCode = code
        for window in NSApp.windows { if let sheet = window.attachedSheet { window.endSheet(sheet) } }
        NSApp.terminate(nil)
    }
}
