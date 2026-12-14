/// Rebar's overlays above the taskbar: the thumbnail picker, a menu, a
/// widget popup, and Start. Only one shows at a time: opening one closes
/// whichever other is open. Each overlay keeps its own state; this only
/// knows how to ask whether it is open and how to close it.
final class Overlays {
    enum Kind: CaseIterable {
        case picker, menu, popup, start, switcher
    }

    private var entries: [Kind: (isOpen: () -> Bool, close: () -> Void)] = [:]

    /// Tells the coordinator how an overlay reports and closes itself.
    func register(_ kind: Kind, isOpen: @escaping () -> Bool, close: @escaping () -> Void) {
        entries[kind] = (isOpen, close)
    }

    /// Call as `kind` is about to show: every other overlay closes.
    func opening(_ kind: Kind) {
        for (other, entry) in entries where other != kind && entry.isOpen() { entry.close() }
    }

    func isOpen(_ kind: Kind) -> Bool { entries[kind]?.isOpen() ?? false }

    /// A hover picker waits while a menu or the window switcher is open: the
    /// pointer crossing app icons must not take them away.
    var allowsHoverPicker: Bool { !isOpen(.menu) && !isOpen(.switcher) }
}
