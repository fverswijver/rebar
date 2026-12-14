import AppKit
import ApplicationServices
import RebarKit

/// Chromium browser profile scraping and menu switching over Accessibility.
/// Every helper runs on `WindowScanner.queue`.
nonisolated extension WindowScanner {
    /// Chooses a browser profile in the browser's menu bar, which opens or
    /// brings forward a window in it. Tries `tries` times, a quarter of a
    /// second apart, while a starting browser builds its menus.
    func chooseProfile(pid: pid_t, label: String, labels: [String], tries: Int,
                       completion: @escaping @Sendable (Bool) -> Void) {
        queue.async { [self] in
            let app = AXUIElementCreateApplication(pid)
            AXUIElementSetMessagingTimeout(app, 0.5)
            let menus: [[AXUIElement]] = (child(app, kAXMenuBarAttribute).flatMap { value($0, kAXChildrenAttribute) as [AXUIElement]? } ?? [])
                .map { menu in
                    let list = (value(menu, kAXChildrenAttribute) as [AXUIElement]?)?.first
                    return list.flatMap { value($0, kAXChildrenAttribute) as [AXUIElement]? } ?? []
                }
            let titles = menus.map { $0.map { value($0, kAXTitleAttribute) ?? "" } }
            if let found = BrowserProfiles.menuItem(for: label, labels: labels, menus: titles) {
                return completion(AXUIElementPerformAction(menus[found.menu][found.item], kAXPressAction as CFString) == .success)
            }
            guard tries > 1 else { return completion(false) }
            queue.asyncAfter(deadline: .now() + 0.25) { [self] in
                chooseProfile(pid: pid, label: label, labels: labels, tries: tries - 1, completion: completion)
            }
        }
    }

    /// The browser's front window and where it shows its profile picture, in
    /// the window's own points (origin at its top left). Nil when the browser
    /// has no focused window or the window has no profile button.
    func frontProfilePicture(pid: pid_t, completion: @escaping @Sendable ((window: CGWindowID, rect: CGRect)?) -> Void) {
        queue.async { [self] in
            let app = AXUIElementCreateApplication(pid)
            AXUIElementSetMessagingTimeout(app, 0.5)
            var id: CGWindowID = 0
            guard let window: AXUIElement = element(app, kAXFocusedWindowAttribute),
                  _AXUIElementGetWindow(window, &id) == .success, id != 0,
                  let windowFrame = frame(window) else { return completion(nil) }
            var visited = 0
            func find(_ element: AXUIElement, depth: Int) -> AXUIElement? {
                visited += 1
                guard depth < 14, visited < 600 else { return nil }
                if BrowserProfiles.isProfileButton(classes: value(element, "AXDOMClassList") ?? []) { return element }
                let role: String = value(element, kAXRoleAttribute) ?? ""
                if role == "AXWebArea" || role == kAXTabGroupRole { return nil }
                for child: AXUIElement in value(element, kAXChildrenAttribute) ?? [] {
                    if let found = find(child, depth: depth + 1) { return found }
                }
                return nil
            }
            guard let button = find(window, depth: 0), let buttonFrame = frame(button) else { return completion(nil) }
            let local = buttonFrame.offsetBy(dx: -windowFrame.minX, dy: -windowFrame.minY)
            completion((id, BrowserProfiles.pictureRect(in: local)))
        }
    }

    /// The window's browser profile: read from its toolbar until found, a
    /// few scans at most, then kept until the window closes.
    func profile(of window: AXUIElement, id: CGWindowID) -> String? {
        if let known = profiles[id] { return known }
        let tries = profileTries[id, default: 0]
        guard BrowserProfiles.shouldRead(known: false, tries: tries) else { return nil }
        profileTries[id] = tries + 1
        let found = toolbarButtons(window).flatMap(BrowserProfiles.profile(in:))
        profiles[id] = found
        return found
    }

    /// Menu-bar lines for `--windows` on a browser with profiles.
    func describeProfileMenus(of app: AXUIElement) -> [String] {
        guard let bar: AXUIElement = child(app, kAXMenuBarAttribute) else { return [] }
        var lines: [String] = []
        for menu: AXUIElement in value(bar, kAXChildrenAttribute) ?? [] {
            let title: String = value(menu, kAXTitleAttribute) ?? ""
            let list = (value(menu, kAXChildrenAttribute) as [AXUIElement]?)?.first
            let items: [String] = (list.flatMap { value($0, kAXChildrenAttribute) as [AXUIElement]? } ?? [])
                .map { value($0, kAXTitleAttribute) ?? "" }
            lines.append("\tmenu\t\(title)\t\(items.count) items" + (items.count <= 12 ? ": " + items.joined(separator: " | ") : ""))
        }
        return lines
    }

    /// Profile and toolbar lines for `--windows` on a standard browser window.
    func describeProfile(of window: AXUIElement) -> [String] {
        let buttons = toolbarButtons(window)
        return [
            "\t\tprofile\t" + (buttons.flatMap(BrowserProfiles.profile(in:)) ?? "none"),
            "\t\ttoolbar\t" + (buttons.map(Self.describe) ?? "none found"),
        ]
    }

    /// One line for `--windows`: each button's label, role, and view classes.
    private static func describe(_ buttons: [ToolbarButton]) -> String {
        buttons.map { button in
            let label = button.label.replacingOccurrences(of: "\n", with: " ")
            return "[\(label) {\(([button.role] + button.classes).joined(separator: " "))}]"
        }.joined(separator: " · ")
    }

    /// The buttons of a browser window's toolbars, nil when it has none.
    /// Never reads tabs, page content, or the address field's value: only
    /// the labels and view classes of buttons.
    private func toolbarButtons(_ window: AXUIElement) -> [ToolbarButton]? {
        var toolbars: [AXUIElement] = []
        var visited = 0
        func find(_ element: AXUIElement, depth: Int) {
            visited += 1
            guard depth < 12, visited < 400 else { return }
            let role: String = value(element, kAXRoleAttribute) ?? ""
            if role == kAXToolbarRole { return toolbars.append(element) }
            if role == "AXWebArea" || role == kAXTabGroupRole { return }
            for child: AXUIElement in value(element, kAXChildrenAttribute) ?? [] { find(child, depth: depth + 1) }
        }
        find(window, depth: 0)
        guard !toolbars.isEmpty else { return nil }
        var buttons: [ToolbarButton] = []
        func collect(_ element: AXUIElement, depth: Int) {
            guard depth < 8 else { return }
            let role: String = value(element, kAXRoleAttribute) ?? ""
            if role == "AXWebArea" || role == kAXTextFieldRole || role == kAXTabGroupRole { return }
            if [kAXButtonRole, kAXPopUpButtonRole, kAXMenuButtonRole].contains(role) {
                let label = [kAXDescriptionAttribute, kAXTitleAttribute]
                    .compactMap { value(element, $0) as String? }.first { !$0.isEmpty } ?? ""
                buttons.append(ToolbarButton(role: role, classes: value(element, "AXDOMClassList") ?? [], label: label))
            }
            for child: AXUIElement in value(element, kAXChildrenAttribute) ?? [] { collect(child, depth: depth + 1) }
        }
        for toolbar in toolbars { collect(toolbar, depth: 0) }
        return buttons
    }
}
