import AppKit
import Observation
import SwiftUI
import RebarKit

/// One line of a Rebar menu: a heading, a separator, or a row that does something.
struct MenuItem: Identifiable {
    enum Kind {
        case heading(String)
        case separator
        case row(MenuRow)
    }

    let id: String
    let kind: Kind

    var row: MenuRow? {
        if case .row(let row) = kind { return row }
        return nil
    }

    static func heading(_ title: String) -> MenuItem { MenuItem(id: "heading/\(title)", kind: .heading(title)) }
    static func separator(_ id: String) -> MenuItem { MenuItem(id: "separator/\(id)", kind: .separator) }
    static func row(_ row: MenuRow) -> MenuItem { MenuItem(id: row.id, kind: .row(row)) }
}

struct MenuRow {
    enum Picture {
        case symbol(String)
        case app(String)
    }

    let id: String
    let title: String
    var picture: Picture?
    /// A browser profile's mark on the app's icon.
    var mark: TaskbarModel.ProfileMark?
    /// Window titles are cut in the middle, so both ends stay readable.
    var truncation: Text.TruncationMode = .tail
    var action: () -> Void
    /// The second menu beside this row (S-084), opened by a right-click, the chevron, or Right.
    var more: [MenuItem] = []
}

/// The rows of the open menu and which one is highlighted, for the view.
@Observable
final class MenuState {
    var highlighted: String?
    /// The highlight is in the second menu, beside the row that owns it.
    var inMore = false
}

/// Rebar's menus, drawn like Windows 11: one panel above the taskbar that
/// shows the taskbar menu, an app icon's jump list, or a widget's menu
/// (S-081 to S-085). It takes the keyboard while open without making Rebar
/// the active app, and lets go of it when it closes.
@Observable
final class MenuController {
    enum Target: Equatable {
        case taskbar(UInt32)
        /// An app icon: its id (an app, or an app and profile) and its display.
        case app(String, UInt32)
        case widget(String)
    }

    let state = MenuState()
    @ObservationIgnored let panel = MenuPanel()
    private(set) var target: Target?
    private(set) var items: [MenuItem] = []
    /// The open second menu and the row it belongs to.
    private(set) var more: [MenuItem] = []
    private(set) var moreOwner: String?
    private(set) var moreOnLeft = false
    var isOpen: Bool { target != nil }

    /// What each menu holds, set up by `MenuContents`.
    @ObservationIgnored var build: (Target) -> [MenuItem] = { _ in [] }
    /// Closes the thumbnail picker, popups, and Start: one Rebar menu or popup at a time.
    @ObservationIgnored var willOpen: () -> Void = {}
    /// Row frames in the panel's own coordinates (origin top left), for letting go over a row.
    @ObservationIgnored var rowFrames: [String: CGRect] = [:]

    @ObservationIgnored private var host: NSHostingView<MenuView>!
    @ObservationIgnored private var mainLeft: CGFloat = 0
    @ObservationIgnored private var mainWidth: CGFloat = 0
    @ObservationIgnored private var barTop: CGFloat = 0
    @ObservationIgnored private var screen = CGRect.zero
    @ObservationIgnored private var pressed: (time: TimeInterval, point: CGPoint)?
    @ObservationIgnored private var monitors: [Any] = []
    @ObservationIgnored private var hoverTask: Task<Void, Never>?

    init() {
        host = NSHostingView(rootView: MenuView(menu: self, items: [], more: [], moreOwner: nil, moreOnLeft: false))
        // The view reports its size, and the panel is set to it; the panel never resizes itself.
        host.sizingOptions = [.intrinsicContentSize]
        panel.contentView = host
        panel.onKey = { [weak self] event in self?.handle(event) }
        panel.onResign = { [weak self] in self?.close() }
        // Test runs must not react to the real mouse and keyboard of whoever is using the Mac.
        guard !Store.isOverridden else { return }
        if let outside = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown], handler: { [weak self] _ in
            MainActor.assumeIsolated { self?.close() }
        }) { monitors.append(outside) }
        // A left click in another of Rebar's windows, such as the taskbar, closes the menu.
        if let inside = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .otherMouseDown], handler: { [weak self] event in
            if let self, self.isOpen, event.window !== self.panel { self.close() }
            return event
        }) { monitors.append(inside) }
    }

    // MARK: - Opening and closing

    /// Opens a menu centered on `x`, above the taskbar whose frame is `bar`.
    /// Opening the menu already open closes it, as a second right-click does.
    func open(_ next: Target, centeredOn x: CGFloat, above bar: CGRect) {
        if target == next {
            close()
            return
        }
        willOpen()
        panel.alphaValue = 1
        target = next
        items = build(next)
        more = []
        moreOwner = nil
        moreOnLeft = false
        state.highlighted = nil
        state.inMore = false
        pressed = (ProcessInfo.processInfo.systemUptime, NSEvent.mouseLocation)
        barTop = bar.maxY
        screen = NSScreen.screens.first { $0.frame.intersects(bar) }?.frame ?? NSScreen.screens.first?.frame ?? bar
        refresh()
        mainWidth = host.fittingSize.width
        mainLeft = min(max(x - mainWidth / 2, screen.minX + Win11.flyoutGap), screen.maxX - Win11.flyoutGap - mainWidth)
        place()
        panel.appearance = TaskbarSettings.shared.appearance.nsAppearance
        panel.orderFrontRegardless()
        guard !Store.isOverridden else { return }
        // A key panel that never activates Rebar: the keyboard comes here, the active app stays active.
        // Taking the keyboard is a round trip to the window server of some 17 ms, so it
        // happens just after the menu's first frame is on screen, not before.
        let opened = next
        DispatchQueue.main.asyncAfter(deadline: .now() + Win11.menuKeyDelay) { [weak self] in
            guard let self, self.target == opened, self.panel.isVisible else { return }
            self.panel.makeKey()
        }
    }

    /// Lays out and shows the panel once, unseen, right after launch, so the
    /// first right-click finds it ready instead of building it.
    func warmUp() {
        // Every kind of line once: a heading, window rows, an app's icon and name with its chevron, and separators.
        var app = MenuRow(id: "warm/app", title: "Finder", picture: .app("com.apple.finder")) {}
        app.more = [.row(MenuRow(id: "warm/more", title: "Quit", picture: .symbol("power")) {})]
        items = [.heading("Windows"),
                 .row(MenuRow(id: "warm/window", title: "Window", picture: .symbol("macwindow"), truncation: .middle) {}),
                 .separator("warm"), .row(app)] + build(.taskbar(0))
        refresh()
        place()
        panel.alphaValue = 0
        panel.orderFrontRegardless()
        // One frame drawn for real, then away: the blur and the rows are ready for the first right-click.
        DispatchQueue.main.asyncAfter(deadline: .now() + Win11.popupFade) { [weak self] in
            guard let self, self.target == nil else { return }
            self.panel.orderOut(nil)
            self.panel.alphaValue = 1
            self.items = []
            self.refresh()
        }
    }

    func close() {
        hoverTask?.cancel()
        hoverTask = nil
        guard target != nil else { return }
        target = nil
        items = []
        more = []
        moreOwner = nil
        state.highlighted = nil
        state.inMore = false
        pressed = nil
        rowFrames = [:]
        panel.orderOut(nil)
    }

    /// Runs a row's action after the menu has closed, so the app it brings forward gets the keyboard.
    /// A row with a second menu opens it instead, and moves the highlight into it.
    func choose(_ id: String) {
        guard let row = (items + more).first(where: { $0.id == id })?.row else { return }
        if !row.more.isEmpty {
            if moreOwner != id { openMore(for: id) }
            state.inMore = true
            state.highlighted = more.first { $0.row != nil }?.id
            return
        }
        close()
        row.action()
    }

    // MARK: - The second menu

    func toggleMore(for id: String) {
        if moreOwner == id { closeMore() } else { openMore(for: id) }
    }

    func openMore(for id: String) {
        guard let row = items.first(where: { $0.id == id })?.row, !row.more.isEmpty else { return }
        more = row.more
        moreOwner = id
        moreOnLeft = false
        refresh()
        // On the right of the menu, unless the display ends first.
        if mainLeft + host.fittingSize.width > screen.maxX - Win11.flyoutGap {
            moreOnLeft = true
            refresh()
        }
        place()
    }

    func closeMore() {
        guard moreOwner != nil else { return }
        if state.inMore {
            state.inMore = false
            state.highlighted = moreOwner
        }
        more = []
        moreOwner = nil
        moreOnLeft = false
        refresh()
        place()
    }

    /// The view shows a fresh copy of the rows, so the panel's size is known at once.
    private func refresh() {
        host.rootView = MenuView(menu: self, items: items, more: more, moreOwner: moreOwner, moreOnLeft: moreOnLeft)
        host.invalidateIntrinsicContentSize()
        host.layoutSubtreeIfNeeded()
    }

    private func place() {
        let size = host.fittingSize
        let x = moreOnLeft ? mainLeft - (size.width - mainWidth) : mainLeft
        panel.setFrame(CGRect(x: x, y: barTop + Win11.flyoutGap, width: size.width, height: size.height), display: true)
    }

    // MARK: - Keyboard

    enum Key: Equatable {
        case up, down, left, right, choose, escape
        case letter(Character)
    }

    private func handle(_ event: NSEvent) {
        switch event.keyCode {
        case 53: press(.escape)
        case 125: press(.down)
        case 126: press(.up)
        case 123: press(.left)
        case 124: press(.right)
        case 36, 76, 49: press(.choose)
        default:
            if let letter = event.charactersIgnoringModifiers?.first, letter.isLetter || letter.isNumber { press(.letter(letter)) }
        }
    }

    func press(_ key: Key) {
        let list = state.inMore ? more : items
        let current = list.firstIndex { $0.id == state.highlighted }
        switch key {
        case .escape:
            if moreOwner != nil { closeMore() } else { close() }
        case .down, .up:
            let index = MenuNavigation.next(from: current, by: key == .down ? 1 : -1, selectable: list.map { $0.row != nil })
            state.highlighted = index.map { list[$0].id }
        case .right:
            guard !state.inMore, let id = state.highlighted, items.first(where: { $0.id == id })?.row?.more.isEmpty == false else { return }
            choose(id)
        case .left:
            if moreOwner != nil { closeMore() }
        case .choose:
            if let id = state.highlighted { choose(id) }
        case .letter(let letter):
            let index = MenuNavigation.jump(to: letter, titles: list.map { $0.row?.title }, from: current)
            if let index { state.highlighted = list[index].id }
        }
    }

    // MARK: - Pointer

    /// The pointer came onto a row: it takes the highlight, in whichever menu it is.
    /// Resting on a row with a second menu opens it; resting on another row of
    /// the first menu closes it, so a quick pass on the way to the second menu does not.
    func hover(_ id: String, inMore: Bool) {
        state.highlighted = id
        state.inMore = inMore
        hoverTask?.cancel()
        hoverTask = nil
        guard !inMore else { return }
        let opens = items.first { $0.id == id }?.row?.more.isEmpty == false
        guard opens ? moreOwner != id : moreOwner != nil else { return }
        hoverTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(Win11.menuMoreDelay))
            guard let self, !Task.isCancelled, self.isOpen, self.state.highlighted == id, !self.state.inMore else { return }
            if opens { self.openMore(for: id) } else { self.closeMore() }
        }
    }

    /// A right-click on a row: the app's name opens or closes its second menu.
    func rightClick(row id: String) {
        guard items.first(where: { $0.id == id })?.row?.more.isEmpty == false else { return }
        toggleMore(for: id)
    }

    /// The right button moved while held after opening the menu: the row under it is highlighted.
    func drag(to point: CGPoint) {
        guard isOpen, let id = row(at: point), id != state.highlighted else { return }
        hover(id, inMore: more.contains { $0.id == id })
    }

    /// The right button was let go: over a row, after a hold or a drag, that row is chosen.
    func release(at point: CGPoint) {
        guard isOpen, let pressed else { return }
        self.pressed = nil
        let held = ProcessInfo.processInfo.systemUptime - pressed.time
        let moved = hypot(point.x - pressed.point.x, point.y - pressed.point.y)
        guard let id = row(at: point), MenuNavigation.releaseChooses(held: held, moved: moved) else { return }
        choose(id)
    }

    /// The row under a point on screen.
    func row(at point: CGPoint) -> String? {
        let frame = panel.frame
        guard panel.isVisible, frame.contains(point) else { return nil }
        let local = CGPoint(x: point.x - frame.minX, y: frame.maxY - point.y)
        return rowFrames.first { $0.value.contains(local) }?.key
    }
}

/// The menu's window: above the taskbar and its popups, on every Space. It
/// may take the keyboard, but never makes Rebar the active app.
final class MenuPanel: NSPanel {
    var onKey: (NSEvent) -> Void = { _ in }
    var onResign: () -> Void = {}

    init() {
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        isFloatingPanel = true
        level = NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + 2)
        hidesOnDeactivate = false
        collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        animationBehavior = .none
        ignoresMouseEvents = Store.isOverridden
        setAccessibilityRole(.menu)
        setAccessibilityTitle("Menu")
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    /// Every key goes to the menu, before any view inside can take it.
    override func sendEvent(_ event: NSEvent) {
        if event.type == .keyDown {
            onKey(event)
            return
        }
        super.sendEvent(event)
    }

    /// A click in another app, or anywhere that takes the keyboard, closes the menu.
    override func resignKey() {
        super.resignKey()
        onResign()
    }
}

/// Catches right-clicks (and Control-clicks) on what it covers, and lets
/// every other click through to the SwiftUI view below. The button held
/// after the click is followed, so letting go over a menu row chooses it.
struct RightClickCatcher: NSViewRepresentable {
    /// The covered view's frame on screen, its window's frame, and the pointer.
    let onDown: (_ frame: CGRect, _ window: CGRect, _ point: CGPoint) -> Void
    var onDrag: (CGPoint) -> Void = { _ in }
    var onUp: (CGPoint) -> Void = { _ in }

    func makeNSView(context: Context) -> CatcherView { CatcherView() }

    func updateNSView(_ view: CatcherView, context: Context) {
        view.onDown = onDown
        view.onDrag = onDrag
        view.onUp = onUp
    }

    final class CatcherView: NSView {
        var onDown: (CGRect, CGRect, CGPoint) -> Void = { _, _, _ in }
        var onDrag: (CGPoint) -> Void = { _ in }
        var onUp: (CGPoint) -> Void = { _ in }

        private static let right: Set<NSEvent.EventType> = [.rightMouseDown, .rightMouseDragged, .rightMouseUp]
        private static let left: Set<NSEvent.EventType> = [.leftMouseDown, .leftMouseDragged, .leftMouseUp]

        override func hitTest(_ point: NSPoint) -> NSView? {
            guard let event = NSApp.currentEvent else { return nil }
            let control = Self.left.contains(event.type) && event.modifierFlags.contains(.control)
            return Self.right.contains(event.type) || control ? super.hitTest(point) : nil
        }

        private var screenFrame: CGRect { window?.convertToScreen(convert(bounds, to: nil)) ?? .zero }

        override func rightMouseDown(with event: NSEvent) { onDown(screenFrame, window?.frame ?? .zero, NSEvent.mouseLocation) }
        override func rightMouseDragged(with event: NSEvent) { onDrag(NSEvent.mouseLocation) }
        override func rightMouseUp(with event: NSEvent) { onUp(NSEvent.mouseLocation) }
        override func mouseDown(with event: NSEvent) { onDown(screenFrame, window?.frame ?? .zero, NSEvent.mouseLocation) }
        override func mouseDragged(with event: NSEvent) { onDrag(NSEvent.mouseLocation) }
        override func mouseUp(with event: NSEvent) { onUp(NSEvent.mouseLocation) }
        override func menu(for event: NSEvent) -> NSMenu? { nil }
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    }
}

extension View {
    /// Opens a Rebar menu on right-click or Control-click; letting go over a row after a hold chooses it.
    func rebarMenu(_ menus: MenuController, open: @escaping (_ frame: CGRect, _ window: CGRect, _ point: CGPoint) -> Void) -> some View {
        overlay {
            RightClickCatcher(onDown: open, onDrag: { menus.drag(to: $0) }, onUp: { menus.release(at: $0) })
        }
    }
}
