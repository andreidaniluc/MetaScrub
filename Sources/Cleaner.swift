import AppKit
import Foundation

/// Loads dropped folders and files, then writes cleaned copies with a small pool of ExifTool workers.
/// Dropping only loads the files. Nothing runs until `start` is called.
@MainActor
final class Cleaner: ObservableObject {
    enum Phase: Equatable { case idle, scanning, ready, running, finished, stopped }

    enum Status: Equatable, Sendable {
        case waiting, working, verified, done, warning, failed, skipped

        var isFinal: Bool { ![.waiting, .working].contains(self) }
    }

    struct Item: Identifiable, Sendable {
        let id = UUID()
        let source: URL
        /// Where the copy goes inside its output folder, e.g. "jpegs/social media/Nepi23443.jpg".
        let relativePath: String
        /// The output folder's name: "<folder> clean" for a dropped folder, "Scrubbed" for loose files.
        let groupName: String
        /// Set when the run starts, once the output location is known.
        var destination: URL?
        let displayName: String
        let bytes: Int64
        let isVideo: Bool
        var status: Status = .waiting
        var note: String?
    }

    nonisolated static let imageExtensions: Set<String> = ["jpg", "jpeg", "jpe", "png", "tif", "tiff", "psd", "psb", "heic", "heif", "webp"]
    nonisolated static let videoExtensions: Set<String> = ["mp4", "mov", "m4v", "3gp"]
    nonisolated static var supportedExtensions: Set<String> { imageExtensions.union(videoExtensions) }

    @Published private(set) var items: [Item] = []
    @Published private(set) var phase: Phase = .idle
    @Published private(set) var isPaused = false
    @Published private(set) var outputRoots: [URL] = []
    @Published private(set) var sourceNames: [String] = []
    @Published private(set) var processedBytes: Int64 = 0
    @Published private(set) var currentName: String?
    @Published var errorMessage: String?
    // View state kept here because SwiftUI's @State needs a compiler plugin that ships only with full Xcode.
    @Published var dropTargeted = false

    private var cancelRequested = false
    private var lastURLs: [URL] = []
    private var startDate: Date?
    private var finishDate: Date?
    private var pausedAt: Date?
    private var pausedTotal: TimeInterval = 0

    // MARK: - Derived values

    var isBusy: Bool { phase == .scanning || phase == .running }
    /// The folder that holds what was dropped. The save panel opens there.
    var droppedParent: URL? { lastURLs.first?.standardizedFileURL.deletingLastPathComponent() }
    var hasResults: Bool { items.contains { $0.status.isFinal } }
    var finishedCount: Int { items.filter { $0.status.isFinal }.count }
    var totalBytes: Int64 { items.reduce(0) { $0 + $1.bytes } }
    var imageCount: Int { items.filter { !$0.isVideo }.count }
    var videoCount: Int { items.filter { $0.isVideo }.count }
    var cleanCount: Int { count(.verified) + count(.done) }
    var problemCount: Int { count(.warning) + count(.failed) }

    func count(_ status: Status) -> Int { items.filter { $0.status == status }.count }

    func bytes(for filter: ReviewFilter) -> Int64 {
        items.filter { filter.matches($0.status) }.reduce(0) { $0 + $1.bytes }
    }

    /// 0...1, weighted by file size so a 1.7 GB TIFF moves the bar more than a small JPEG.
    var progress: Double {
        guard !items.isEmpty else { return 0 }
        let total = totalBytes
        if total > 0 { return min(1, Double(processedBytes) / Double(total)) }
        return Double(finishedCount) / Double(items.count)
    }

    /// Time spent running, not counting pauses.
    var elapsed: TimeInterval {
        guard let start = startDate else { return 0 }
        let end = finishDate ?? Date()
        var paused = pausedTotal
        if let pausedAt { paused += end.timeIntervalSince(pausedAt) }
        return max(0, end.timeIntervalSince(start) - paused)
    }

    var remaining: TimeInterval? {
        guard phase == .running, progress > 0.02, progress < 1 else { return nil }
        return elapsed / progress * (1 - progress)
    }

    // MARK: - Actions

    /// Scans what was dropped and waits for Start.
    func load(urls: [URL]) {
        guard !isBusy, !urls.isEmpty else { return }
        resetRun()
        lastURLs = urls
        items = []
        outputRoots = []
        sourceNames = []
        phase = .scanning

        Task {
            let scan = await Task.detached(priority: .userInitiated) { Self.scan(urls) }.value
            self.items = scan.items
            self.sourceNames = scan.names
            if scan.items.isEmpty {
                self.errorMessage = "No supported files found. MetaScrub handles JPEG, PNG, TIFF, PSD, HEIC, WebP, MP4 and MOV."
                self.phase = .idle
            } else {
                self.phase = .ready
            }
        }
    }

    /// Starts writing copies into `outputBase`. Each dropped folder gets its own "<name> clean" folder there.
    func start(config: CategoryConfig, removing ids: Set<String>, verify: Bool, outputBase: URL) {
        guard phase == .ready else { return }
        resetRun()

        var roots: [String: URL] = [:]
        var ordered: [URL] = []
        for index in items.indices {
            let group = items[index].groupName
            let root: URL
            if let existing = roots[group] {
                root = existing
            } else {
                root = Self.uniqueURL(outputBase.appendingPathComponent(group))
                roots[group] = root
                ordered.append(root)
            }
            items[index].destination = root.appendingPathComponent(items[index].relativePath)
            items[index].status = .waiting
            items[index].note = nil
        }
        outputRoots = ordered

        startDate = Date()
        phase = .running

        Task {
            await self.process(config: config, removing: ids, verify: verify)
            self.finishDate = Date()
            if let pausedAt = self.pausedAt {
                self.pausedTotal += Date().timeIntervalSince(pausedAt)
                self.pausedAt = nil
            }
            self.isPaused = false
            self.currentName = nil
            self.phase = self.cancelRequested ? .stopped : .finished
        }
    }

    /// Workers finish the file they're on, then wait.
    func pause() {
        guard phase == .running, !isPaused else { return }
        isPaused = true
        pausedAt = Date()
    }

    func resume() {
        guard isPaused else { return }
        if let pausedAt { pausedTotal += Date().timeIntervalSince(pausedAt) }
        pausedAt = nil
        isPaused = false
    }

    /// Files already being written finish; the rest are marked skipped.
    func stop() {
        guard phase == .running else { return }
        cancelRequested = true
        resume()
    }

    /// Back to the empty drop zone.
    func clear() {
        guard !isBusy else { return }
        resetRun()
        items = []
        outputRoots = []
        sourceNames = []
        phase = .idle
    }

    /// Load the same folders again, for example to run with other categories. Writes to a new "… clean 2" folder.
    func reload() {
        guard !isBusy, !lastURLs.isEmpty else { return }
        load(urls: lastURLs)
    }

    func reveal(_ urls: [URL]) {
        let existing = urls.filter { FileManager.default.fileExists(atPath: $0.path) }
        guard !existing.isEmpty else { return }
        NSWorkspace.shared.activateFileViewerSelecting(existing)
    }

    func revealOutput() { reveal(outputRoots) }

    private func resetRun() {
        cancelRequested = false
        isPaused = false
        processedBytes = 0
        currentName = nil
        startDate = nil
        finishDate = nil
        pausedAt = nil
        pausedTotal = 0
    }

    // MARK: - Scanning

    private struct ScanResult: Sendable {
        var items: [Item] = []
        var names: [String] = []
    }

    nonisolated private static func scan(_ urls: [URL]) -> ScanResult {
        let fm = FileManager.default
        var result = ScanResult()
        var looseNames: Set<String> = []

        func makeItem(_ file: URL, relativePath: String, group: String, name: String) -> Item {
            let size = (try? file.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
            return Item(source: file, relativePath: relativePath, groupName: group, destination: nil, displayName: name,
                        bytes: Int64(size), isVideo: videoExtensions.contains(file.pathExtension.lowercased()))
        }

        for url in urls {
            let source = url.standardizedFileURL
            var isDirectory: ObjCBool = false
            guard fm.fileExists(atPath: source.path, isDirectory: &isDirectory) else { continue }

            if isDirectory.boolValue {
                let group = source.lastPathComponent + " clean"
                result.names.append(source.lastPathComponent)
                guard let enumerator = fm.enumerator(at: source,
                                                     includingPropertiesForKeys: [.isRegularFileKey, .fileSizeKey],
                                                     options: [.skipsHiddenFiles, .skipsPackageDescendants]) else { continue }
                var found: [Item] = []
                for case let file as URL in enumerator {
                    guard supportedExtensions.contains(file.pathExtension.lowercased()),
                          (try? file.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true else { continue }
                    let relative = relativePath(of: file.standardizedFileURL, in: source)
                    found.append(makeItem(file, relativePath: relative, group: group,
                                          name: source.lastPathComponent + "/" + relative))
                }
                result.items += found.sorted { $0.displayName.localizedStandardCompare($1.displayName) == .orderedAscending }
            } else if supportedExtensions.contains(source.pathExtension.lowercased()) {
                // Loose files share one "Scrubbed" folder; repeated names get a number.
                var name = source.lastPathComponent
                var n = 2
                while looseNames.contains(name.lowercased()) {
                    name = source.deletingPathExtension().lastPathComponent + " \(n)." + source.pathExtension
                    n += 1
                }
                looseNames.insert(name.lowercased())
                result.names.append(source.lastPathComponent)
                result.items.append(makeItem(source, relativePath: name, group: "Scrubbed", name: source.lastPathComponent))
            }
        }
        return result
    }

    nonisolated private static func relativePath(of file: URL, in folder: URL) -> String {
        let base = folder.path.hasSuffix("/") ? folder.path : folder.path + "/"
        return file.path.hasPrefix(base) ? String(file.path.dropFirst(base.count)) : file.lastPathComponent
    }

    /// "Photos clean", then "Photos clean 2", "Photos clean 3"...
    nonisolated static func uniqueURL(_ url: URL) -> URL {
        let fm = FileManager.default
        guard fm.fileExists(atPath: url.path) else { return url }
        var n = 2
        while true {
            let candidate = url.deletingLastPathComponent().appendingPathComponent("\(url.lastPathComponent) \(n)")
            if !fm.fileExists(atPath: candidate.path) { return candidate }
            n += 1
        }
    }

    // MARK: - Processing

    private actor WorkQueue {
        private var next = 0
        private let count: Int
        init(count: Int) { self.count = count }
        func take() -> Int? {
            guard next < count else { return nil }
            defer { next += 1 }
            return next
        }
    }

    private func shouldWait() -> Bool { isPaused && !cancelRequested }
    private func shouldCancel() -> Bool { cancelRequested }

    private func process(config: CategoryConfig, removing ids: Set<String>, verify: Bool) async {
        let paths: ExifToolSession.Paths
        do {
            paths = try ExifToolSession.Paths.fromBundle()
        } catch {
            errorMessage = error.localizedDescription
            markRemaining(.failed, note: error.localizedDescription)
            return
        }

        let workerCount = max(1, min(4, ProcessInfo.processInfo.activeProcessorCount / 2, items.count))
        var sessions: [ExifToolSession] = []
        for _ in 0..<workerCount {
            if let session = try? ExifToolSession(paths: paths) { sessions.append(session) }
        }
        guard !sessions.isEmpty else {
            errorMessage = "Couldn't start ExifTool."
            markRemaining(.failed, note: "Couldn't start ExifTool.")
            return
        }

        let queue = WorkQueue(count: items.count)
        let snapshot = items

        await withTaskGroup(of: Void.self) { group in
            for session in sessions {
                group.addTask {
                    while true {
                        while await self.shouldWait() {
                            try? await Task.sleep(nanoseconds: 200_000_000)
                        }
                        guard let index = await queue.take() else { break }
                        if await self.shouldCancel() {
                            await self.update(index, .skipped, note: "Stopped before this file", addBytes: snapshot[index].bytes)
                            continue
                        }
                        await self.update(index, .working, note: nil, addBytes: 0)
                        let outcome = await Self.clean(item: snapshot[index], session: session, config: config,
                                                       removing: ids, verify: verify)
                        await self.update(index, outcome.status, note: outcome.note, addBytes: snapshot[index].bytes)
                    }
                }
            }
        }
        sessions.forEach { $0.shutdown() }
    }

    private func update(_ index: Int, _ status: Status, note: String?, addBytes: Int64) {
        guard items.indices.contains(index) else { return }
        items[index].status = status
        items[index].note = note
        processedBytes += addBytes
        if status == .working { currentName = items[index].displayName }
    }

    private func markRemaining(_ status: Status, note: String) {
        for index in items.indices where !items[index].status.isFinal {
            items[index].status = status
            items[index].note = note
        }
    }

    private struct Outcome: Sendable {
        let status: Status
        let note: String?
    }

    nonisolated private static func clean(item: Item, session: ExifToolSession, config: CategoryConfig,
                                          removing ids: Set<String>, verify: Bool) async -> Outcome {
        let fm = FileManager.default
        guard let destination = item.destination else {
            return Outcome(status: .failed, note: "No output location was set.")
        }
        let folder = destination.deletingLastPathComponent()
        let ext = item.source.pathExtension
        // Write to a hidden temporary name first, so an interrupted run never leaves a half-written file.
        let temp = folder.appendingPathComponent(".scrub-partial-\(UUID().uuidString).\(ext)")

        do {
            try fm.createDirectory(at: folder, withIntermediateDirectories: true)
            let args = ArgumentBuilder.cleanArguments(config: config, removing: ids, input: item.source, output: temp)
            let log = try await session.run(args)

            let size = (try? fm.attributesOfItem(atPath: temp.path)[.size] as? NSNumber)?.intValue ?? 0
            guard size > 0 else {
                try? fm.removeItem(at: temp)
                return Outcome(status: .failed, note: firstLine(of: log, prefix: "Error") ?? "ExifTool couldn't write this file.")
            }

            var notes: [String] = []
            var status: Status = .done

            if verify {
                let before = try await hash(item.source, session: session)
                let after = try await hash(temp, session: session)
                if let before, let after {
                    if before == after {
                        status = .verified
                    } else {
                        try? fm.removeItem(at: temp)
                        return Outcome(status: .failed, note: "Image or video data changed, so the copy was discarded.")
                    }
                } else {
                    notes.append("Pixel check isn't available for this format")
                }
            }

            let layerInfo = try await session.run(["-s3", "-ImageSourceData", temp.path])
            let hasLayerData = !layerInfo.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            if hasLayerData || ["psd", "psb"].contains(ext.lowercased()) {
                status = .warning
                notes.append("Layered file: data saved inside Photoshop layers isn't touched")
            }

            let warnings = log.split(separator: "\n")
                .map(String.init)
                .filter { $0.hasPrefix("Warning:") }
                .filter { line in !config.ignoredWarnings.contains { line.contains($0) } }
            if let warning = warnings.first {
                status = .warning
                notes.append(warning.replacingOccurrences(of: "Warning: ", with: "")
                    .replacingOccurrences(of: " - \(item.source.path)", with: ""))
            }

            if fm.fileExists(atPath: destination.path) {
                try fm.removeItem(at: destination)
            }
            try fm.moveItem(at: temp, to: destination)
            return Outcome(status: status, note: notes.isEmpty ? nil : notes.joined(separator: ". "))
        } catch {
            try? fm.removeItem(at: temp)
            return Outcome(status: .failed, note: error.localizedDescription)
        }
    }

    nonisolated private static func hash(_ url: URL, session: ExifToolSession) async throws -> String? {
        let output = try await session.run(["-s3", "-api", "ImageHashType=MD5", "-ImageDataHash", url.path])
        let value = output.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty, !value.contains(" ") else { return nil }
        return value
    }

    nonisolated private static func firstLine(of log: String, prefix: String) -> String? {
        log.split(separator: "\n").map(String.init).first { $0.hasPrefix(prefix) }
    }
}
