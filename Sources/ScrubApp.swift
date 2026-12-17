import AppKit
import SwiftUI

@main
struct MetaScrubApp: App {
    @StateObject private var options = Options()
    @StateObject private var cleaner = Cleaner()
    @StateObject private var ui = UIState()

    init() {
        // If an ExifTool worker exits, writing to its pipe must raise an error, not kill the app.
        signal(SIGPIPE, SIG_IGN)
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(options)
                .environmentObject(cleaner)
                .environmentObject(ui)
                .frame(minWidth: 1260, minHeight: 760)
                .preferredColorScheme(.dark)
        }
        .windowStyle(.hiddenTitleBar)
        .windowResizability(.contentMinSize)
        .commands {
            CommandGroup(replacing: .newItem) {}
        }
    }
}

/// The checkbox state, saved between launches.
@MainActor
final class Options: ObservableObject {
    let config: CategoryConfig?
    let loadError: String?

    @Published var removeIDs: Set<String> { didSet { save() } }
    /// Where cleaned copies are saved. Remembered between launches as a security-scoped bookmark,
    /// which the sandboxed App Store build needs to write there again.
    @Published private(set) var outputFolder: URL?
    private var accessedFolder: URL?
    @Published var verify: Bool { didSet { UserDefaults.standard.set(verify, forKey: Keys.verify) } }

    private enum Keys {
        static let remove = "removeIDs"
        static let verify = "verifyPixels"
        static let output = "outputFolderBookmark"
    }

    init() {
        var loaded: CategoryConfig?
        var message: String?
        do {
            loaded = try CategoryConfig.loadFromBundle()
        } catch {
            message = error.localizedDescription
        }
        config = loaded
        loadError = message

        let defaults = UserDefaults.standard
        if let saved = defaults.array(forKey: Keys.remove) as? [String] {
            removeIDs = Set(saved)
        } else {
            removeIDs = loaded?.defaultRemoveIDs ?? []
        }
        verify = defaults.object(forKey: Keys.verify) as? Bool ?? true

        if let data = defaults.data(forKey: Keys.output), let url = Self.resolveBookmark(data) {
            useOutputFolder(url)
        }
    }

    /// Asks where to save copies. `suggested` is where the panel opens, usually the dropped folder's parent.
    @discardableResult
    func chooseOutputFolder(suggested: URL?) -> URL? {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.allowsMultipleSelection = false
        panel.prompt = "Save Here"
        panel.message = "Choose where MetaScrub saves the cleaned copies. Your originals are never changed."
        panel.directoryURL = suggested ?? outputFolder
        guard panel.runModal() == .OK, let url = panel.url else { return nil }
        useOutputFolder(url)
        if let data = Self.makeBookmark(url) {
            UserDefaults.standard.set(data, forKey: Keys.output)
        }
        return url
    }

    private func useOutputFolder(_ url: URL) {
        if let previous = accessedFolder {
            previous.stopAccessingSecurityScopedResource()
            accessedFolder = nil
        }
        if url.startAccessingSecurityScopedResource() { accessedFolder = url }
        outputFolder = url
    }

    private static func makeBookmark(_ url: URL) -> Data? {
        if let data = try? url.bookmarkData(options: [.withSecurityScope], includingResourceValuesForKeys: nil, relativeTo: nil) {
            return data
        }
        return try? url.bookmarkData(options: [], includingResourceValuesForKeys: nil, relativeTo: nil)
    }

    private static func resolveBookmark(_ data: Data) -> URL? {
        var stale = false
        if let url = try? URL(resolvingBookmarkData: data, options: [.withSecurityScope], relativeTo: nil, bookmarkDataIsStale: &stale) {
            return url
        }
        return try? URL(resolvingBookmarkData: data, options: [], relativeTo: nil, bookmarkDataIsStale: &stale)
    }

    func binding(for id: String) -> Binding<Bool> {
        Binding(
            get: { self.removeIDs.contains(id) },
            set: { isOn in
                if isOn { self.removeIDs.insert(id) } else { self.removeIDs.remove(id) }
            }
        )
    }

    func toggle(_ id: String) {
        if removeIDs.contains(id) { removeIDs.remove(id) } else { removeIDs.insert(id) }
    }

    func selectAll() { removeIDs = Set(config?.categories.map(\.id) ?? []) }
    func selectNone() { removeIDs = [] }
    func restoreDefaults() { removeIDs = config?.defaultRemoveIDs ?? [] }

    private func save() {
        UserDefaults.standard.set(Array(removeIDs).sorted(), forKey: Keys.remove)
    }
}

/// Which screen is showing and which review list is open.
/// Kept in an ObservableObject because SwiftUI's @State needs a compiler plugin that ships only with full Xcode.
@MainActor
final class UIState: ObservableObject {
    enum Section { case scrub, report }

    @Published var section: Section = .scrub
    @Published var review: ReviewFilter?
}

enum ReviewFilter: String, Identifiable, CaseIterable {
    case clean, notes, failed, skipped, all

    var id: String { rawValue }

    var title: String {
        switch self {
        case .clean: return "Clean"
        case .notes: return "With notes"
        case .failed: return "Failed"
        case .skipped: return "Skipped"
        case .all: return "All files"
        }
    }

    var symbol: String {
        switch self {
        case .clean: return "checkmark.seal.fill"
        case .notes: return "exclamationmark.triangle.fill"
        case .failed: return "xmark.octagon.fill"
        case .skipped: return "forward.fill"
        case .all: return "square.stack.3d.up.fill"
        }
    }

    var color: Color {
        switch self {
        case .clean: return Theme.cyan
        case .notes: return Theme.amber
        case .failed: return Theme.red
        case .skipped: return Theme.violet
        case .all: return Theme.cyan
        }
    }

    func matches(_ status: Cleaner.Status) -> Bool {
        switch self {
        case .clean: return status == .verified || status == .done
        case .notes: return status == .warning
        case .failed: return status == .failed
        case .skipped: return status == .skipped
        case .all: return true
        }
    }
}
