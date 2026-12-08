import ApplicationServices
import Darwin

/// Makes an app active through one of its windows, the way a click on that
/// window does: only that window comes forward, and it becomes the key
/// window. The app's other windows stay behind whatever covers them.
///
/// Public API cannot do this. `NSRunningApplication.activate()` brings the
/// app's key window forward too, and `AXFrontmost` brings every window, as a
/// Dock click does. So this uses the WindowServer's own calls, as window
/// switchers do, looked up at run time so a macOS that drops them falls
/// back to the public way.
nonisolated enum FrontWindow {
    private typealias ProcessForPID = @convention(c) (pid_t, UnsafeMutablePointer<ProcessSerialNumber>) -> OSStatus
    private typealias SetFrontProcess = @convention(c) (UnsafeMutablePointer<ProcessSerialNumber>, CGWindowID, UInt32) -> CGError
    private typealias PostEventRecord = @convention(c) (UnsafeMutablePointer<ProcessSerialNumber>, UnsafeMutablePointer<UInt8>) -> CGError

    private struct Calls: @unchecked Sendable {
        let processForPID: ProcessForPID
        let setFrontProcess: SetFrontProcess
        let postEventRecord: PostEventRecord
    }

    private static let calls: Calls? = {
        guard let services = dlopen("/System/Library/Frameworks/ApplicationServices.framework/ApplicationServices", RTLD_LAZY),
              let skyLight = dlopen("/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight", RTLD_LAZY),
              let processForPID = dlsym(services, "GetProcessForPID"),
              let setFront = dlsym(skyLight, "_SLPSSetFrontProcessWithOptions"),
              let post = dlsym(skyLight, "SLPSPostEventRecordTo") else { return nil }
        return Calls(processForPID: unsafeBitCast(processForPID, to: ProcessForPID.self),
                     setFrontProcess: unsafeBitCast(setFront, to: SetFrontProcess.self),
                     postEventRecord: unsafeBitCast(post, to: PostEventRecord.self))
    }()

    /// The activation counts as the person's own, as a click would.
    private static let userGenerated: UInt32 = 0x200

    /// False when the calls are missing or the WindowServer refused.
    static func activate(_ id: CGWindowID, pid: pid_t) -> Bool {
        guard let calls else { return false }
        var process = ProcessSerialNumber()
        guard calls.processForPID(pid, &process) == noErr,
              calls.setFrontProcess(&process, id, userGenerated) == .success else { return false }
        makeKey(id, process: &process, calls: calls)
        return true
    }

    /// Sends the app the two events a click on the window's title bar would,
    /// so the window takes keyboard focus.
    private static func makeKey(_ id: CGWindowID, process: inout ProcessSerialNumber, calls: Calls) {
        var bytes = [UInt8](repeating: 0, count: 0xF8)
        bytes[0x04] = 0xF8
        bytes[0x3A] = 0x10
        withUnsafeBytes(of: id) { window in
            for (offset, byte) in window.enumerated() { bytes[0x3C + offset] = byte }
        }
        for offset in 0x20..<0x30 { bytes[offset] = 0xFF }
        for phase: UInt8 in [0x01, 0x02] {
            bytes[0x08] = phase
            _ = calls.postEventRecord(&process, &bytes)
        }
    }
}
