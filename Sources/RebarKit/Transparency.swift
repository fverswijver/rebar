import Foundation

/// A transparency effect Rebar's surfaces (taskbar, Start, menus, thumbnail
/// picker, widget popups) can draw. To add one: a case here, and its look
/// in the app's `UI/Transparency.swift`. Nothing else names a type.
public enum TransparencyKind: String, CaseIterable, Sendable {
    /// A blur of whatever is behind, windows included: Rebar's look before
    /// transparency effects could be chosen.
    case acrylic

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
