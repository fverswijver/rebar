import AppKit
import RebarKit
import ScreenCaptureKit

/// Browser profiles' pictures, for the profile marks when Settings asks for
/// pictures instead of letters. Each is taken from the profile's button in
/// one of its browser windows: Edge keeps no profile names Rebar could match
/// to its picture files, and the button shows the picture the browser uses.
/// Kept on disk, so a pinned profile with no window still shows its picture.
@MainActor @Observable
final class ProfilePictures {
    /// By app icon id ("com.microsoft.edgemac#Work Profile").
    private(set) var pictures: [String: CGImage] = [:]

    /// Nil in test runs: nothing is read or saved.
    @ObservationIgnored private let folder: URL?
    @ObservationIgnored private var taken: Set<String> = []
    @ObservationIgnored private var tries: [String: Int] = [:]
    @ObservationIgnored private var taking: Set<String> = []

    init(folder: URL?) {
        self.folder = folder
        guard let folder, let files = try? FileManager.default.contentsOfDirectory(atPath: folder.path(percentEncoded: false)) else { return }
        for file in files where file.hasSuffix(".png") {
            guard let id = String(file.dropLast(4)).removingPercentEncoding,
                  let source = CGImageSourceCreateWithURL(folder.appending(path: file) as CFURL, nil),
                  let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { continue }
            pictures[id] = image
        }
    }

    /// ~/Library/Application Support/Rebar/Profile Pictures
    static var standardFolder: URL {
        URL.applicationSupportDirectory.appending(path: "Rebar/Profile Pictures", directoryHint: .isDirectory)
    }

    /// Sample pictures in test runs; the real ones from disk otherwise.
    func set(_ picture: CGImage?, for id: String) {
        pictures[id] = picture
        guard let folder, let picture else { return }
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let name = (id.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? id) + ".png"
        guard let data = NSBitmapImageRep(cgImage: picture).representation(using: .png, properties: [:]) else { return }
        try? data.write(to: folder.appending(path: name), options: .atomic)
    }

    /// Takes the picture of each profile in `windows` not taken yet this run,
    /// from one of its windows that is not minimized. Needs Screen Recording,
    /// as thumbnails do; without it the marks keep their letters.
    func take(from windows: [WindowInfo], scanner: WindowScanner) {
        guard folder != nil, Thumbnails.isAllowed else { return }
        let byProfile = Dictionary(grouping: windows.filter { $0.profile != nil && !$0.isMinimized }, by: \.iconID)
        for (id, list) in byProfile {
            guard let window = list.first, !taking.contains(id),
                  BrowserProfiles.takesPicture(taken: taken.contains(id), tries: tries[id, default: 0]) else { continue }
            tries[id, default: 0] += 1
            taking.insert(id)
            scanner.profilePicture(of: window.id) { [weak self] rect in
                Task { @MainActor [weak self] in
                    let picture = if let rect { await Self.capture(window.id, rect: rect) } else { CGImage?.none }
                    guard let self else { return }
                    self.taking.remove(id)
                    guard let picture else { return }
                    self.taken.insert(id)
                    self.set(picture, for: id)
                }
            }
        }
    }

    /// One part of one window, at the display's pixel scale, whatever covers it.
    @concurrent nonisolated private static func capture(_ id: UInt32, rect: CGRect) async -> CGImage? {
        guard let handle = await WindowHandles.shared.find([id])[id] else { return nil }
        let filter = SCContentFilter(desktopIndependentWindow: handle.window)
        let configuration = SCStreamConfiguration()
        let pixels = CGFloat(filter.pointPixelScale)
        configuration.sourceRect = rect
        configuration.width = max(1, Int(rect.width * pixels))
        configuration.height = max(1, Int(rect.height * pixels))
        configuration.showsCursor = false
        configuration.ignoreShadowsSingleWindow = true
        return try? await SCScreenshotManager.captureImage(contentFilter: filter, configuration: configuration)
    }
}
