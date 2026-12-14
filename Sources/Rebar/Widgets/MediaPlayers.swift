import AppKit
import RebarKit

enum MediaCommand: String {
    case previous, playPause, next
}

/// What a player said when asked what it is playing.
enum PlayerAnswer {
    /// The track, or nil when the player has none.
    case state(PlayerState?)
    /// macOS does not let Rebar control this app.
    case denied
    /// No answer in time. Keep what was known.
    case unknown
}

/// Where the Media widget gets what is playing: Music and Spotify, or samples in test runs.
protocol PlayerSource: AnyObject {
    /// The players that are open now. A closed player is never asked, so asking never opens one.
    func running() -> [String]
    func poll(_ bundleIDs: [String]) async -> [String: PlayerAnswer]
    func send(_ command: MediaCommand, to bundleID: String) async
    /// Moves the player to `seconds` into its track.
    func seek(to seconds: TimeInterval, of bundleID: String) async
    func artwork(of bundleID: String) async -> NSImage?
    /// Called when a player says its track or state changed.
    var onChange: () -> Void { get set }
    /// How often the widget polls as a safety net (longer when push notifications cover updates).
    func pollInterval(hasPlayer: Bool, popupOpen: Bool) -> Duration
}

extension PlayerSource {
    func pollInterval(hasPlayer: Bool, popupOpen: Bool) -> Duration {
        .seconds(hasPlayer ? 2 : 5)
    }
}

/// Runs AppleScript off the main thread, one script at a time.
nonisolated final class ScriptRunner: @unchecked Sendable {
    struct Result: Sendable {
        var text: String?
        var data: Data?
        var error: Int?
    }

    private let queue = DispatchQueue(label: "com.verswfi.rebar.players", qos: .utility)
    private var compiled: [String: NSAppleScript] = [:]

    func run(_ source: String) async -> Result {
        await withCheckedContinuation { continuation in
            queue.async {
                guard let script = self.compiled[source] ?? NSAppleScript(source: source) else {
                    continuation.resume(returning: Result(error: -1))
                    return
                }
                self.compiled[source] = script
                var error: NSDictionary?
                let value = script.executeAndReturnError(&error)
                if let error {
                    continuation.resume(returning: Result(error: error[NSAppleScript.errorNumber] as? Int ?? -1))
                } else {
                    continuation.resume(returning: Result(text: value.stringValue, data: value.data))
                }
            }
        }
    }
}

/// Music and Spotify through their public AppleScript interface. macOS asks
/// the user once per app whether Rebar may control it.
final class ScriptPlayers: PlayerSource {
    static let music = "com.apple.Music"
    static let spotify = "com.spotify.client"
    private static let notAllowed = -1743

    var onChange: () -> Void = {}
    private let runner = ScriptRunner()
    private var tokens: [NSObjectProtocol] = []
    /// Cached running Music/Spotify bundle IDs, kept in step by workspace notifications
    /// so `running()` never blocks the main thread with LaunchServices XPC.
    private var runningIDs: [String] = []
    private static let supported = [music, spotify]

    init() {
        refreshRunning()
        // Both apps post a notification when the track or state changes, so the widget follows at once.
        for name in ["com.apple.Music.playerInfo", "com.spotify.client.PlaybackStateChanged"] {
            tokens.append(DistributedNotificationCenter.default().addObserver(forName: Notification.Name(name), object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.onChange() }
            })
        }
        let workspace = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didLaunchApplicationNotification, NSWorkspace.didTerminateApplicationNotification] {
            tokens.append(workspace.addObserver(forName: name, object: nil, queue: .main) { [weak self] note in
                let id = (note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)?.bundleIdentifier
                MainActor.assumeIsolated {
                    guard let self, id == nil || Self.supported.contains(id!) else { return }
                    self.refreshRunning()
                    self.onChange()
                }
            })
        }
    }

    private func refreshRunning() {
        runningIDs = Self.supported.filter { !NSRunningApplication.runningApplications(withBundleIdentifier: $0).isEmpty }
    }

    func running() -> [String] { runningIDs }

    /// Music and Spotify push track and playback changes via distributed
    /// notifications, so while the popup is closed only a slow safety poll runs;
    /// while the popup is open, poll every 2 s to keep the seek bar synced.
    func pollInterval(hasPlayer: Bool, popupOpen: Bool) -> Duration {
        if !hasPlayer { return .seconds(15) }
        return .seconds(popupOpen ? 2 : 10)
    }

    private func tell(_ bundleID: String, _ body: String) -> String {
        """
        set d to character id 31
        with timeout of 2 seconds
            tell application id "\(bundleID)"
                \(body)
            end tell
        end timeout
        """
    }

    func poll(_ bundleIDs: [String]) async -> [String: PlayerAnswer] {
        var answers: [String: PlayerAnswer] = [:]
        for id in bundleIDs {
            let result = await runner.run(tell(id, """
                set ps to player state
                        if ps is stopped then return "stopped"
                        set s to "paused"
                        if ps is playing then set s to "playing"
                        set t to current track
                        return s & d & (name of t) & d & (artist of t) & d & (album of t) & d & (duration of t) & d & (player position)
                """))
            if result.error == Self.notAllowed {
                answers[id] = .denied
            } else if let text = result.text {
                answers[id] = .state(PlayerPick.parse(text, bundleID: id, durationInMilliseconds: id == Self.spotify))
            } else {
                answers[id] = .unknown
            }
        }
        return answers
    }

    func send(_ command: MediaCommand, to bundleID: String) async {
        let verb = switch command {
        case .previous: "previous track"
        case .playPause: "playpause"
        case .next: "next track"
        }
        _ = await runner.run(tell(bundleID, verb))
    }

    func seek(to seconds: TimeInterval, of bundleID: String) async {
        // Both take seconds, though Spotify reports a track's length in milliseconds.
        // A point, never a comma: this is script source, not text for people.
        let value = String(format: "%.2f", locale: Locale(identifier: "en_US_POSIX"), max(seconds, 0))
        _ = await runner.run(tell(bundleID, "set player position to \(value)"))
    }

    func artwork(of bundleID: String) async -> NSImage? {
        if bundleID == Self.spotify {
            // Spotify gives the address of the cover on its own servers.
            let result = await runner.run(tell(bundleID, "return artwork url of current track"))
            guard let text = result.text, let url = URL(string: text), url.scheme == "https",
                  let (data, _) = try? await URLSession.shared.data(from: url) else { return nil }
            return NSImage(data: data)
        }
        let result = await runner.run(tell(bundleID, "return raw data of artwork 1 of current track"))
        return result.data.flatMap(NSImage.init(data:))
    }
}

/// A made-up player for snapshots and the self-test. Commands are recorded, never sent.
final class SamplePlayers: PlayerSource {
    static let track = PlayerState(bundleID: ScriptPlayers.music, isPlaying: true, title: "Northern Lights on the Open Water",
                                   artist: "The Lakes", album: "Open Water", duration: 245, position: 95)
    var onChange: () -> Void = {}
    var states = [track]
    var isDenied = false
    var log: [String] = []

    func running() -> [String] { isDenied ? [ScriptPlayers.music] : states.map(\.bundleID) }

    func poll(_ bundleIDs: [String]) async -> [String: PlayerAnswer] {
        if isDenied { return [ScriptPlayers.music: .denied] }
        return Dictionary(uniqueKeysWithValues: states.map { ($0.bundleID, PlayerAnswer.state($0)) })
    }

    func send(_ command: MediaCommand, to bundleID: String) async {
        log.append("\(command.rawValue) \(bundleID)")
        guard let index = states.firstIndex(where: { $0.bundleID == bundleID }) else { return }
        switch command {
        case .playPause: states[index].isPlaying.toggle()
        case .next: states[index].title = "Next Song"
        case .previous: states[index].title = "Previous Song"
        }
    }

    func seek(to seconds: TimeInterval, of bundleID: String) async {
        log.append("seek \(Int(seconds.rounded())) \(bundleID)")
        guard let index = states.firstIndex(where: { $0.bundleID == bundleID }) else { return }
        states[index].position = seconds
    }

    func artwork(of bundleID: String) async -> NSImage? {
        NSImage(size: NSSize(width: 96, height: 96), flipped: false) { rect in
            NSGradient(colors: [.systemTeal, .systemIndigo])?.draw(in: rect, angle: 60)
            return true
        }
    }
}
