import Foundation

/// Writes idea files to disk (one file per idea, never overwrites).
public struct IdeaWriter: Sendable {
    public let dir: URL

    public init(dir: URL) {
        self.dir = dir
    }

    /// Writes a new idea file; returns its URL. Throws CaptureError.empty for blank text.
    public func write(_ text: String, now: Date = Date()) throws -> URL {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw CaptureError.empty }

        let fm = FileManager.default
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)

        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd-HHmmss"
        let stamp = formatter.string(from: now)

        var url = dir.appendingPathComponent("idea-\(stamp).md")
        var i = 1
        while fm.fileExists(atPath: url.path) {
            url = dir.appendingPathComponent("idea-\(stamp)-\(i).md")
            i += 1
        }
        try Data((trimmed + "\n").utf8).write(to: url, options: .withoutOverwriting)
        return url
    }
}

/// Appends one line per link to each read-later file (append-only).
public struct LinkWriter: Sendable {
    public let files: [URL]

    public init(files: [URL]) {
        self.files = files
    }

    /// The exact line written for a link.
    public static func line(for text: String, now: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            .components(separatedBy: .newlines).filter { !$0.isEmpty }.joined(separator: " ")
        return "- [ ] \(formatter.string(from: now)) \(trimmed)\n"
    }

    /// Appends the line to every file. Throws CaptureError.empty for blank text.
    public func append(_ text: String, now: Date = Date()) throws {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw CaptureError.empty }
        let line = Self.line(for: trimmed, now: now)
        let fm = FileManager.default

        for file in files {
            try fm.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            if !fm.fileExists(atPath: file.path) {
                try Data(("# Read Later\n\n" + line).utf8).write(to: file, options: .withoutOverwriting)
                continue
            }
            let handle = try FileHandle(forUpdating: file)
            defer { try? handle.close() }
            let end = try handle.seekToEnd()
            var prefix = ""
            if end > 0 {
                // make sure we start on a new line
                try handle.seek(toOffset: end - 1)
                if let last = try handle.read(upToCount: 1), last != Data("\n".utf8) { prefix = "\n" }
                try handle.seekToEnd()
            }
            try handle.write(contentsOf: Data((prefix + line).utf8))
        }
    }
}
