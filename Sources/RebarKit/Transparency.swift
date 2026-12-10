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

    /// The tint over this type, in a light or dark appearance (S-088). The
    /// app draws it through `Win11.surfaceTint`.
    public func tint(dark: Bool) -> SurfaceTint {
        switch self {
        case .acrylic: dark ? SurfaceTint(gray: 0.11, standard: 0.82, least: 0.12) : SurfaceTint(gray: 0.95, standard: 0.82, least: 0.12)
        case .mica: dark ? SurfaceTint(gray: 0.125, standard: 0.80, least: 0.12) : SurfaceTint(gray: 0.953, standard: 0.70, least: 0.12)
        }
    }

    /// How much of the system blur's own fill shows under Acrylic's tint:
    /// all of it up to 50% (Rebar's look before Strength), none at 100%, so
    /// only the blur is left and what is behind shows through.
    public static func systemFill(strength: Double) -> Double {
        let strength = min(max(strength, 0), 1)
        return strength <= 0.5 ? 1 : 1 - (strength - 0.5) / 0.5
    }
}

/// A gray laid over a transparency effect. Strength sets how opaque it is:
/// almost solid at 0%, the type's own look at 50% (Windows 11's, or Rebar's
/// look before Strength for Acrylic, where text keeps 4.5:1 over a white or
/// black background), and at 100% a thin veil, so what is behind shows
/// through nearly as it is, blurred (decided with the user on 2026-12-10).
public struct SurfaceTint: Equatable, Sendable {
    /// The gray, from black (0) to white (1).
    public let gray: Double
    /// The opacity at 50%.
    public let standard: Double
    /// The opacity at 100%.
    public let least: Double
    /// The opacity at 0%: almost solid, so only a hint shows through.
    public static let most = 0.97

    public init(gray: Double, standard: Double, least: Double) {
        self.gray = gray
        self.standard = standard
        self.least = least
    }

    /// The opacity at `strength` (0 to 1). Strength changes only this; the blur stays.
    public func opacity(strength: Double) -> Double {
        let strength = min(max(strength, 0), 1)
        return strength <= 0.5
            ? Self.most + (standard - Self.most) * strength / 0.5
            : standard + (least - standard) * (strength - 0.5) / 0.5
    }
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
    /// How much shows through, 0 to 1, per type (S-088): switching types
    /// brings back the value last set for that type.
    public var strengths: [TransparencyKind: Double]

    /// 50%: each type's own look.
    public static let standardStrength = 0.5

    /// The strength of the chosen type.
    public var strength: Double {
        get { strengths[kind] ?? Self.standardStrength }
        set { strengths[kind] = min(max(newValue, 0), 1) }
    }

    /// On, with Acrylic: the look Rebar had before the choice existed.
    public static let standard = Transparency(isOn: true, kind: .standard)

    public init(isOn: Bool, kind: TransparencyKind, strengths: [TransparencyKind: Double] = [:]) {
        self.isOn = isOn
        self.kind = kind
        self.strengths = strengths
    }

    /// From what was saved. Nothing saved (a fresh install, or a copy
    /// updated from a build without the choice) gives the standard look; a
    /// type this build does not know gives the standard type.
    public init(saved isOn: Bool?, kind: String?, strengths saved: [String: Double] = [:]) {
        self.isOn = isOn ?? Self.standard.isOn
        self.kind = kind.flatMap(TransparencyKind.init(rawValue:)) ?? .standard
        var strengths: [TransparencyKind: Double] = [:]
        for (name, value) in saved {
            if let kind = TransparencyKind(rawValue: name) { strengths[kind] = min(max(value, 0), 1) }
        }
        self.strengths = strengths
    }

    /// The strengths to save, by type name.
    public var savedStrengths: [String: Double] {
        Dictionary(uniqueKeysWithValues: strengths.map { ($0.key.rawValue, $0.value) })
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

/// When Mica makes a display's wallpaper again (S-089).
public enum WallpaperWatch {
    /// How often what each display shows is compared with the last time:
    /// a new wallpaper reaches the surfaces within two seconds.
    public static let checkEvery: TimeInterval = 1
    /// A moving or dynamic wallpaper changes with no other sign, so it is
    /// read again this often while Mica is in use.
    public static let refreshEvery: TimeInterval = 60
    /// After a Space switch, how long to wait for its animation to end
    /// before reading the new Space's wallpaper.
    public static let afterSpaceSwitch: TimeInterval = 0.6

    /// The displays to make again: those whose wallpaper, placement, size,
    /// or appearance changed, and new ones. Displays that are gone are not made.
    public static func changed<ID: Hashable>(from old: [ID: String], to new: [ID: String]) -> Set<ID> {
        Set(new.compactMap { id, now in old[id] == now ? nil : id })
    }

    /// Whether a capture of a display leaves out a window at `layer`: every
    /// window above the desktop level (apps, the menu bar, desktop icons,
    /// Rebar itself), so only the wallpaper is left.
    public static func leavesOut(layer: Int, desktopLevel: Int) -> Bool {
        layer > desktopLevel
    }
}
