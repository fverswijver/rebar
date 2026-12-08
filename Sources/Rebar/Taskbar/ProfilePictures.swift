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
    @ObservationIgnored private var taking = false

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

    /// Takes the picture of the profile whose window is in front, if it was
    /// not taken yet this run. Only the front window: a browser dims its
    /// toolbar, the picture too, in every other window. Needs Screen
    /// Recording, as thumbnails do; without it the marks keep their letters.
    func take(from windows: [WindowInfo], active: String?, scanner: WindowScanner) {
        guard folder != nil, Thumbnails.isAllowed, !taking, let active else { return }
        let browser = windows.filter { $0.bundleID == active && $0.profile != nil }
        guard let pid = browser.first?.pid,
              browser.contains(where: { BrowserProfiles.takesPicture(taken: taken.contains($0.iconID), tries: tries[$0.iconID, default: 0]) })
        else { return }
        taking = true
        scanner.frontProfilePicture(pid: pid) { [weak self] found in
            Task { @MainActor [weak self] in
                guard let self else { return }
                defer { self.taking = false }
                guard let found, let window = browser.first(where: { $0.id == found.window }) else { return }
                let id = window.iconID
                guard BrowserProfiles.takesPicture(taken: self.taken.contains(id), tries: self.tries[id, default: 0]) else { return }
                self.tries[id, default: 0] += 1
                guard let picture = await Self.capture(found.window, rect: found.rect) else { return }
                self.taken.insert(id)
                self.set(picture, for: id)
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
