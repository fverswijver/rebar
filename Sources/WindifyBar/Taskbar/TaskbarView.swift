import SwiftUI
import WindifyBarKit

/// The taskbar: a Mica-style strip with the app icons centered on it.
struct TaskbarView: View {
    @Environment(TaskbarModel.self) private var model
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    let display: UInt32

    private var entries: [AppEntry] { model.entries(on: display) }

    var body: some View {
        GeometryReader { proxy in
            HStack(spacing: Win11.cellGap) {
                let size = cellSize(for: proxy.size.width)
                ForEach(entries) { entry in
                    AppIconCell(entry: entry, display: display, size: size)
                        .transition(.opacity)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .clipped()
            .animation(Win11.motion, value: entries.map(\.id))
        }
        .frame(height: Win11.barHeight)
        .background { background }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Taskbar")
    }

    /// Cells shrink when the app icons no longer fit at full size.
    private func cellSize(for width: CGFloat) -> CGFloat {
        let count = CGFloat(max(entries.count, 1))
        let pitch = (width - Win11.cellGap) / count
        return min(Win11.cell, max(Win11.cellMin, pitch - Win11.cellGap))
    }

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
            Button("Taskbar settings") { model.showSettings() }
            Button("Permissions…") { model.showPermissions() }
            Divider()
            Button("Quit WindifyBar") { NSApp.terminate(nil) }
        }
    }
}

/// One app icon: the icon, its indicator, and its jump menu.
struct AppIconCell: View {
    @Environment(TaskbarModel.self) private var model
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let entry: AppEntry
    let display: UInt32
    let size: CGFloat
    @State private var hovering = false
    @State private var pulsing = false

    private var name: String { AppCatalog.shared.name(for: entry.bundleID) }

    var body: some View {
        Button { model.click(entry, on: display, modifiers: NSEvent.modifierFlags) } label: {
            Image(nsImage: AppCatalog.shared.icon(for: entry.bundleID))
                .resizable()
                .interpolation(.high)
                .frame(width: min(Win11.icon, size), height: min(Win11.icon, size))
        }
        .buttonStyle(CellButtonStyle(size: size, fill: fill, stroke: entry.isActive ? Win11.cellStroke(scheme) : .clear))
        .overlay(alignment: .bottom) { indicator }
        .onHover { inside in
            hovering = inside
            model.hover(entry, on: display, inside)
        }
        .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).midX } action: { middle in
            model.setAnchor(middle, for: entry.bundleID, on: display)
        }
        // A running app shows its thumbnails instead of a tooltip, as on Windows 11.
        .help(entry.isRunning ? "" : name)
        .contextMenu {
            if model.isPinned(entry.bundleID) {
                Button("Unpin from taskbar") { model.unpin(entry.bundleID) }
            } else {
                Button("Pin to taskbar") { model.pin(entry.bundleID) }
            }
        }
        .accessibilityLabel(name)
        .accessibilityValue(status)
        .onChange(of: entry.isLaunching, initial: true) { _, launching in
            pulsing = false
            if launching && !reduceMotion {
                withAnimation(Win11.pulse) { pulsing = true }
            }
        }
    }

    private var fill: Color {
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
        if entry.isLaunching { return "opening" }
        guard entry.isRunning else { return "not running" }
        let count = entry.windows.count == 1 ? "1 window" : "\(entry.windows.count) windows"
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
