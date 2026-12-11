import AppKit
import SwiftUI

/// A resizable window around a SwiftUI view with a sidebar, for an app with no scenes of its own.
final class AuxWindow<Content: View> {
    /// Read when the window opens; SwiftUI's navigation title takes over after.
    private let title: () -> String
    private let content: () -> Content
    private(set) var window: NSWindow?

    /// The size the window opens at; it can be resized from there.
    private let size: NSSize

    init(title: @escaping @autoclosure () -> String, size: NSSize, @ViewBuilder content: @escaping () -> Content) {
        self.title = title
        self.size = size
        self.content = content
    }

    func show() {
        if window == nil {
            let host = NSHostingController(rootView: content())
            // The page title and the sidebar's toolbar come from SwiftUI.
            host.sceneBridgingOptions = [.toolbars, .title]
            host.sizingOptions = [.minSize]
            let window = NSWindow(contentViewController: host)
            window.title = title()
            window.styleMask = [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView]
            window.toolbarStyle = .unified
            window.isReleasedWhenClosed = false
            window.setContentSize(size)
            window.center()
            self.window = window
        }
        window?.bringToFront()
    }
}
