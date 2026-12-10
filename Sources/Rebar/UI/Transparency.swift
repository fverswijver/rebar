import AppKit
import RebarKit
import SwiftUI

/// What each transparency type is called and how it draws. A new type adds
/// its case here, its tint in `TransparencyKind.tint` (RebarKit), and one view below.
extension TransparencyKind: Identifiable {
    public var id: String { rawValue }

    var title: String {
        switch self {
        case .acrylic: "Acrylic"
        case .mica: "Mica"
        }
    }

    @ViewBuilder
    var material: some View {
        switch self {
        case .acrylic: AcrylicMaterial()
        case .mica: MicaMaterial()
        }
    }
}

/// The background every Rebar surface shares (the taskbar, Start, menus,
/// the thumbnail picker, widget popups): solid, or the chosen transparency
/// effect. Shape and edge stay with each surface.
struct SurfaceBackground: View {
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        switch TaskbarSettings.shared.transparency.look(reduceTransparency: reduceTransparency) {
        case .solid: Win11.surfaceSolid(scheme)
        case .effect(let kind): kind.material
        }
    }
}

/// Acrylic: whatever is behind, windows included, blurred under the tint.
private struct AcrylicMaterial: View {
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        ZStack {
            BehindWindowBlur()
            Win11.surfaceTint(.acrylic, scheme, strength: TaskbarSettings.shared.transparency.strength)
        }
    }
}

/// Mica: the part of the display's wallpaper behind the surface, blurred,
/// under the tint. Windows behind never show.
private struct MicaMaterial: View {
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        ZStack {
            // Read here, so a newly made wallpaper redraws the surface.
            WallpaperPart(pictures: Wallpapers.shared.pictures)
            Win11.surfaceTint(.mica, scheme, strength: TaskbarSettings.shared.transparency.strength)
        }
    }
}

/// Shows the part of `Wallpapers`' picture of its display that lies behind
/// it, by moving a layer's `contentsRect`: nothing is drawn again when the
/// surface moves.
struct WallpaperPart: NSViewRepresentable {
    let pictures: [CGDirectDisplayID: Wallpapers.Picture]

    func makeNSView(context: Context) -> WallpaperPartView { WallpaperPartView() }

    func updateNSView(_ view: WallpaperPartView, context: Context) { view.refresh() }
}

final class WallpaperPartView: NSView {
    private var watching: [NSObjectProtocol] = []

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.contentsGravity = .resize
        // Smooth when the small picture is scaled up.
        layer?.magnificationFilter = .linear
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("not used") }

    override var isFlipped: Bool { false }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        watching.forEach(NotificationCenter.default.removeObserver)
        watching = []
        guard let window else { return }
        for name in [NSWindow.didMoveNotification, NSWindow.didResizeNotification, NSWindow.didChangeScreenNotification] {
            watching.append(NotificationCenter.default.addObserver(forName: name, object: window, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.refresh() }
            })
        }
        refresh()
    }

    override func layout() {
        super.layout()
        refresh()
    }

    /// The part of the display's wallpaper this view covers, as a fraction of the display; for the self-test.
    private(set) var part: CGRect?

    func refresh() {
        guard let window, let screen = window.screen, let picture = Wallpapers.shared.picture(for: screen) else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        if let image = picture.image {
            let onScreen = window.convertToScreen(convert(bounds, to: nil))
            let part = WallpaperLayout.part(of: onScreen, on: screen.frame)
            // A new wallpaper fades in (S-089); a move only picks another part.
            if let shown = layer?.contents, (shown as AnyObject) !== image {
                let fade = CATransition()
                fade.type = .fade
                fade.duration = Win11.micaChange
                layer?.add(fade, forKey: "wallpaper")
            }
            layer?.contents = image
            layer?.contentsRect = part
            self.part = part
        } else {
            layer?.contents = nil
            layer?.backgroundColor = picture.color
            part = nil
        }
        CATransaction.commit()
    }
}

/// Blurs whatever is behind a surface's window, windows included.
struct BehindWindowBlur: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .underWindowBackground
        view.blendingMode = .behindWindow
        view.state = .active
        return view
    }

    func updateNSView(_ view: NSVisualEffectView, context: Context) {}
}
