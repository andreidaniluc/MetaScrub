import Foundation

/// One checkbox in the sidebar. Loaded from categories.json.
struct MetadataCategory: Decodable, Identifiable, Hashable {
    let id: String
    let title: String
    let detail: String
    /// SF Symbol shown on the category's button.
    let symbol: String
    /// A few words shown under the title on the button.
    let short: String
    let defaultRemove: Bool
    /// Tags this category owns. Removed with "-TAG=", restored with "-TAG".
    let tags: [String]
    /// Extra removal arguments that can't be restored tag by tag.
    let removeOnly: [String]
    /// Extra tags to copy back when the category is kept in "remove everything" mode.
    let restore: [String]
    /// Whole blocks to protect from "-all=" when the category is kept.
    let keepBlocks: [String]
    /// True for "Everything else": switches to "-all=" mode.
    let removeAll: Bool
}

struct CategoryConfig: Decodable {
    let version: Int
    /// QuickTime-based formats. For these, "remove everything" deletes the QuickTime and XMP groups by name,
    /// because ExifTool's "-all=" would also drop a video's Content Credentials even when they're kept.
    let videoExtensions: [String]
    let removeAllVideo: [String]
    /// ExifTool warnings that are expected and not worth showing.
    let ignoredWarnings: [String]
    let alwaysKeep: [String]
    let categories: [MetadataCategory]

    static func loadFromBundle() throws -> CategoryConfig {
        guard let url = Bundle.main.url(forResource: "categories", withExtension: "json") else {
            throw ScrubError.missingResource("categories.json")
        }
        return try JSONDecoder().decode(CategoryConfig.self, from: Data(contentsOf: url))
    }

    var defaultRemoveIDs: Set<String> {
        Set(categories.filter(\.defaultRemove).map(\.id))
    }
}

enum ArgumentBuilder {
    /// Builds the exiftool arguments that write a cleaned copy of `input` to `output`.
    /// Mirrors the tested harness: categories own disjoint tags, so removing one never touches another.
    static func cleanArguments(config: CategoryConfig, removing ids: Set<String>, input: URL, output: URL) -> [String] {
        var args = ["-m", "-api", "LargeFileSupport=1", "-o", output.path]
        let removed = config.categories.filter { ids.contains($0.id) }
        let kept = config.categories.filter { !ids.contains($0.id) }
        let removeAll = removed.contains { $0.removeAll }
        let isVideo = config.videoExtensions.contains(input.pathExtension.lowercased())

        if removeAll {
            args += isVideo ? config.removeAllVideo : ["-all="]
            for category in kept {
                args += category.keepBlocks.map { "--" + $0 }
            }
        }
        // Explicit removals run in both modes: "-all=" leaves some TIFF tags in place.
        for category in removed {
            args += category.tags.map { "-" + $0 + "=" }
            args += category.removeOnly
        }
        if removeAll {
            let restore = config.alwaysKeep + kept.flatMap { $0.tags + $0.restore }
            args += ["-tagsFromFile", "@"] + restore.map { "-" + $0 }
        }
        args.append(input.path)
        return args
    }
}

enum ScrubError: LocalizedError {
    case missingResource(String)
    case perlMissing
    case exifToolStopped

    var errorDescription: String? {
        switch self {
        case .missingResource(let name): return "The app is missing \(name). Rebuild it with build.sh."
        case .perlMissing: return "This Mac has no Perl at /usr/bin/perl, which the bundled ExifTool needs."
        case .exifToolStopped: return "ExifTool stopped unexpectedly."
        }
    }
}
