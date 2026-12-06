import AppKit

/// What Start's account and power buttons ask the Mac to do.
enum SystemCommand: String, CaseIterable {
    case lock, signOut, accountSettings, sleep, shutDown, restart

    /// Windows 11's names, in sentence case.
    var title: String {
        switch self {
        case .lock: "Lock"
        case .signOut: "Sign out"
        case .accountSettings: "Change account settings"
        case .sleep: "Sleep"
        case .shutDown: "Shut down"
        case .restart: "Restart"
        }
    }

    var symbol: String {
        switch self {
        case .lock: "lock"
        case .signOut: "rectangle.portrait.and.arrow.right"
        case .accountSettings: "person.crop.circle"
        case .sleep: "moon"
        case .shutDown: "power"
        case .restart: "arrow.clockwise"
        }
    }
}

/// What Start does outside WindifyBar. The self-test swaps in a recorder.
protocol SystemActing: AnyObject {
    /// False when macOS did not let WindifyBar send the command.
    func perform(_ command: SystemCommand) async -> Bool
    func open(file path: String)
    func reveal(file path: String)
}

final class LiveSystemActions: SystemActing {
    func perform(_ command: SystemCommand) async -> Bool {
        switch command {
        case .lock:
            return await Self.lock()
        case .accountSettings:
            if let url = URL(string: "x-apple.systempreferences:com.apple.Users-Groups-Settings.extension") {
                NSWorkspace.shared.open(url)
            }
            return true
        case .sleep:
            return await Self.run("/usr/bin/pmset", ["sleepnow"])
        // These three show the Mac's own confirmation, so open documents are never lost.
        case .signOut:
            return await Self.askLoginWindow(kAELogOut)
        case .restart:
            return await Self.askLoginWindow(kAEShowRestartDialog)
        case .shutDown:
            return await Self.askLoginWindow(kAEShowShutdownDialog)
        }
    }

    func open(file path: String) {
        NSWorkspace.shared.open(URL(fileURLWithPath: path))
    }

    func reveal(file path: String) {
        NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: path)])
    }

    /// The lock screen at once, as Control-Command-Q does. macOS has no
    /// public call for it; when the private one is gone, the display sleeps.
    @concurrent nonisolated private static func lock() async -> Bool {
        typealias Lock = @convention(c) () -> Int32
        if let handle = dlopen("/System/Library/PrivateFrameworks/login.framework/Versions/Current/login", RTLD_LAZY),
           let symbol = dlsym(handle, "SACLockScreenImmediate") {
            return unsafeBitCast(symbol, to: Lock.self)() == 0
        }
        return await run("/usr/bin/pmset", ["displaysleepnow"])
    }

    @concurrent nonisolated private static func run(_ tool: String, _ arguments: [String]) async -> Bool {
        let task = Process()
        task.executableURL = URL(fileURLWithPath: tool)
        task.arguments = arguments
        do {
            try task.run()
            task.waitUntilExit()
            return task.terminationStatus == 0
        } catch {
            return false
        }
    }

    /// Log out, restart, and shut down are requests to the login window. Off
    /// the main thread: the first one can wait on a permission prompt.
    @concurrent nonisolated private static func askLoginWindow(_ id: AEEventID) async -> Bool {
        let target = NSAppleEventDescriptor(bundleIdentifier: "com.apple.loginwindow")
        let event = NSAppleEventDescriptor(eventClass: kCoreEventClass, eventID: id, targetDescriptor: target,
                                           returnID: AEReturnID(kAutoGenerateReturnID), transactionID: AETransactionID(kAnyTransactionID))
        do {
            _ = try event.sendEvent(options: .noReply, timeout: 5)
            return true
        } catch {
            return false
        }
    }
}

/// Records what Start asked for, in place of locking or restarting the Mac.
final class RecordingSystemActions: SystemActing {
    private(set) var log: [String] = []
    var isAllowed = true

    func perform(_ command: SystemCommand) async -> Bool {
        log.append(command.rawValue)
        return isAllowed
    }

    func open(file path: String) { log.append("open \(path)") }
    func reveal(file path: String) { log.append("reveal \(path)") }
}
