import Foundation
import SwiftData

/// An app whose icon stays on the taskbar when it is closed.
@Model
final class PinnedApp {
    var bundleID: String
    var position: Int = 0

    init(bundleID: String, position: Int) {
        self.bundleID = bundleID
        self.position = position
    }
}

/// Reads and writes the pinned apps, in taskbar order.
final class PinStore {
    /// The context does not keep its container alive, so the store does.
    private let container: ModelContainer
    private var context: ModelContext { container.mainContext }

    init(container: ModelContainer) {
        self.container = container
    }

    func load() -> [String] {
        let all = (try? context.fetch(FetchDescriptor<PinnedApp>(sortBy: [SortDescriptor(\.position)]))) ?? []
        return all.map(\.bundleID)
    }

    /// Replaces the saved list with `bundleIDs`, in that order.
    func save(_ bundleIDs: [String]) {
        let old = (try? context.fetch(FetchDescriptor<PinnedApp>())) ?? []
        for pin in old { context.delete(pin) }
        for (index, id) in bundleIDs.enumerated() {
            context.insert(PinnedApp(bundleID: id, position: index))
        }
        try? context.save()
    }
}
