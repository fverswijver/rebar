import SwiftUI

/// Sizes, colors, and timing of the Windows 11 taskbar. Sizes are given at
/// 100% and follow the Size setting. Views read these and
/// never hard-code a number or a gray.
enum Win11 {
    /// The Size setting: 1 is Windows 11's own size.
    static var scale: CGFloat { TaskbarSettings.shared.scale }

    static var barHeight: CGFloat { 48 * scale }
    /// One app icon's cell. Cell plus gap is the 44 pt pitch of Windows 11.
    static var cell: CGFloat { 40 * scale }
    static var cellMin: CGFloat { 28 * scale }
    static var cellGap: CGFloat { 4 * scale }
    static var cellRadius: CGFloat { 4 * scale }
    /// Mac icons carry their own margin, so 28 pt shows about 24 pt of art.
    static var icon: CGFloat { 28 * scale }
    static var pillHeight: CGFloat { 3 * scale }
    static var pillRunning: CGFloat { 6 * scale }
    static var pillActive: CGFloat { 16 * scale }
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
