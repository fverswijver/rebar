import SwiftUI
import WindifyBarKit

/// Start: Pinned, Recommended, and All on one scrolling page, and a bottom
/// bar with the account and the power button. No search box: the user opens
/// apps by name with their own launcher.
struct StartView: View {
    @Environment(StartModel.self) private var start
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        VStack(spacing: 0) {
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: Win11.startSection) {
                        StartPinned().id(StartModel.Scroll.top)
                        if TaskbarSettings.shared.showRecommended { StartRecommended() }
                        StartAll().id(StartModel.Scroll.all)
                    }
                    .padding(.horizontal, Win11.startMargin)
                    .padding(.vertical, Win11.startSection)
                    .background { OverlayScroller() }
                }
                // Reopening Start starts at the top. One turn later, so rows that just arrived are laid out.
                .onChange(of: start.scrollRequests) {
                    Task { @MainActor in proxy.scrollTo(start.scrollPlace, anchor: .top) }
                }
            }
            StartFooter()
        }
        .overlay { if start.menu != nil { dismissLayer } }
        // Above the layer that closes menus, or its rows could not be clicked.
        .overlayPreferenceValue(ViewMenuAnchor.self) { anchor in
            GeometryReader { proxy in
                if start.menu == .view, let anchor {
                    let button = proxy[anchor]
                    ViewMenu()
                        .padding(.top, button.maxY + Win11.startMenuPad)
                        .padding(.leading, button.maxX - Win11.startMenuWidth)
                }
            }
        }
        .overlay(alignment: .bottomLeading) {
            if start.menu == .account {
                StartMenuCard { ForEach([SystemCommand.lock, .signOut, .accountSettings], id: \.self) { CommandRow(command: $0) } }
                    .padding(.leading, Win11.startMargin)
                    .padding(.bottom, Win11.startFooter)
                    .accessibilityLabel("Account")
            }
        }
        .overlay(alignment: .bottomTrailing) {
            if start.menu == .power {
                StartMenuCard {
                    if start.commandDenied {
                        Text("macOS did not let WindifyBar do that. Allow it in System Settings > Privacy & Security > Automation.")
                            .font(Win11.startSubFont)
                            .foregroundStyle(.secondary)
                            .padding(Win11.startMenuGap)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    ForEach([SystemCommand.sleep, .shutDown, .restart], id: \.self) { CommandRow(command: $0) }
                }
                .padding(.trailing, Win11.startMargin)
                .padding(.bottom, Win11.startFooter)
                .accessibilityLabel("Power")
            }
        }
        .background {
            ZStack {
                if reduceTransparency {
                    Win11.barTint(scheme).opacity(1)
                } else {
                    BehindWindowBlur()
                    Win11.barTint(scheme)
                }
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: Win11.startRadius))
        .overlay { RoundedRectangle(cornerRadius: Win11.startRadius).strokeBorder(Win11.barEdge(scheme), lineWidth: Win11.edge) }
        // Start never has the keyboard, so nothing in it shows a focus ring.
        .focusEffectDisabled()
        .gridArea("start", inset: Win11.startMargin)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Start")
    }

    /// A click anywhere else in Start closes the open menu.
    private var dismissLayer: some View {
        Color.clear
            .contentShape(Rectangle())
            .onTapGesture { start.menu = nil }
            .accessibilityHidden(true)
    }
}

/// Makes the scroll view around it show its scroll bar only while scrolling,
/// as Windows 11 does, also when the Mac is set to always show scroll bars.
private struct OverlayScroller: NSViewRepresentable {
    func makeNSView(context: Context) -> Finder { Finder() }
    func updateNSView(_ view: Finder, context: Context) { view.apply() }

    final class Finder: NSView {
        private var token: NSObjectProtocol?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            apply()
            // The Mac puts its own style back when the setting changes.
            if token == nil {
                token = NotificationCenter.default.addObserver(forName: NSScroller.preferredScrollerStyleDidChangeNotification,
                                                               object: nil, queue: .main) { [weak self] _ in
                    MainActor.assumeIsolated { self?.apply() }
                }
            }
        }

        func apply() {
            guard let scroll = enclosingScrollView, scroll.scrollerStyle != .overlay else { return }
            scroll.scrollerStyle = .overlay
        }
    }
}

/// The bottom bar: the account at the left, the power button at the right.
struct StartFooter: View {
    @Environment(StartModel.self) private var start
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        HStack(spacing: 0) {
            Button { start.toggle(.account) } label: {
                HStack(spacing: Win11.startMenuGap) {
                    avatar
                    Text(start.source.accountName)
                        .font(Win11.startRowFont)
                        .lineLimit(1)
                }
                .padding(.horizontal, Win11.startMenuGap)
                .frame(height: Win11.startFooterButton)
            }
            .buttonStyle(StartFillStyle(isOn: start.menu == .account))
            .help("Lock, sign out, or change account settings")
            .accessibilityLabel("Account: \(start.source.accountName)")
            Spacer()
            Button { start.toggle(.power) } label: {
                Image(systemName: "power")
                    .font(Win11.startSymbol)
                    .frame(width: Win11.startFooterButton, height: Win11.startFooterButton)
            }
            .buttonStyle(StartFillStyle(isOn: start.menu == .power))
            .help("Power")
            .accessibilityLabel("Power")
        }
        .padding(.horizontal, Win11.startMargin)
        .frame(height: Win11.startFooter)
        .background(Win11.startFooterTint(scheme))
        .overlay(alignment: .top) { Win11.barEdge(scheme).frame(height: Win11.edge) }
    }

    @ViewBuilder
    private var avatar: some View {
        if let picture = start.source.accountPicture {
            Image(nsImage: picture)
                .resizable()
                .aspectRatio(contentMode: .fill)
                .frame(width: Win11.startAvatar, height: Win11.startAvatar)
                .clipShape(Circle())
        } else {
            Image(systemName: "person.crop.circle.fill")
                .resizable()
                .foregroundStyle(.secondary)
                .frame(width: Win11.startAvatar, height: Win11.startAvatar)
        }
    }
}

/// A small Windows 11 menu inside Start: a rounded card of rows.
struct StartMenuCard<Rows: View>: View {
    @Environment(\.colorScheme) private var scheme
    @ViewBuilder var rows: Rows

    var body: some View {
        VStack(alignment: .leading, spacing: 0) { rows }
            .padding(Win11.startMenuPad)
            .frame(width: Win11.startMenuWidth)
            .background(Win11.startMenuFill(scheme), in: RoundedRectangle(cornerRadius: Win11.startRadius))
            .overlay { RoundedRectangle(cornerRadius: Win11.startRadius).strokeBorder(Win11.barEdge(scheme), lineWidth: Win11.edge) }
            .shadow(color: .black.opacity(Win11.thumbShadow), radius: Win11.startMenuGap, y: Win11.startMenuPad)
            .accessibilityElement(children: .contain)
    }
}

/// One row of a Start menu: an icon and a name.
struct StartMenuRow: View {
    let title: String
    let symbol: String?
    var isChecked = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: Win11.startMenuGap) {
                if let symbol {
                    Image(systemName: symbol)
                        .font(Win11.startSymbol)
                        .frame(width: Win11.startListIcon)
                }
                Text(title).font(Win11.startRowFont)
                Spacer(minLength: 0)
                if isChecked {
                    Image(systemName: "checkmark").font(Win11.startChevron)
                }
            }
            .padding(.horizontal, Win11.startMenuGap)
            .frame(height: Win11.startMenuRow)
        }
        .buttonStyle(StartFillStyle(isOn: false))
        .accessibilityLabel(title)
        .accessibilityAddTraits(isChecked ? .isSelected : [])
    }
}

private struct CommandRow: View {
    @Environment(StartModel.self) private var start
    let command: SystemCommand

    var body: some View {
        StartMenuRow(title: command.title, symbol: command.symbol) { start.run(command) }
    }
}

/// Windows 11's hover and pressed fill for anything clickable inside Start.
struct StartFillStyle: ButtonStyle {
    let isOn: Bool

    func makeBody(configuration: Configuration) -> some View {
        Fill(configuration: configuration, isOn: isOn)
    }

    private struct Fill: View {
        @Environment(\.colorScheme) private var scheme
        let configuration: Configuration
        let isOn: Bool
        @State private var hovering = false

        var body: some View {
            configuration.label
                .background(fill.opacity(configuration.isPressed ? 0.6 : 1), in: RoundedRectangle(cornerRadius: Win11.cellRadius))
                .contentShape(Rectangle())
                .onHover { hovering = $0 }
                .animation(Win11.motion, value: hovering)
                .animation(Win11.motion, value: configuration.isPressed)
        }

        private var fill: Color {
            if isOn { return Win11.cellActive(scheme) }
            return hovering || configuration.isPressed ? Win11.cellHover(scheme) : .clear
        }
    }
}

/// The header of a section of Start: its name, and what sits at its right.
struct StartHeader<Trailing: View>: View {
    let title: String
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(spacing: Win11.startMenuGap) {
            Text(title)
                .font(Win11.startHeaderFont)
                .accessibilityAddTraits(.isHeader)
            Spacer()
            trailing
        }
        .padding(.horizontal, Win11.startCategoryPad)
        .frame(height: Win11.startHeader)
        .gridProbe("header-\(title)", area: "start")
    }
}

/// The small button at the right of a header, such as "Show all".
struct StartLinkStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        Link(configuration: configuration)
    }

    private struct Link: View {
        @Environment(\.colorScheme) private var scheme
        let configuration: Configuration
        @State private var hovering = false

        var body: some View {
            configuration.label
                .font(Win11.startLinkFont)
                .padding(.horizontal, Win11.startMenuGap)
                .frame(height: Win11.startListIcon)
                .background(hovering ? Win11.cellActive(scheme) : Win11.startCard(scheme), in: RoundedRectangle(cornerRadius: Win11.cellRadius))
                .overlay { RoundedRectangle(cornerRadius: Win11.cellRadius).strokeBorder(Win11.barEdge(scheme), lineWidth: Win11.edge) }
                .opacity(configuration.isPressed ? 0.6 : 1)
                .contentShape(Rectangle())
                .onHover { hovering = $0 }
        }
    }
}
