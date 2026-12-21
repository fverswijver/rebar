import SwiftUI
import RebarKit

/// The thumbnail picker: one card per window of an app.
struct FlyoutView: View {
    @Environment(TaskbarModel.self) private var model
    @Environment(Thumbnails.self) private var thumbnails
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let cardWidth: CGFloat
    let thumbHeight: CGFloat

    var body: some View {
        let windows = model.picker.windows
        HStack(alignment: .top, spacing: 0) {
            ForEach(Array(windows.enumerated()), id: \.element.id) { index, window in
                ThumbnailCard(window: window, image: thumbnails.images[window.id],
                              showsIcon: thumbnails.failed.contains(window.id) || !thumbnails.samples && !Thumbnails.isAllowed,
                              width: cardWidth, thumbHeight: thumbHeight, index: index, count: windows.count)
            }
        }
        .coordinateSpace(.named("flyout"))
        .animation(reduceMotion ? nil : Win11.motion, value: windows.map(\.id))
        .padding(Win11.flyoutPad)
        .background { SurfaceBackground() }
        .clipShape(RoundedRectangle(cornerRadius: Win11.flyoutRadius))
        .overlay { RoundedRectangle(cornerRadius: Win11.flyoutRadius).strokeBorder(Win11.barEdge(scheme), lineWidth: Win11.edge) }
        .onHover { model.picker.hoverPicker($0) }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Thumbnail picker")
    }

    /// The picker's size for `count` windows, and the card width and thumbnail height that fit `maxWidth`.
    static func layout(count: Int, maxWidth: CGFloat) -> ThumbnailLayout.Spec {
        ThumbnailLayout.compute(count: count, maxWidth: maxWidth,
                                scale: TaskbarSettings.shared.thumbnailScale,
                                baseCardWidth: Win11.baseCardWidth, minCardWidth: Win11.cardMinWidth,
                                baseThumbHeight: Win11.baseThumbHeight, flyoutPad: Win11.flyoutPad,
                                cardPad: Win11.cardPad, cardHeader: Win11.cardHeader)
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
    let thumbHeight: CGFloat
    let index: Int
    let count: Int
    @State private var hovering = false
    @State private var overClose = false

    private var isDragged: Bool { model.picker.dragging == window.id }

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
            .background(hovering || isDragged ? Win11.cellHover(scheme) : .clear, in: RoundedRectangle(cornerRadius: Win11.cellRadius))
            .contentShape(Rectangle())
            .animation(Win11.motion, value: hovering)
        }
        .buttonStyle(.plain)
        .overlay(alignment: .topTrailing) {
            if hovering && model.picker.dragging == nil { closeButton.transition(.opacity) }
        }
        .animation(Win11.motion, value: hovering)
        .scaleEffect(isDragged ? Win11.cardLiftScale : 1)
        .shadow(color: .black.opacity(isDragged ? Win11.thumbShadow : 0), radius: Win11.cardPad)
        .offset(x: isDragged ? model.picker.dragOffset : 0) // grid: ok follows the pointer while dragging
        .zIndex(isDragged ? 1 : 0)
        .simultaneousGesture(reorder)
        .onHover { inside in
            hovering = inside
            guard model.picker.dragging == nil else { return }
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
        .modifier(ReorderAccessibilityActions(canMoveLeft: count > 1 && index > 0,
                                              canMoveRight: count > 1 && index < count - 1,
                                              moveLeft: { model.picker.moveWindow(window, by: -1) },
                                              moveRight: { model.picker.moveWindow(window, by: 1) }))
    }

    private var reorder: some Gesture {
        DragGesture(minimumDistance: count > 1 ? Win11.dragStart : .infinity, coordinateSpace: .named("flyout"))
            .onChanged { model.picker.drag(window, translation: $0.translation.width, pitch: width) }
            .onEnded { _ in model.picker.endDrag() }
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
        .frame(height: thumbHeight)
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

/// Adds VoiceOver "Move Left" and "Move Right" actions only when the thumbnail can move that way.
private struct ReorderAccessibilityActions: ViewModifier {
    let canMoveLeft: Bool
    let canMoveRight: Bool
    let moveLeft: () -> Void
    let moveRight: () -> Void

    func body(content: Content) -> some View {
        content
            .modifier(OptionalAction(enabled: canMoveLeft, name: "Move Left", action: moveLeft))
            .modifier(OptionalAction(enabled: canMoveRight, name: "Move Right", action: moveRight))
    }
}

private struct OptionalAction: ViewModifier {
    let enabled: Bool
    let name: String
    let action: () -> Void

    func body(content: Content) -> some View {
        if enabled {
            content.accessibilityAction(named: name, action)
        } else {
            content
        }
    }
}
