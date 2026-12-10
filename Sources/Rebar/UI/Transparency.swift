import AppKit
import RebarKit
import SwiftUI

/// What each transparency type is called and how it draws. A new type adds
/// its case here, its tint in `Win11.surfaceTint`, and one view below.
extension TransparencyKind: Identifiable {
    public var id: String { rawValue }

    var title: String {
        switch self {
        case .acrylic: "Acrylic"
        }
    }

    @ViewBuilder
    var material: some View {
        switch self {
        case .acrylic: AcrylicMaterial()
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
            Win11.surfaceTint(.acrylic, scheme)
        }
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
