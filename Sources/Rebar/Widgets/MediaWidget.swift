import AppKit
import SwiftUI
import RebarKit

/// Media: what Music or Spotify is playing, with previous, play or pause, and next.
@Observable
final class MediaWidget: TaskbarWidget {
    let id = "media"
    let name = "Media"
    let summary = "What Music or Spotify is playing, with previous, play or pause, and next."
    /// The player on show and its track, or nil when nothing is playing.
    private(set) var state: PlayerState?
    /// A player is open, so the buttons can do something.
    private(set) var hasPlayer = false
    /// The open player macOS does not let Rebar control, when there is nothing else to show.
    private(set) var denied: String?
    private(set) var artwork: NSImage?
    /// When `state.position` was read.
    @ObservationIgnored private(set) var polledAt = Date()
    /// Where the thumb is held while the progress bar is dragged. The bar and
    /// the elapsed time show it instead of the playing position until it is let go.
    var held: TimeInterval?
    /// The user's choice in Taskbar Settings: take no room on the taskbar while nothing is playing.
    var hidesWhenIdle: Bool {
        didSet { TaskbarSettings.shared.defaults.set(hidesWhenIdle, forKey: Self.hideKey) }
    }
    private static let hideKey = "widgets.media.hidesWhenIdle"
    @ObservationIgnored let source: any PlayerSource
    @ObservationIgnored private let host: WidgetHost
    @ObservationIgnored private var last: [String: PlayerState] = [:]
    @ObservationIgnored private var loop: Task<Void, Never>?
    @ObservationIgnored private var popupOpen = false
    @ObservationIgnored private var artworkKey = ""

    init(host: WidgetHost, source: (any PlayerSource)? = nil) {
        self.host = host
        hidesWhenIdle = TaskbarSettings.shared.defaults.bool(forKey: Self.hideKey)
        self.source = source ?? (Store.isOverridden ? SamplePlayers() : ScriptPlayers())
        self.source.onChange = { [weak self] in
            Task { await self?.refresh() }
        }
    }

    var width: CGFloat { Win11.mediaWidth(idle: state == nil) }
    var face: AnyView { AnyView(MediaFace(media: self)) }
    var popup: AnyView? { AnyView(MediaPopup(media: self)) }
    /// A player Rebar may not control still shows, so the user sees why.
    var isHidden: Bool { hidesWhenIdle && state == nil && denied == nil }
    var settings: AnyView? { AnyView(MediaSettings(media: self)) }

    /// Polls players while the widget can be seen: fast when the popup's
    /// progress bar is open, slowly as a safety net when closed (Music and
    /// Spotify push track and state changes immediately).
    func setLive(_ live: Bool) {
        guard live != (loop != nil) else { return }
        restartLoop(live)
    }

    private func restartLoop(_ live: Bool) {
        loop?.cancel()
        loop = nil
        guard live else { return }
        loop = Task { [weak self] in
            while !Task.isCancelled {
                await self?.refresh()
                guard let self else { break }
                let interval = source.pollInterval(hasPlayer: hasPlayer, popupOpen: popupOpen)
                try? await Task.sleep(for: interval, tolerance: .milliseconds(300))
            }
        }
    }

    func popupChanged(open: Bool) {
        popupOpen = open
        if open { loadArtwork() }
        if loop != nil { restartLoop(true) }
    }

    func refresh() async {
        let ids = source.running()
        let nextHasPlayer = !ids.isEmpty
        if nextHasPlayer != hasPlayer { hasPlayer = nextHasPlayer }
        guard !ids.isEmpty else {
            last = [:]
            show(nil, denied: nil)
            return
        }
        let answers = await source.poll(ids)
        var next: [String: PlayerState] = [:]
        var refused: String?
        for id in ids {
            switch answers[id] ?? .unknown {
            case .state(var state?):
                // The time of the last change decides between two players.
                if let old = last[id], old.sameTrack(as: state) { state.changedAt = old.changedAt } else { state.changedAt = Date() }
                next[id] = state
            case .state(nil):
                break
            case .denied:
                refused = refused ?? id
            case .unknown:
                next[id] = last[id]
            }
        }
        last = next
        polledAt = Date()
        show(PlayerPick.choose(Array(next.values)), denied: next.isEmpty ? refused : nil)
    }

    private func show(_ next: PlayerState?, denied refused: String?) {
        if next != state { state = next }
        if refused != denied { denied = refused }
        let key = next.map { "\($0.bundleID)/\($0.title)/\($0.album)" } ?? ""
        if key != artworkKey {
            artworkKey = key
            artwork = nil
            if popupOpen { loadArtwork() }
        }
    }

    private func loadArtwork() {
        guard artwork == nil, let id = state?.bundleID else { return }
        let key = artworkKey
        Task {
            let image = await source.artwork(of: id)
            if key == artworkKey { artwork = image }
        }
    }

    /// Sends a command to the player on show, or to the open player when nothing is on show.
    func send(_ command: MediaCommand) {
        guard let id = state?.bundleID ?? source.running().first else { return }
        // Show the new state at once; the next poll confirms it.
        if command == .playPause { state?.isPlaying.toggle() }
        Task {
            await source.send(command, to: id)
            try? await Task.sleep(for: .milliseconds(300))
            await refresh()
        }
    }

    /// Moves the player on show to `seconds` into its track: one command when
    /// the thumb is let go, not one per move. The bar moves on from there at once.
    func seek(to seconds: TimeInterval) {
        held = nil
        guard let id = state?.bundleID, let duration = state?.duration,
              let time = Seek.time(from: seconds, by: 0, duration: duration) else { return }
        state?.position = time
        polledAt = Date()
        Task {
            await source.seek(to: time, of: id)
            try? await Task.sleep(for: .milliseconds(300))
            await refresh()
        }
    }

    /// Moves `offset` seconds from where the track is now (VoiceOver's adjust action).
    func skip(by offset: TimeInterval) {
        guard let state, let time = Seek.time(from: elapsed(at: Date()), by: offset, duration: state.duration) else { return }
        seek(to: time)
    }

    /// What the progress bar shows: the held thumb, or where the track is now.
    func shownElapsed(at date: Date) -> TimeInterval { held ?? elapsed(at: date) }

    /// Where the track is now, counted on from the last poll.
    func elapsed(at date: Date) -> TimeInterval {
        guard let state else { return 0 }
        let passed = state.isPlaying ? date.timeIntervalSince(polledAt) : 0
        return min(max(state.position + passed, 0), max(state.duration, 0))
    }

    func openPlayer() {
        if let id = state?.bundleID { host.bringForward(id) }
    }

    /// macOS asks only once, so afterwards the switch is in System Settings.
    func openAutomationSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Automation") {
            NSWorkspace.shared.open(url)
        }
    }
}

private struct MediaSettings: View {
    @Bindable var media: MediaWidget

    var body: some View {
        Toggle("Hide Media when nothing is playing", isOn: $media.hidesWhenIdle)
            .help("The Media widget leaves the taskbar while Music and Spotify play nothing, and comes back when one starts")
    }
}

private struct MediaFace: View {
    @Environment(WidgetStore.self) private var widgets
    let media: MediaWidget

    var body: some View {
        HStack(spacing: 0) {
            playerIcon
            text
            MediaControls(media: media, size: Win11.mediaButton, font: Win11.mediaSymbol)
                .padding(.leading, Win11.widgetGap)
        }
    }

    @ViewBuilder
    private var playerIcon: some View {
        if let state = media.state {
            let name = AppCatalog.shared.name(for: state.bundleID)
            Button { media.openPlayer() } label: {
                Image(nsImage: AppCatalog.shared.icon(for: state.bundleID))
                    .resizable()
                    .interpolation(.high)
                    .frame(width: Win11.mediaIcon, height: Win11.mediaIcon)
                    .frame(width: Win11.mediaIconCell, height: Win11.cell)
                    .modifier(HoverFill())
            }
            .buttonStyle(.plain)
            .help("Open \(name)")
            .accessibilityLabel("Open \(name)")
        } else {
            Image(systemName: "music.note")
                .font(Win11.mediaSymbol)
                .foregroundStyle(.secondary)
                .frame(width: Win11.mediaIconCell, height: Win11.cell)
                .accessibilityHidden(true)
        }
    }

    @ViewBuilder
    private var text: some View {
        if let state = media.state {
            Button { widgets.toggle(.widget(media.id)) } label: {
                VStack(alignment: .leading, spacing: 0) {
                    Text(state.title).font(Win11.widgetTitleFont)
                    Text(state.artist).font(Win11.widgetSubFont).foregroundStyle(.secondary)
                }
                .lineLimit(1)
                .padding(.horizontal, Win11.widgetGap)
                .frame(width: Win11.mediaText, height: Win11.cell, alignment: .leading)
                .modifier(HoverFill())
            }
            .buttonStyle(.plain)
            .help("\(state.title)\n\(state.artist)")
            .accessibilityLabel("\(state.title), \(state.artist)")
            .accessibilityHint("Shows the track's details")
        } else if let denied = media.denied {
            let name = AppCatalog.shared.name(for: denied)
            Button { media.openAutomationSettings() } label: {
                Text("No Access")
                    .font(Win11.widgetFont)
                    .lineLimit(1)
                    .padding(.horizontal, Win11.widgetGap)
                    .frame(width: Win11.mediaIdleText, height: Win11.cell, alignment: .leading)
                    .modifier(HoverFill())
            }
            .buttonStyle(.plain)
            .help("Rebar is not allowed to control \(name). Click to open Privacy & Security > Automation and turn it on.")
        } else {
            Text("Not Playing")
                .font(Win11.widgetFont)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .padding(.horizontal, Win11.widgetGap)
                .frame(width: Win11.mediaIdleText, height: Win11.cell, alignment: .leading)
        }
    }
}

/// Previous, play or pause, and next: on the taskbar and in the popup.
struct MediaControls: View {
    let media: MediaWidget
    let size: CGFloat
    let font: Font

    var body: some View {
        HStack(spacing: 0) {
            button(.previous, symbol: "backward.fill", label: "Previous")
            button(.playPause, symbol: media.state?.isPlaying == true ? "pause.fill" : "play.fill",
                   label: media.state?.isPlaying == true ? "Pause" : "Play")
            button(.next, symbol: "forward.fill", label: "Next")
        }
        .disabled(!media.hasPlayer || media.denied != nil)
        .opacity(media.hasPlayer && media.denied == nil ? 1 : Win11.dimmed)
    }

    private func button(_ command: MediaCommand, symbol: String, label: String) -> some View {
        Button { media.send(command) } label: {
            Image(systemName: symbol)
                .font(font)
                .frame(width: size, height: size)
                .modifier(HoverFill())
        }
        .buttonStyle(.plain)
        .help(label)
        .accessibilityLabel(label)
    }
}

/// The Media popup: artwork, title, artist, album, progress, and the three buttons.
private struct MediaPopup: View {
    @Environment(\.colorScheme) private var scheme
    let media: MediaWidget

    var body: some View {
        HStack(alignment: .top, spacing: Space.lg) {
            artwork
            if let state = media.state {
                VStack(alignment: .leading, spacing: Space.xs) {
                    Text(state.title).font(.headline).lineLimit(2)
                    Text(state.artist).font(.callout).lineLimit(1)
                    Text(state.album).font(.callout).foregroundStyle(.secondary).lineLimit(1)
                    Spacer(minLength: 0)
                    TimelineView(.periodic(from: .now, by: 1)) { context in
                        let played = media.shownElapsed(at: context.date)
                        VStack(spacing: Space.xs) {
                            SeekBar(media: media, duration: state.duration, played: played)
                            HStack {
                                Text(MediaClock.text(played))
                                Spacer()
                                Text(MediaClock.text(state.duration))
                            }
                            .font(.footnote)
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                            // Under the ends of the track, which is inset by half a thumb.
                            .padding(.horizontal, Win11.seekThumb / 2)
                        }
                    }
                    MediaControls(media: media, size: Win11.popupButton, font: .body)
                        .frame(maxWidth: .infinity)
                }
            } else {
                Text("Not Playing")
                    .font(.headline)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .frame(width: Win11.mediaPopup)
        .frame(minHeight: Win11.artwork)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Media")
    }

    @ViewBuilder
    private var artwork: some View {
        if let image = media.artwork {
            Image(nsImage: image)
                .resizable()
                .aspectRatio(contentMode: .fill)
                .frame(width: Win11.artwork, height: Win11.artwork)
                .clipShape(RoundedRectangle(cornerRadius: Win11.popupRadius))
                .accessibilityHidden(true)
        } else {
            Image(systemName: "music.note")
                .font(.largeTitle)
                .foregroundStyle(.secondary)
                .frame(width: Win11.artwork, height: Win11.artwork)
                .background(Win11.thumbFill(scheme), in: RoundedRectangle(cornerRadius: Win11.popupRadius))
                .accessibilityHidden(true)
        }
    }
}

enum MediaClock {
    /// "1:35"
    static func text(_ seconds: TimeInterval) -> String {
        let total = Int(seconds.rounded(.down))
        return "\(total / 60):" + String(format: "%02d", total % 60)
    }
}

/// The Media popup's progress bar, a Windows 11 slider: drag the thumb or
/// click the bar to jump in the track. The thumb shows under the pointer and
/// while held. A track with no length (a radio stream) cannot be dragged.
private struct SeekBar: View {
    @Environment(\.colorScheme) private var scheme
    let media: MediaWidget
    let duration: TimeInterval
    let played: TimeInterval
    @State private var hovering = false

    private var canSeek: Bool { duration > 0 }

    var body: some View {
        GeometryReader { geometry in
            // The track is inset by half a thumb, so the thumb stays inside the popup at both ends.
            let length = max(geometry.size.width - Win11.seekThumb, 1)
            let filled = Seek.fraction(of: played, duration: duration) * length
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Win11.seekRest(scheme))
                    .frame(height: Win11.seekTrack)
                    .padding(.horizontal, Win11.seekThumb / 2)
                Capsule()
                    .fill(Color.accentColor)
                    .frame(width: filled, height: Win11.seekTrack)
                    .padding(.leading, Win11.seekThumb / 2)
                if canSeek && (hovering || media.held != nil) {
                    thumb.padding(.leading, filled)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .contentShape(Rectangle())
            .onHover { hovering = $0 }
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { drag in
                    guard canSeek else { return }
                    media.held = Seek.time(at: (drag.location.x - Win11.seekThumb / 2) / length, duration: duration)
                }
                .onEnded { drag in
                    guard let time = Seek.time(at: (drag.location.x - Win11.seekThumb / 2) / length, duration: duration) else { return }
                    media.seek(to: time)
                })
        }
        .frame(height: Win11.seekThumb)
        .accessibilityElement()
        .accessibilityLabel("Position")
        .accessibilityValue("\(MediaClock.text(played)) of \(MediaClock.text(duration))")
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: media.skip(by: Seek.step)
            case .decrement: media.skip(by: -Seek.step)
            @unknown default: break
            }
        }
        .help(canSeek ? "Drag to move in the track" : "")
    }

    private var thumb: some View {
        let dot = media.held != nil ? Win11.seekDotHeld : hovering ? Win11.seekDotHover : Win11.seekDot
        return Circle()
            .fill(Win11.seekThumbFill(scheme))
            .frame(width: Win11.seekThumb, height: Win11.seekThumb)
            .shadow(color: .black.opacity(Win11.seekShadow), radius: Win11.edge, y: Win11.edge)
            .overlay(Circle().fill(Color.accentColor).frame(width: dot, height: dot))
            .animation(.easeOut(duration: Win11.popupFade), value: dot)
    }
}
