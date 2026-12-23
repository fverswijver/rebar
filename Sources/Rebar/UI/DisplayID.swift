import AppKit

extension NSScreen {
    /// The display's id, as Quartz and `BarDisplay` know it.
    var displayID: CGDirectDisplayID? {
        (deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value
    }
}
