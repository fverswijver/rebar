import SwiftUI
import RebarKit

/// The taskbar: a Mica-style strip with the app icons centered on it.
struct TaskbarView: View {
    @Environment(TaskbarModel.self) private var model
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(WidgetStore.self) private var widgets
    let display: UInt32

    private var entries: [AppEntry] { model.entries(on: display) }

    var body: some View {
        GeometryReader { proxy in
            // Widgets take the right end of the main taskbar. The app icons stay
            // centered on the taskbar and move left only when they would touch the widgets.
            let bar = proxy.size.width
            let widgetWidth = showsWidgets ? widgets.areaWidth : 0
            let room = WidgetLayout.roomForIcons(bar: bar, widgets: widgetWidth, gap: Win11.widgetPad)
            // A crowded taskbar gives up the extra Icon spacing first, and only then shrinks its cells.
            let gap = StartLayout.iconGap(room: room, cells: cellCount, cell: Win11.cell, wanted: Win11.iconGap, least: Win11.cellGap)
            let size = cellSize(for: room, gap: gap)
            let icons = StartLayout.groupWidth(apps: entries.count, startButton: showsStart, cell: size, gap: gap)
            let limit = widgetWidth > 0 ? max(bar - widgetWidth - Win11.widgetPad, 0) : bar
            let left = WidgetLayout.iconsLeft(bar: bar, icons: icons, widgets: widgetWidth, gap: Win11.widgetPad)
            HStack(spacing: gap) {
                if showsStart { StartButton(display: display, size: size) }
                ForEach(entries) { entry in
                    AppIconCell(entry: entry, display: display, size: size, gap: gap)
                        .transition(.opacity)
                }
            }
            // When even the smallest cells do not fit beside the widgets, the first app icons stay whole.
            .frame(width: min(icons, limit), alignment: widgetWidth > 0 ? .leading : .center)
            .frame(maxHeight: .infinity)
            .clipped()
            .padding(.leading, left)
            .frame(maxWidth: .infinity, alignment: .leading)
            .animation(Win11.motion, value: entries.map(\.id))
            .animation(Win11.motion, value: showsStart)
            .animation(Win11.motion, value: left)
        }
        .frame(height: Win11.barHeight)
        .overlay(alignment: .trailing) { if showsWidgets { WidgetArea() } }
        .overlay(alignment: .leading) { if !model.canSeeWindows { accessNotice } }
        .background { background }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Taskbar")
    }

    /// The Start button is the first cell of the centered group, on every taskbar.
    private var showsStart: Bool { TaskbarSettings.shared.showStartButton }

    /// Only the main taskbar has widgets.
    private var showsWidgets: Bool { Self.showsWidgets(on: display, main: model.mainDisplay) }

    static func showsWidgets(on display: UInt32, main: UInt32) -> Bool { display == main }

    /// Without Accessibility the taskbar looks broken, so it says why and offers the fix.
    private var accessNotice: some View {
        Button { model.showPermissions() } label: {
            Label("Allow Accessibility…", systemImage: "exclamationmark.triangle.fill")
                .font(Win11.noticeFont)
                .padding(.horizontal, Win11.cellGap * 3)
                .frame(height: Win11.cell * 0.7)
                .background(Win11.attention, in: RoundedRectangle(cornerRadius: Win11.cellRadius))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.leading, Win11.cellGap * 2)
        .help("Rebar cannot see or switch your windows until Accessibility is allowed. Open Permissions.")
    }

    /// Cells shrink when the app icons no longer fit at full size.
    private func cellSize(for width: CGFloat, gap: CGFloat) -> CGFloat {
        let pitch = (width - gap) / CGFloat(cellCount)
        return min(Win11.cell, max(Win11.cellMin, pitch - gap))
    }

    private var cellCount: Int { max(entries.count + (showsStart ? 1 : 0), 1) }

    private var background: some View {
        ZStack(alignment: .top) {
            if reduceTransparency {
                Win11.barTint(scheme).opacity(1)
            } else {
                BehindWindowBlur()
                Win11.barTint(scheme)
            }
            Win11.barEdge(scheme).frame(height: Win11.edge)
        }
        .onTapGesture { model.closeFlyout() }
        .contextMenu {
            Button("Widgets…") { widgets.open(.drawer) }
            Divider()
            Button("Taskbar settings") { model.showSettings() }
            Button("Permissions…") { model.showPermissions() }
            Divider()
            Button("Quit Rebar") { NSApp.terminate(nil) }
        }
    }
}

/// One app icon: the icon, its indicator, and its jump menu.
struct AppIconCell: View {
    @Environment(TaskbarModel.self) private var model
    @Environment(StartModel.self) private var start
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let entry: AppEntry
    let display: UInt32
    let size: CGFloat
    /// The gap to the next app icon, for dragging to a new place.
    var gap: CGFloat = Win11.iconGap
    @State private var hovering = false
    @State private var pulsing = false
    @State private var flashing = false

    private var name: String { AppCatalog.shared.name(for: entry.bundleID) }

    var body: some View {
        Button { model.click(entry, on: display, modifiers: NSEvent.modifierFlags) } label: {
            Image(nsImage: AppCatalog.shared.icon(for: entry.bundleID))
                .resizable()
                .interpolation(.high)
                .frame(width: min(Win11.icon, size), height: min(Win11.icon, size))
                .overlay(alignment: .bottomTrailing) { profileMark }
        }
        .buttonStyle(CellButtonStyle(size: size, fill: fill, stroke: entry.isActive ? Win11.cellStroke(scheme) : .clear))
        .overlay(alignment: .bottom) { indicator }
        .onHover { inside in
            hovering = inside
            model.hover(entry, on: display, inside)
        }
        .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).midX } action: { middle in
            model.setAnchor(middle, for: entry.id, on: display)
        }
        // A running app shows its thumbnails instead of a tooltip, as on Windows 11.
        .help(entry.isRunning ? "" : name)
        // A profile icon's lower right holds its profile mark, so its badge goes to the top.
        .overlay(alignment: entry.profile == nil ? .bottomTrailing : .topTrailing) { badge }
        .scaleEffect(isDragged ? Win11.liftScale : 1)
        .offset(x: isDragged ? model.dragOffset : 0) // grid: ok follows the pointer while dragging
        .zIndex(isDragged ? 1 : 0)
        .simultaneousGesture(reorder)
        .contextMenu {
            Button(model.title(entry)) {
                if entry.isRunning { model.newWindow(entry) } else { model.click(entry, on: display) }
            }
            Divider()
            // Rebar's own icon shows only while one of its windows is open, and is never pinned.
            if entry.bundleID == OwnWindows.bundleID {
                EmptyView()
            } else if model.isPinned(entry.id) {
                Button("Unpin from taskbar") { model.unpin(entry.id) }
            } else {
                Button("Pin to taskbar") { model.pin(entry.id) }
            }
            if TaskbarSettings.shared.showStartButton && entry.bundleID != OwnWindows.bundleID {
                if start.isPinned(entry.bundleID) {
                    Button("Unpin from Start") { start.unpin(entry.bundleID) }
                } else {
                    Button("Pin to Start") { start.pin(entry.bundleID) }
                }
            }
            if entry.isRunning {
                Button(entry.windows.count == 1 ? "Close window" : "Close all windows") { model.closeAll(entry.id) }
            }
        }
        .onChange(of: wantsAttention, initial: true) { _, wants in
            flashing = false
            if wants && !reduceMotion {
                withAnimation(Win11.flash) { flashing = true }
            }
        }
        .accessibilityLabel(model.profileMark(entry).map { "\(name), \($0.name)" } ?? name)
        .accessibilityValue(status)
        .onChange(of: entry.isLaunching, initial: true) { _, launching in
            pulsing = false
            if launching && !reduceMotion {
                withAnimation(Win11.pulse) { pulsing = true }
            }
        }
    }

    private var isDragged: Bool { model.dragging == entry.id }
    private var wantsAttention: Bool { model.attention.contains(entry.bundleID) && model.showsAppState(entry, on: display) }
    /// The app's unread badge, on its first app icon only.
    private var badgeText: String? {
        guard let text = model.badges[entry.bundleID], !text.isEmpty, model.showsAppState(entry, on: display) else { return nil }
        return text
    }

    /// Only the main taskbar's app icons can be dragged to a new place.
    private var reorder: some Gesture {
        DragGesture(minimumDistance: display == model.mainDisplay ? Win11.dragStart : .infinity)
            .onChanged { model.drag(entry, translation: $0.translation.width, pitch: size + gap) }
            .onEnded { _ in model.endDrag() }
    }

    /// A browser profile's mark: the profile's picture, or a colored circle
    /// with the profile's first letter.
    @ViewBuilder
    private var profileMark: some View {
        if let mark = model.profileMark(entry) {
            Group {
                if let picture = mark.picture {
                    Image(decorative: picture, scale: 1)
                        .resizable()
                        .interpolation(.high)
                        .clipShape(Circle())
                } else {
                    Text(mark.letter)
                        .font(Win11.profileMarkFont)
                        .foregroundStyle(Win11.profileMarkText)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(Win11.profileMarks[mark.color % Win11.profileMarks.count], in: Circle())
                }
            }
                .frame(width: Win11.profileMark, height: Win11.profileMark)
                .overlay { Circle().strokeBorder(Win11.profileMarkText, lineWidth: Win11.edge) }
                // Reaches past the icon's corner, as on Windows, but never out of
                // the cell: the row of app icons is clipped at its ends.
                .offset(x: min(Win11.profileMarkOverhang, (size - min(Win11.icon, size)) / 2), // grid: ok
                        y: Win11.profileMarkOverhang) // grid: ok
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }

    @ViewBuilder
    private var badge: some View {
        if let text = badgeText {
            Text(text)
                .font(Win11.badgeFont)
                .foregroundStyle(.white)
                .lineLimit(1)
                .padding(.horizontal, Win11.badgeHeight / 4)
                .frame(minWidth: Win11.badgeHeight, minHeight: Win11.badgeHeight)
                .background(Win11.badgeFill, in: Capsule())
                .padding(Win11.cellGap)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }

    private var fill: Color {
        // Reduce Motion: steady orange, no flashing.
        if wantsAttention { return Win11.attention.opacity(reduceMotion || flashing ? 1 : 0.3) }
        if entry.isActive { return Win11.cellActive(scheme) }
        return hovering ? Win11.cellHover(scheme) : .clear
    }

    @ViewBuilder
    private var indicator: some View {
        if entry.isRunning || entry.isLaunching {
            Capsule()
                .fill(entry.isActive ? Color.accentColor : Win11.pillIdle(scheme))
                .frame(width: entry.isActive ? Win11.pillActive : Win11.pillRunning, height: Win11.pillHeight)
                .opacity(entry.isLaunching && pulsing ? 0.3 : 1)
                .animation(Win11.motion, value: entry.isActive)
                .allowsHitTesting(false)
        }
    }

    /// What VoiceOver reads after the app's name.
    private var status: String {
        if wantsAttention { return "wants attention" }
        if entry.isLaunching { return "opening" }
        guard entry.isRunning else { return "not running" }
        var count = entry.windows.count == 1 ? "1 window" : "\(entry.windows.count) windows"
        if let badge = badgeText { count += ", badge \(badge)" }
        if entry.windows.allSatisfy(\.isMinimized) { return "\(count), minimized" }
        return entry.isActive ? "\(count), active" : "\(count), running"
    }
}

/// The Windows 11 cell: a rounded fill on hover and for the active app, and
/// an icon that shrinks while pressed.
struct CellButtonStyle: ButtonStyle {
    let size: CGFloat
    let fill: Color
    let stroke: Color

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? Win11.pressScale : 1)
            // Room under the icon moves it up by the Icon lift, away from the indicator.
            .padding(.bottom, 2 * Win11.iconLift)
            .frame(width: size, height: Win11.cell)
            .background(fill.opacity(configuration.isPressed ? 0.6 : 1), in: RoundedRectangle(cornerRadius: Win11.cellRadius))
            .overlay { RoundedRectangle(cornerRadius: Win11.cellRadius).strokeBorder(stroke, lineWidth: Win11.edge) }
            .contentShape(Rectangle())
            .animation(Win11.motion, value: configuration.isPressed)
            .animation(Win11.motion, value: fill)
    }
}

/// Blurs what is behind the taskbar, like Mica.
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
