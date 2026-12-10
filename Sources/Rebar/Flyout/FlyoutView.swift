import SwiftUI
import RebarKit

/// The thumbnail picker: one card per window of an app.
struct FlyoutView: View {
    @Environment(TaskbarModel.self) private var model
    @Environment(Thumbnails.self) private var thumbnails
    @Environment(\.colorScheme) private var scheme
    let cardWidth: CGFloat

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            ForEach(model.picker.windows) { window in
                ThumbnailCard(window: window, image: thumbnails.images[window.id],
                              showsIcon: thumbnails.failed.contains(window.id) || !thumbnails.samples && !Thumbnails.isAllowed,
                              width: cardWidth)
            }
        }
        .padding(Win11.flyoutPad)
        .background {
            ZStack {
                BehindWindowBlur()
                Win11.barTint(scheme)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: Win11.flyoutRadius))
        .overlay { RoundedRectangle(cornerRadius: Win11.flyoutRadius).strokeBorder(Win11.barEdge(scheme), lineWidth: Win11.edge) }
        .onHover { model.picker.hoverPicker($0) }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Thumbnail picker")
    }

    /// The picker's size for `count` windows, and the card width that fits `maxWidth`.
    static func layout(count: Int, maxWidth: CGFloat) -> (size: CGSize, cardWidth: CGFloat) {
        let n = CGFloat(max(count, 1))
        let room = (maxWidth - 2 * Win11.flyoutPad) / n
        let card = min(Win11.cardWidth, max(Win11.cardMinWidth, room))
        let height = 2 * Win11.flyoutPad + 2 * Win11.cardPad + Win11.cardHeader + Win11.cardPad + Win11.thumbHeight
        return (CGSize(width: min(maxWidth, n * card + 2 * Win11.flyoutPad), height: height), card)
    }
}

/// One window in the picker: its title, a close button on hover, and its thumbnail.
struct ThumbnailCard: View {
    @Environment(TaskbarModel.self) private var model
    @Environment(\.colorScheme) private var scheme
    let window: WindowInfo
    let image: CGImage?
    /// No picture will come: no permission, or the capture failed.
    let showsIcon: Bool
    let width: CGFloat
    @State private var hovering = false
    @State private var overClose = false

    private var title: String {
        window.title.isEmpty ? AppCatalog.shared.name(for: window.bundleID) : window.title
    }

    var body: some View {
        Button { model.pick(window) } label: {
            VStack(spacing: Win11.cardPad) {
                header
                thumbnail
            }
            .padding(Win11.cardPad)
            .frame(width: width)
            .background(hovering ? Win11.cellHover(scheme) : .clear, in: RoundedRectangle(cornerRadius: Win11.cellRadius))
            .contentShape(Rectangle())
            .animation(Win11.motion, value: hovering)
        }
        .buttonStyle(.plain)
        .overlay(alignment: .topTrailing) { if hovering { closeButton.transition(.opacity) } }
        .animation(Win11.motion, value: hovering)
        .onHover { inside in
            hovering = inside
            if inside {
                model.picker.hoveredWindow = window.id
            } else if model.picker.hoveredWindow == window.id {
                model.picker.hoveredWindow = nil
            }
        }
        .help(title)
        .accessibilityLabel(title)
        .accessibilityValue(window.isMinimized ? "minimized" : "")
        .accessibilityAction(named: "Close") { model.close(window) }
    }

    private var header: some View {
        HStack(spacing: Win11.cardPad) {
            Image(nsImage: AppCatalog.shared.icon(for: window.bundleID))
                .resizable()
                .frame(width: Win11.titleIcon, height: Win11.titleIcon)
            Text(title)
                .font(Win11.titleFont)
                .lineLimit(1)
                .truncationMode(.tail)
            Spacer(minLength: Win11.closeButton)
        }
        .frame(height: Win11.cardHeader)
    }

    /// The live picture. The app's icon stands in only when no picture will
    /// come (no Screen Recording permission, a failed capture, a window that
    /// was minimized before it was ever seen). While a first picture is on
    /// its way the card stays plain, so nothing flashes before it.
    private var thumbnail: some View {
        ZStack {
            RoundedRectangle(cornerRadius: Win11.cellRadius).fill(Win11.thumbFill(scheme))
            if let image {
                Image(decorative: image, scale: 2)
                    .resizable()
                    .interpolation(.high)
                    .aspectRatio(contentMode: .fit)
                    .clipShape(RoundedRectangle(cornerRadius: Win11.cellRadius))
                    .shadow(color: .black.opacity(Win11.thumbShadow), radius: Win11.cellGap)
                    .opacity(window.isMinimized ? 0.6 : 1)
                    .transition(.opacity)
            } else if showsIcon || window.isMinimized {
                Image(nsImage: AppCatalog.shared.icon(for: window.bundleID))
                    .resizable()
                    .frame(width: Win11.cell, height: Win11.cell)
                    .opacity(window.isMinimized ? 0.5 : 1)
                    .transition(.opacity)
            }
        }
        .frame(height: Win11.thumbHeight)
        .animation(Win11.fade, value: image != nil)
        .animation(Win11.fade, value: showsIcon)
    }

    private var closeButton: some View {
        Button { model.close(window) } label: {
            Image(systemName: "xmark")
                .font(.system(size: 9, weight: .semibold))
                .foregroundStyle(overClose ? Color.white : Color.primary)
                .frame(width: Win11.closeButton, height: Win11.closeButton)
                .background(overClose ? Win11.closeHover : .clear, in: RoundedRectangle(cornerRadius: Win11.cellRadius))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { overClose = $0 }
        .padding(Win11.cardPad)
        .help("Close this window")
        .accessibilityLabel("Close")
    }
}
