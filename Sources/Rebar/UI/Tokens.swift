import RebarKit
import SwiftUI

/// Sizes, colors, and timing of the Windows 11 taskbar. Sizes are given at
/// 100% and follow the Size setting. Views read these and
/// never hard-code a number or a gray.
enum Win11 {
    /// The Size setting: 1 is Windows 11's own size.
    static var scale: CGFloat { TaskbarSettings.shared.scale }

    /// Whole points, so the taskbar's edge stays sharp at any Size.
    static var barHeight: CGFloat { (48 * scale).rounded() }
    /// One app icon's cell. Cell plus gap is the 44 pt pitch of Windows 11.
    static var cell: CGFloat { 40 * scale }
    static var cellMin: CGFloat { 28 * scale }
    static var cellGap: CGFloat { 4 * scale }
    static var cellRadius: CGFloat { 4 * scale }
    /// Mac icons carry their own margin, so 32 pt shows about 27 pt of art.
    /// The Icon size setting picks 24 to 38 pt at 100%.
    static var icon: CGFloat { TaskbarSettings.shared.iconPoints * scale }
    /// The Icon spacing setting: the gap between neighboring app icons, 4 to 16 pt at 100%.
    static var iconGap: CGFloat { TaskbarSettings.shared.iconSpacing * scale }
    /// The Icon lift setting: how far the icons sit above the middle of their cell,
    /// so a large icon stays clear of the indicator. 0 to 6 pt at 100%.
    static var iconLift: CGFloat { TaskbarSettings.shared.iconLift * scale }
    static var pillHeight: CGFloat { 3 * scale }
    static var pillRunning: CGFloat { 6 * scale }
    static var pillActive: CGFloat { 16 * scale }
    static let pressScale: CGFloat = 0.86
    static let edge: CGFloat = 1

    static var badgeHeight: CGFloat { 12 * scale }
    static var badgeFont: Font { .system(size: 8 * scale, weight: .semibold) }
    static let badgeFill = Color(red: 0.77, green: 0.17, blue: 0.11)
    static let attention = Color(red: 0.93, green: 0.55, blue: 0.16).opacity(0.75)
    static let flash = Animation.easeInOut(duration: 0.35).repeatCount(7, autoreverses: true)
    /// The profile mark on a browser profile's app icon: a circle at the
    /// icon's lower right, reaching a little past it, as Windows 11 shows
    /// the profile picture on Edge's taskbar icon.
    static var profileMark: CGFloat { (icon * 0.5).rounded() }
    static var profileMarkOverhang: CGFloat { (profileMark * 0.2).rounded() }
    static var profileMarkFont: Font { .system(size: profileMark * 0.6, weight: .semibold) }
    static let profileMarkText = Color.white
    /// Blue, green, orange, purple, teal, and pink from Windows 11's accent colors.
    static let profileMarks = [
        Color(red: 0.0, green: 0.47, blue: 0.83),
        Color(red: 0.06, green: 0.49, blue: 0.24),
        Color(red: 0.79, green: 0.31, blue: 0.0),
        Color(red: 0.53, green: 0.23, blue: 0.68),
        Color(red: 0.0, green: 0.48, blue: 0.51),
        Color(red: 0.76, green: 0.12, blue: 0.40),
    ]
    static var noticeFont: Font { .system(size: 12 * scale, weight: .medium) }
    static let liftScale: CGFloat = 1.12
    /// Gentler lift for large thumbnail cards so they stay clear of the flyout's edge while dragging.
    static let cardLiftScale: CGFloat = 1.04
    static let dragStart: CGFloat = 6

    // Widgets on the taskbar. These follow the Size setting.
    static var widgetGap: CGFloat { 4 * scale }
    /// Between the last widget and the taskbar's right edge, and between app icons and widgets.
    static var widgetPad: CGFloat { 8 * scale }
    static var widgetInset: CGFloat { 8 * scale }
    static var clockWidth: CGFloat { 84 * scale }
    static var widgetFont: Font { .system(size: 12 * scale) }
    static var widgetTitleFont: Font { .system(size: 12 * scale, weight: .medium) }
    static var widgetSubFont: Font { .system(size: 11 * scale) }
    static var mediaIconCell: CGFloat { 32 * scale }
    static var mediaIcon: CGFloat { 24 * scale }
    static var mediaText: CGFloat { 112 * scale }
    static var mediaIdleText: CGFloat { 84 * scale }
    static var mediaButton: CGFloat { 28 * scale }
    static var mediaSymbol: Font { .system(size: 12 * scale, weight: .medium) }
    static var dropZone: CGFloat { 120 * scale }
    static func mediaWidth(idle: Bool) -> CGFloat {
        mediaIconCell + (idle ? mediaIdleText : mediaText) + widgetGap + 3 * mediaButton
    }
    /// How far above the taskbar a dragged widget still counts as on it.
    static let dropSlack: CGFloat = 24
    static let dragFade = 0.35
    static let dimmed = 0.35

    // Widget popups (drawer, calendar, media). These do not follow the Size setting.
    static let popupPad: CGFloat = 16
    static let popupRadius: CGFloat = 8
    static let drawerCard: CGFloat = 264
    static let drawerPreview: CGFloat = 64
    static let dayCell: CGFloat = 40
    static let calendarWidth: CGFloat = 7 * dayCell
    static let dayRow: CGFloat = 36
    static let dayMark: CGFloat = 28
    static let eventDot: CGFloat = 4
    static let eventBar: CGFloat = 4
    static let eventRow: CGFloat = 32
    static let eventsShown = 4
    static let artwork: CGFloat = 96
    static let mediaPopup: CGFloat = 360
    static let popupButton: CGFloat = 28
    /// Windows 11's slider: a 4 pt track, and a 20 pt thumb with an accent dot
    /// that grows under the pointer and shrinks while held.
    static let seekTrack: CGFloat = 4
    static let seekThumb: CGFloat = 20
    static let seekDot: CGFloat = 12
    static let seekDotHover: CGFloat = 14
    static let seekDotHeld: CGFloat = 10
    static let seekShadow = 0.2
    static let popupFade: TimeInterval = 0.14

    // Menus drawn like Windows 11 (taskbar menu, jump list, widget menu). These do not follow the Size setting.
    static let menuPad: CGFloat = 4
    static let menuRow: CGFloat = 32
    static let menuHeading: CGFloat = 28
    static let menuRowInset: CGFloat = 12
    static let menuIcon: CGFloat = 16
    static let menuIconGap: CGFloat = 12
    static let menuMinWidth: CGFloat = 200
    static let menuMaxWidth: CGFloat = 320
    static let menuRowRadius: CGFloat = 4
    static let menuSeparatorGap: CGFloat = 4
    static let menuMark: CGFloat = 9
    static let menuMarkFont = Font.system(size: 6, weight: .semibold)
    static let menuFont = Font.system(size: 13)
    static let menuHeadingFont = Font.system(size: 12, weight: .semibold)
    static let menuSymbolFont = Font.system(size: 13)
    static let menuChevronFont = Font.system(size: 10, weight: .semibold)
    /// The second menu sits this far from the first, as on Windows 11.
    static let menuMoreGap: CGFloat = 4
    /// At most this many windows in a jump list; the rest are in the thumbnail picker.
    static let menuWindows = 10
    /// The menu takes the keyboard this long after it opens, once its first frame is on screen.
    static let menuKeyDelay: TimeInterval = 0.02
    /// How long the pointer rests on a row before its second menu opens, or another row closes it.
    static let menuMoreDelay: TimeInterval = 0.3

    // The thumbnail picker. These follow Thumbnail size, not the taskbar Size setting.
    static let flyoutGap: CGFloat = 12
    static let flyoutPad: CGFloat = 8
    static let flyoutRadius: CGFloat = 8
    static let baseCardWidth: CGFloat = 208
    static var cardWidth: CGFloat { ThumbnailLayout.scaled(baseCardWidth, by: TaskbarSettings.shared.thumbnailScale) }
    static let cardMinWidth: CGFloat = 120
    static let cardPad: CGFloat = 8
    static let cardHeader: CGFloat = 24
    static let baseThumbHeight: CGFloat = 116
    static var thumbHeight: CGFloat { ThumbnailLayout.scaled(baseThumbHeight, by: TaskbarSettings.shared.thumbnailScale) }
    static let titleIcon: CGFloat = 16
    static let closeButton: CGFloat = 20
    static let titleFont = Font.system(size: 12)
    static let hoverDelay = Duration.milliseconds(400)
    /// How long the pointer rests on an app icon before its thumbnails are captured ahead of time.
    static let warmDelay = Duration.milliseconds(100)
    static let leaveDelay = Duration.milliseconds(200)
    /// How long the safe triangle holds the thumbnail picker open once the
    /// pointer stops moving toward it, before switching or closing (S-091).
    static let aimDwell = Duration.milliseconds(300)
    static let peekDelay = Duration.milliseconds(500)
    static let peekDim = 0.45
    static let thumbShadow = 0.25
    static let fade = Animation.easeOut(duration: 0.18)
    /// The picker fades in while it rises this far, and glides when it moves to another app icon.
    static let flyoutRise: CGFloat = 8
    static let flyoutIn: TimeInterval = 0.16
    static let flyoutOut: TimeInterval = 0.1
    static let closeHover = Color(red: 0.77, green: 0.17, blue: 0.11)

    // Window switcher (Alt+Tab). Follows its own Thumbnail size, not the taskbar Size setting.
    static let switcherPad: CGFloat = 16
    static let switcherGap: CGFloat = 8
    static let switcherRadius: CGFloat = 12
    static let switcherCardRadius: CGFloat = 8
    static let switcherBaseCardWidth: CGFloat = 240
    static var switcherCardWidth: CGFloat {
        SwitcherLayout.scaledCardWidth(switcherBaseCardWidth, by: TaskbarSettings.shared.switcherThumbnailScale)
    }
    static let switcherCardMinWidth: CGFloat = 168
    static let switcherCardPad: CGFloat = 8
    static let switcherCardHeader: CGFloat = 24
    static let switcherBaseThumbHeight: CGFloat = 144
    static var switcherThumbHeight: CGFloat {
        SwitcherLayout.scaledThumbHeight(switcherBaseThumbHeight, by: TaskbarSettings.shared.switcherThumbnailScale)
    }
    static var switcherCardHeight: CGFloat {
        2 * switcherCardPad + switcherCardHeader + switcherCardPad + switcherThumbHeight
    }
    static let switcherSelectionBorder: CGFloat = 2
    static let switcherMaxWidthFraction: CGFloat = 0.84
    static let switcherMaxHeightFraction: CGFloat = 0.76
    static let switcherDelay = Duration.milliseconds(120)
    static let switcherFade: TimeInterval = 0.12
    static let switcherMark: CGFloat = 10
    static let switcherMarkFont = Font.system(size: 6, weight: .semibold)
    static let switcherMinimizedFont = Font.system(size: 10, weight: .medium)

    // Start. Its panel does not follow the Size setting; the Start button does.
    /// The Windows logo on the Start button: four squares with a gap between them.
    static var startLogo: CGFloat { 22 * scale }
    static var startLogoGap: CGFloat { 2 * scale }
    static let startLogoColor = Color(red: 0.0, green: 0.47, blue: 0.83)
    static let startLogoLight = Color(red: 0.25, green: 0.70, blue: 0.98)
    /// Eight tiles of 96 pt and a 32 pt margin each side, as on a large Windows 11 display.
    static let startWidth: CGFloat = 832
    /// Tall enough for two rows of pinned apps, Recommended, and two rows of categories.
    static let startHeight: CGFloat = 960
    static let startMargin: CGFloat = 32
    static let startRadius: CGFloat = 8
    static let startTile = CGSize(width: 96, height: 84)
    static let startTileIcon: CGFloat = 36
    static let startTileLabel: CGFloat = 32
    static let startHeader: CGFloat = 32
    static let startSection: CGFloat = 24
    static let startRow: CGFloat = 56
    static let startRowIcon: CGFloat = 32
    static let startListRow: CGFloat = 40
    static let startListIcon: CGFloat = 24
    static let startLetter: CGFloat = 32
    static let startFooter: CGFloat = 64
    static let startAvatar: CGFloat = 32
    static let startFooterButton: CGFloat = 40
    static let startCategory: CGFloat = 176
    static let startCategoryIcon: CGFloat = 40
    static let startCategoryMini: CGFloat = 16
    static let startCategoryPad: CGFloat = 12
    static let startMenuWidth: CGFloat = 220
    static let startMenuRow: CGFloat = 36
    static let startMenuPad: CGFloat = 4
    static let startMenuGap: CGFloat = 8
    static let startRise: CGFloat = 24
    static let startIn: TimeInterval = 0.18
    static let startOut: TimeInterval = 0.12
    static let startHeaderFont = Font.system(size: 14, weight: .semibold)
    static let startLabelFont = Font.system(size: 12)
    static let startRowFont = Font.system(size: 13)
    static let startSubFont = Font.system(size: 12)
    static let startLinkFont = Font.system(size: 12)
    static let startSymbol = Font.system(size: 14)
    static let startChevron = Font.system(size: 9, weight: .semibold)

    /// The bottom bar of Start is a shade darker than the rest.
    static func startFooterTint(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color.black.opacity(0.20) : Color.black.opacity(0.04)
    }

    /// Cards and small buttons inside Start.
    static func startCard(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color.white.opacity(0.05) : Color.white.opacity(0.60)
    }

    static func startMenuFill(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(white: 0.17) : Color(white: 0.98)
    }

    static func thumbFill(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color.white.opacity(0.05) : Color.black.opacity(0.05)
    }

    static let motion = Animation.easeOut(duration: 0.15)
    static let pulse = Animation.easeInOut(duration: 0.6).repeatForever(autoreverses: true)

    /// Every surface with transparency effects off, or with the Mac's Reduce
    /// transparency on: Windows 11's solid taskbar colors, nothing behind shows.
    static func surfaceSolid(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(white: 0.11) : Color(white: 0.95)
    }

    /// The tint over a transparency effect, per type, at a Strength (S-086,
    /// S-088). Its gray and opacities are `TransparencyKind.tint` in RebarKit,
    /// where a unit test keeps text readable at every Strength.
    static func surfaceTint(_ kind: TransparencyKind, _ scheme: ColorScheme, strength: Double) -> Color {
        let tint = kind.tint(dark: scheme == .dark)
        return Color(white: tint.gray).opacity(tint.opacity(strength: strength))
    }

    /// Mica: the wallpaper is read at most this many pixels wide, drawn at
    /// this part of the display's size, blurred this much (points), and
    /// with this much of its color, as Windows 11's Mica softens it.
    nonisolated static let micaReadSize = 640
    nonisolated static let micaShrink: CGFloat = 0.125
    nonisolated static let micaBlur: CGFloat = 48
    nonisolated static let micaSaturation: CGFloat = 0.8
    /// A new wallpaper fades in over this long, so a change is calm.
    static let micaChange: TimeInterval = 0.4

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

    /// The unplayed part of the Media popup's progress bar.
    static func seekRest(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color.white.opacity(0.54) : Color.black.opacity(0.45)
    }

    /// The ring around the slider's accent dot.
    static func seekThumbFill(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(white: 0.27) : Color.white
    }

    static func pillIdle(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color.white.opacity(0.55) : Color.black.opacity(0.45)
    }
}
