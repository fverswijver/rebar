import AppKit
import Collaboration
import WindifyBarKit

/// Where Start gets its apps, recent files, and account. Test runs use samples.
protocol StartSource: AnyObject {
    /// The time "2h ago" is counted from.
    var now: Date { get }
    var accountName: String { get }
    var accountPicture: NSImage? { get }
    /// True until the user has been asked to let WindifyBar see Desktop,
    /// Documents, and Downloads. Until then macOS leaves their files out.
    var needsFolderAccess: Bool { get }
    /// Makes macOS ask, once per folder.
    func askForFolders() async
    func apps() async -> [LibraryApp]
    func recentFiles() async -> [RecentFile]
}

/// The real Mac: the Applications folders, Spotlight, and the logged-in account.
final class LiveStartSource: StartSource {
    var now: Date { Date() }
    let accountName = NSFullUserName()
    let accountPicture = CBUserIdentity(posixUID: getuid(), authority: .default())?.image

    private(set) var needsFolderAccess = !TaskbarSettings.shared.defaults.bool(forKey: "start.askedFolders")

    func askForFolders() async {
        await Self.touchFolders()
        needsFolderAccess = false
        TaskbarSettings.shared.defaults.set(true, forKey: "start.askedFolders")
    }

    /// Looking into a protected folder is what makes macOS ask.
    @concurrent nonisolated private static func touchFolders() async {
        for folder in [FileManager.SearchPathDirectory.desktopDirectory, .documentDirectory, .downloadsDirectory] {
            guard let url = FileManager.default.urls(for: folder, in: .userDomainMask).first else { continue }
            _ = try? FileManager.default.contentsOfDirectory(atPath: url.path)
        }
    }

    func apps() async -> [LibraryApp] {
        await Self.scan(home: NSHomeDirectory(), own: Bundle.main.bundleIdentifier)
    }

    /// Every app in the Applications folders, one folder deep. Off the main
    /// thread: it reads a few hundred Info.plist files.
    @concurrent nonisolated private static func scan(home: String, own: String?) async -> [LibraryApp] {
        let manager = FileManager.default
        let roots = ["/Applications", "/Applications/Utilities", "/System/Applications", "/System/Applications/Utilities",
                     home + "/Applications"]
        var found: [LibraryApp] = []
        func add(_ url: URL, countsAsAdded: Bool) {
            guard let bundle = Bundle(url: url), let id = bundle.bundleIdentifier, id != own else { return }
            let name = manager.displayName(atPath: url.path).replacingOccurrences(of: ".app", with: "")
            // An update of macOS re-adds every system app: only the user's folders say "recently added".
            let added = countsAsAdded ? (try? url.resourceValues(forKeys: [.addedToDirectoryDateKey]))?.addedToDirectoryDate : nil
            found.append(LibraryApp(bundleID: id, name: name,
                                    category: bundle.object(forInfoDictionaryKey: "LSApplicationCategoryType") as? String, added: added))
        }
        for root in roots {
            let user = !root.hasPrefix("/System")
            let items = (try? manager.contentsOfDirectory(at: URL(fileURLWithPath: root), includingPropertiesForKeys: [.isDirectoryKey],
                                                          options: [.skipsHiddenFiles])) ?? []
            for item in items {
                if item.pathExtension == "app" {
                    add(item, countsAsAdded: user)
                } else if user, item.lastPathComponent != "Utilities",
                          (try? item.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true {
                    let inner = (try? manager.contentsOfDirectory(at: item, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])) ?? []
                    for app in inner where app.pathExtension == "app" { add(app, countsAsAdded: true) }
                }
            }
        }
        return AppLibrary.unique(found)
    }

    /// The files the user opened in the last 30 days, newest first, from Spotlight.
    func recentFiles() async -> [RecentFile] {
        await withCheckedContinuation { continuation in
            RecentQuery(home: NSHomeDirectory()) { continuation.resume(returning: $0) }.start()
        }
    }
}

/// One Spotlight search for recently opened files. It keeps itself alive
/// until it has answered once.
final class RecentQuery {
    private let query = NSMetadataQuery()
    private let home: String
    private var done: (([RecentFile]) -> Void)?
    private var token: NSObjectProtocol?
    private var hold: RecentQuery?
    /// How many items Spotlight gave last time, before any were left out: `WindifyBar --perf` prints it.
    static var lastCount = 0
    /// More than Recommended shows, so removed files can be skipped.
    private static let wanted = 24

    init(home: String, done: @escaping ([RecentFile]) -> Void) {
        self.home = home
        self.done = done
    }

    func start() {
        hold = self
        let since = Date().addingTimeInterval(-30 * 86400)
        query.predicate = NSPredicate(format: "kMDItemLastUsedDate >= %@", since as NSDate)
        query.searchScopes = [NSMetadataQueryUserHomeScope]
        query.sortDescriptors = [NSSortDescriptor(key: kMDItemLastUsedDate as String, ascending: false)]
        token = NotificationCenter.default.addObserver(forName: .NSMetadataQueryDidFinishGathering, object: query, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.finish() }
        }
        query.start()
        // Spotlight that is busy or turned off must not leave Recommended waiting.
        Task {
            try? await Task.sleep(for: .seconds(3))
            finish()
        }
    }

    private func finish() {
        guard let done else { return }
        self.done = nil
        query.disableUpdates()
        RecentQuery.lastCount = query.resultCount
        var files: [RecentFile] = []
        for index in 0..<query.resultCount {
            guard files.count < Self.wanted else { break }
            guard let item = query.result(at: index) as? NSMetadataItem,
                  let path = item.value(forAttribute: NSMetadataItemPathKey) as? String,
                  let used = item.value(forAttribute: kMDItemLastUsedDate as String) as? Date else { continue }
            let tree = item.value(forAttribute: kMDItemContentTypeTree as String) as? [String] ?? []
            if Recommended.isListed(path: path, home: home, isFolder: tree.contains("public.folder") && !tree.contains("com.apple.package"),
                                    isApp: tree.contains("com.apple.application")) {
                files.append(RecentFile(path: path, lastUsed: used))
            }
        }
        query.stop()
        if let token { NotificationCenter.default.removeObserver(token) }
        done(files)
        hold = nil
    }
}

/// Fixed apps, files, and account for snapshots and the self-test. The
/// bundle ids are apps every Mac has, so real icons show.
final class SampleStartSource: StartSource {
    static let sampleNow = Date(timeIntervalSince1970: 1_796_659_200) // 2026-12-07 16:00 UTC
    var now: Date { Self.sampleNow }
    let accountName = "Alex Morgan"
    let accountPicture: NSImage? = nil
    var files = SampleStartSource.sampleFiles
    var library = SampleStartSource.sampleApps
    var needsFolderAccess = false
    private(set) var asked = 0

    func askForFolders() async {
        asked += 1
        needsFolderAccess = false
    }

    func apps() async -> [LibraryApp] { library }
    func recentFiles() async -> [RecentFile] { files }

    static let pinned = ["com.apple.Safari", "com.apple.mail", "com.apple.Notes", "com.apple.iCal", "com.apple.Music", "com.apple.Terminal"]

    static var sampleFiles: [RecentFile] {
        [("Documents/Quarterly plan.pages", 0.4), ("Desktop/Screenshot 2026-12-07.png", 2.1), ("Downloads/Invoice 1042.pdf", 5),
         ("Documents/Budget 2027.numbers", 26), ("Documents/Notes from Monday.txt", 80)].map { name, hours in
            RecentFile(path: "/Users/alex/\(name)", lastUsed: sampleNow.addingTimeInterval(-hours * 3600))
        }
    }

    static var sampleApps: [LibraryApp] {
        func make(_ category: String, _ ids: [(String, String)]) -> [LibraryApp] {
            ids.map { LibraryApp(bundleID: $0.0, name: $0.1, category: "public.app-category.\(category)") }
        }
        var apps = make("productivity", [("com.apple.Safari", "Safari"), ("com.apple.mail", "Mail"), ("com.apple.iCal", "Calendar"),
                                         ("com.apple.Notes", "Notes"), ("com.apple.reminders", "Reminders"), ("com.apple.AddressBook", "Contacts"),
                                         ("com.apple.TextEdit", "TextEdit"), ("com.apple.freeform", "Freeform")])
        apps += make("utilities", [("com.apple.Terminal", "Terminal"), ("com.apple.calculator", "Calculator"),
                                   ("com.apple.ActivityMonitor", "Activity Monitor"), ("com.apple.DiskUtility", "Disk Utility"),
                                   ("com.apple.Console", "Console"), ("com.apple.systempreferences", "System Settings"),
                                   ("com.apple.Preview", "Preview"), ("com.apple.finder", "Finder")])
        apps += make("entertainment", [("com.apple.Music", "Music"), ("com.apple.TV", "TV"), ("com.apple.podcasts", "Podcasts"),
                                       ("com.apple.PhotoBooth", "Photo Booth")])
        apps += make("photography", [("com.apple.Photos", "Photos"), ("com.apple.QuickTimePlayerX", "QuickTime Player"),
                                     ("com.apple.Image_Capture", "Image Capture")])
        apps += make("reference", [("com.apple.Maps", "Maps"), ("com.apple.weather", "Weather"), ("com.apple.stocks", "Stocks"),
                                   ("com.apple.iBooksX", "Books"), ("com.apple.Dictionary", "Dictionary")])
        apps += make("social-networking", [("com.apple.MobileSMS", "Messages"), ("com.apple.FaceTime", "FaceTime")])
        // Two recently added apps, for Recommended.
        apps.append(LibraryApp(bundleID: "com.apple.ScriptEditor2", name: "Script Editor", category: "public.app-category.developer-tools",
                               added: sampleNow.addingTimeInterval(-86400)))
        apps.append(LibraryApp(bundleID: "com.apple.Automator", name: "Automator", category: "public.app-category.developer-tools",
                               added: sampleNow.addingTimeInterval(-3 * 86400)))
        return apps
    }
}
