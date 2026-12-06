import SwiftUI

/// The Start button: the first cell of the app icons on a taskbar. It shows
/// WindifyBar's icon, or the Windows 11 logo when the user asks for it.
struct StartButton: View {
    @Environment(StartModel.self) private var start
    @Environment(\.colorScheme) private var scheme
    let display: UInt32
    let size: CGFloat
    @State private var hovering = false

    private var isOpen: Bool { start.display == display }

    var body: some View {
        Button { start.toggle(on: display) } label: {
            if TaskbarSettings.shared.useWindowsLogo {
                WindowsLogo()
                    .frame(width: min(Win11.startLogo, size), height: min(Win11.startLogo, size))
            } else {
                Image(nsImage: NSApp.applicationIconImage)
                    .resizable()
                    .interpolation(.high)
                    .frame(width: min(Win11.icon, size), height: min(Win11.icon, size))
            }
        }
        .buttonStyle(CellButtonStyle(size: size, fill: fill, stroke: isOpen ? Win11.cellStroke(scheme) : .clear))
        .onHover { hovering = $0 }
        .help("Start")
        .accessibilityLabel("Start")
        .accessibilityValue(isOpen ? "open" : "closed")
    }

    /// Pressed in while Start is open on this display.
    private var fill: Color {
        if isOpen { return Win11.cellActive(scheme) }
        return hovering ? Win11.cellHover(scheme) : .clear
    }
}

/// The Windows 11 logo: four blue squares.
struct WindowsLogo: View {
    var body: some View {
        GeometryReader { proxy in
            let gap = Win11.startLogoGap
            let side = (min(proxy.size.width, proxy.size.height) - gap) / 2
            VStack(spacing: gap) {
                ForEach(0..<2, id: \.self) { _ in
                    HStack(spacing: gap) {
                        ForEach(0..<2, id: \.self) { _ in
                            Rectangle().frame(width: side, height: side)
                        }
                    }
                }
            }
            .foregroundStyle(LinearGradient(colors: [Win11.startLogoLight, Win11.startLogoColor],
                                            startPoint: .topLeading, endPoint: .bottomTrailing))
        }
        .accessibilityHidden(true)
    }
}
