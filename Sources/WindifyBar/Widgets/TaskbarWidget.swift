import SwiftUI

/// One widget. To add a widget, write a class that conforms to this in its
/// own file and add it to `WidgetRegistry.make`. Nothing else changes: the
/// taskbar, the widget drawer, popups, dragging, saving, and the Permissions
/// window all work through this protocol.
protocol TaskbarWidget: AnyObject {
    /// The name the placed list is saved under. Never change it once shipped.
    var id: String { get }
    /// Shown in the widget drawer and read by VoiceOver.
    var name: String { get }
    /// One line in the widget drawer on what the widget does.
    var summary: String { get }
    /// The widget's width on the taskbar now. Use `Win11` sizes, so it follows the Size setting.
    var width: CGFloat { get }
    /// The widget as it shows on the taskbar, `Win11.cell` high.
    var face: AnyView { get }
    /// What opens above the widget, or nil for a widget without a popup.
    /// Open it from the face with `WidgetStore.toggle(_:)`.
    var popup: AnyView? { get }
    /// A permission the widget needs, listed in the Permissions window.
    var permission: WidgetPermission? { get }
    /// True while a placed widget has nothing to show and wants no room on
    /// the taskbar. It still shows while the widget drawer is open.
    var isHidden: Bool { get }
    /// The widget's own rows for the Widgets section of Taskbar Settings, or nil for none.
    var settings: AnyView? { get }
    /// True while the widget is on the taskbar or shown in the drawer. Timers
    /// and polling run only then.
    func setLive(_ live: Bool)
    /// The widget's popup opened or closed.
    func popupChanged(open: Bool)
}

extension TaskbarWidget {
    var popup: AnyView? { nil }
    var permission: WidgetPermission? { nil }
    var isHidden: Bool { false }
    var settings: AnyView? { nil }
    func setLive(_ live: Bool) {}
    func popupChanged(open: Bool) {}
}

/// One row of the Permissions window that belongs to a widget.
struct WidgetPermission {
    var title: String
    var symbol: String
    var allowed: Bool
    var yes: String
    var no: String
    /// The button that asks, such as "Allow…" or "Open System Settings".
    var button: String
    var ask: () -> Void
}

/// What a widget may ask of the taskbar.
struct WidgetHost {
    /// Focus, restore, or open an app by its bundle id.
    var bringForward: (String) -> Void = { _ in }
}

/// Every widget this version has. The order is the order in the widget drawer.
enum WidgetRegistry {
    static func make(host: WidgetHost) -> [any TaskbarWidget] {
        [ClockWidget(), MediaWidget(host: host)]
    }
}
