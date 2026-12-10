import CoreGraphics
import Foundation

/// A transparency effect Rebar's surfaces (taskbar, Start, menus, thumbnail
/// picker, widget popups) can draw. To add one: a case here, and its look
/// in the app's `UI/Transparency.swift`. Nothing else names a type.
public enum TransparencyKind: String, CaseIterable, Sendable {
    /// A blur of whatever is behind, windows included: Rebar's look before
    /// transparency effects could be chosen.
    case acrylic
    /// The display's wallpaper, blurred and tinted; windows behind never show.
    case mica

    public static let standard: TransparencyKind = .acrylic
}

/// How every Rebar surface is drawn: solid, or with one transparency effect.
public enum SurfaceLook: Equatable, Sendable {
    case solid
    case effect(TransparencyKind)
}

/// What the user chose in Taskbar settings' Transparency section (S-086).
public struct Transparency: Equatable, Sendable {
    public var isOn: Bool
    public var kind: TransparencyKind

    /// On, with Acrylic: the look Rebar had before the choice existed.
    public static let standard = Transparency(isOn: true, kind: .standard)

    public init(isOn: Bool, kind: TransparencyKind) {
        self.isOn = isOn
        self.kind = kind
    }

    /// From what was saved. Nothing saved (a fresh install, or a copy
    /// updated from a build without the choice) gives the standard look; a
    /// type this build does not know gives the standard type.
    public init(saved isOn: Bool?, kind: String?) {
        self.isOn = isOn ?? Self.standard.isOn
        self.kind = kind.flatMap(TransparencyKind.init(rawValue:)) ?? .standard
    }

    /// The Mac's Reduce transparency makes every surface solid, whatever the switch says.
    public func look(reduceTransparency: Bool) -> SurfaceLook {
        isOn && !reduceTransparency ? .effect(kind) : .solid
    }
}

/// How a display shows its wallpaper, as System Settings sets it.
public enum WallpaperPlacement: Equatable, Sendable {
    /// Scaled to cover the display, cut at the edges.
    case fill
    /// Scaled to fit inside the display, with the fill color around it.
    case fit
    /// Stretched to the display's shape.
    case stretch
    /// At its own size in the middle, with the fill color around it.
    case center

    /// How macOS reports it: an image scaling (NSImageScaling's cases, by
    /// name) and whether the picture may be cut. macOS does not tell apps
    /// when a wallpaper is tiled; it then reports one of these.
    public enum Scaling: Sendable {
        case proportionallyUpOrDown, proportionallyDown, axesIndependently, none
    }

    public init(scaling: Scaling, allowsClipping: Bool, picture: CGSize, display: CGSize) {
        switch scaling {
        case .proportionallyUpOrDown: self = allowsClipping ? .fill : .fit
        case .axesIndependently: self = .stretch
        case .none: self = .center
        case .proportionallyDown:
            self = picture.width <= display.width && picture.height <= display.height ? .center : .fit
        }
    }
}

/// Which part of a display's wallpaper a surface shows with Mica (S-087).
public enum WallpaperLayout {
    /// Where the picture is drawn on a display of size `display`, from the
    /// display's bottom-left corner.
    public static func frame(picture: CGSize, display: CGSize, placement: WallpaperPlacement) -> CGRect {
        guard picture.width > 0, picture.height > 0 else { return CGRect(origin: .zero, size: display) }
        let size: CGSize
        switch placement {
        case .stretch:
            return CGRect(origin: .zero, size: display)
        case .center:
            size = picture
        case .fill, .fit:
            let wide = display.width / picture.width, tall = display.height / picture.height
            let scale = placement == .fill ? max(wide, tall) : min(wide, tall)
            size = CGSize(width: picture.width * scale, height: picture.height * scale)
        }
        return CGRect(x: (display.width - size.width) / 2, y: (display.height - size.height) / 2,
                      width: size.width, height: size.height)
    }

    /// The part of the display a surface covers, as fractions of the
    /// display from its bottom-left corner: the `contentsRect` of a layer
    /// showing the whole display's wallpaper. Both frames are in screen
    /// coordinates, so a menu anywhere shows what is behind it.
    public static func part(of surface: CGRect, on display: CGRect) -> CGRect {
        guard display.width > 0, display.height > 0 else { return CGRect(x: 0, y: 0, width: 1, height: 1) }
        return CGRect(x: (surface.minX - display.minX) / display.width,
                      y: (surface.minY - display.minY) / display.height,
                      width: surface.width / display.width,
                      height: surface.height / display.height)
    }
}
