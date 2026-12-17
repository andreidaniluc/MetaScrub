import Foundation

/// A long-running ExifTool process driven through "-stay_open", so Perl starts once per worker
/// instead of once per file. Each session runs one command at a time on its own queue.
final class ExifToolSession: @unchecked Sendable {
    private let process = Process()
    private let stdinPipe = Pipe()
    private let stdoutPipe = Pipe()
    private let queue = DispatchQueue(label: "scrub.exiftool.\(UUID().uuidString)")
    private var buffer = Data()
    private var counter = 0

    struct Paths {
        let perl: URL
        let script: URL
        let config: URL

        static func fromBundle() throws -> Paths {
            let perl = URL(fileURLWithPath: "/usr/bin/perl")
            guard FileManager.default.isExecutableFile(atPath: perl.path) else { throw ScrubError.perlMissing }
            guard let resources = Bundle.main.resourceURL else { throw ScrubError.missingResource("Resources") }
            let script = resources.appendingPathComponent("exiftool/exiftool")
            let config = resources.appendingPathComponent("scrub_exiftool_config.pl")
            guard FileManager.default.fileExists(atPath: script.path) else { throw ScrubError.missingResource("exiftool") }
            guard FileManager.default.fileExists(atPath: config.path) else { throw ScrubError.missingResource("scrub_exiftool_config.pl") }
            return Paths(perl: perl, script: script, config: config)
        }
    }

    init(paths: Paths) throws {
        process.executableURL = paths.perl
        // "-config" has to come first on ExifTool's command line.
        process.arguments = [paths.script.path, "-config", paths.config.path, "-stay_open", "True", "-@", "-"]
        process.standardInput = stdinPipe
        process.standardOutput = stdoutPipe
        process.standardError = stdoutPipe
        try process.run()
    }

    /// Runs one ExifTool command and returns everything it printed (output, warnings and errors).
    func run(_ arguments: [String]) async throws -> String {
        try await withCheckedThrowingContinuation { continuation in
            queue.async {
                do {
                    continuation.resume(returning: try self.runSync(arguments))
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
    }

    private func runSync(_ arguments: [String]) throws -> String {
        guard process.isRunning else { throw ScrubError.exifToolStopped }
        counter += 1
        // One argument per line; file names with line breaks can't be passed this way.
        var command = ""
        for argument in arguments {
            command += argument.replacingOccurrences(of: "\n", with: " ") + "\n"
        }
        command += "-execute\(counter)\n"
        try stdinPipe.fileHandleForWriting.write(contentsOf: Data(command.utf8))

        let marker = Data("{ready\(counter)}".utf8)
        while true {
            if let range = buffer.range(of: marker) {
                let output = buffer.subdata(in: buffer.startIndex..<range.lowerBound)
                buffer = Data(buffer.subdata(in: range.upperBound..<buffer.endIndex))
                return String(decoding: output, as: UTF8.self)
            }
            let chunk = stdoutPipe.fileHandleForReading.availableData
            if chunk.isEmpty { throw ScrubError.exifToolStopped }
            buffer.append(chunk)
        }
    }

    func shutdown() {
        queue.async {
            guard self.process.isRunning else { return }
            try? self.stdinPipe.fileHandleForWriting.write(contentsOf: Data("-stay_open\nFalse\n".utf8))
            try? self.stdinPipe.fileHandleForWriting.close()
        }
    }
}
