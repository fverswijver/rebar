import SwiftUI

/// Sizes, colors, and timing of the Windows 11 taskbar. Views read these and
/// never hard-code a number or a gray.
enum Win11 {
    static let barHeight: CGFloat = 48
    /// One app icon's cell. Cell plus gap is the 44 pt pitch of Windows 11.
    static let cell: CGFloat = 40
    static let cellMin: CGFloat = 28
    static let cellGap: CGFloat = 4
    static let cellRadius: CGFloat = 4
    /// Mac icons carry their own margin, so 28 pt shows about 24 pt of art.
    static let icon: CGFloat = 28
    static let pillHeight: CGFloat = 3
    static let pillRunning: CGFloat = 6
    static let pillActive: CGFloat = 16
    static let pressScale: CGFloat = 0.86
    static let edge: CGFloat = 1

    static let motion = Animation.easeOut(duration: 0.15)
    static let pulse = Animation.easeInOut(duration: 0.6).repeatForever(autoreverses: true)

    static func barTint(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(white: 0.11).opacity(0.82) : Color(white: 0.95).opacity(0.82)
    }

    static func barEdge(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color.white.opacity(0.08) : Color.black.opacity(0.08)
    }

    static func cellHover(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color.white.opacity(0.06) : Color.white.opacity(0.55)
    }

    static func cellActive(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color.white.opacity(0.10) : Color.white.opacity(0.80)
    }

    static func cellStroke(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color.white.opacity(0.06) : Color.black.opacity(0.06)
    }

    static func pillIdle(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color.white.opacity(0.55) : Color.black.opacity(0.45)
    }
}
