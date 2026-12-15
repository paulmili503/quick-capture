import Foundation

public enum Destination: String, CaseIterable, Sendable {
    case idea, task, link
    
    var filePath: String {
        switch self {
        case .idea: return "idea"
        case .task: return "task"
        case .link: return "link"
        }
    }
}

public enum Router {
    public static func route(_ text: String) -> Destination {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let lowercased = trimmed.lowercased()
        
        // Rule 1: Link - Contains http://, https:// or www.
        if lowercased.contains("http://") || lowercased.contains("https://") || lowercased.contains("www.") {
            return .link
        }
        
        // Rule 2: Task - Starts with "todo" or starts with "-"
        if lowercased.hasPrefix("todo") || trimmed.hasPrefix("-") {
            return .task
        }
        
        // Rule 3: Idea - Everything else
        return .idea
    }
    
    /// "todo: buy milk" -> "buy milk", "- call mom" -> "call mom", "TODO buy x" -> "buy x".
    /// Strips leading whitespace, a leading "todo" (any case) followed by optional ":" ,
    /// or a leading "-"; then trims. If the result is empty, returns the trimmed original.
    public static func cleanTaskTitle(_ text: String) -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        
        // Handle the single character case for dash
        if trimmed.count == 1, trimmed.hasPrefix("-") {
            return trimmed
        }
        
        // Check for leading "todo" (any case)
        let prefix = trimmed.prefix(4)
        if prefix.lowercased() == "todo" {
            let startIndex = trimmed.startIndex
            let endIndex = trimmed.index(startIndex, offsetBy: 4)
            let hasColon = endIndex < trimmed.endIndex && trimmed[endIndex] == ":"
            
            if hasColon {
                // Handle "todo:" case - skip the colon
                let afterColon = trimmed.index(after: endIndex)
                let cleaned = String(trimmed[afterColon...]).trimmingCharacters(in: .whitespacesAndNewlines)
                return cleaned.isEmpty ? "todo" : cleaned
            } else if endIndex == trimmed.endIndex {
                // "todo" is the entire content or followed only by whitespace
                return "todo"
            } else {
                // Handle "todo" followed by content without immediate colon
                let cleaned = String(trimmed[endIndex...]).trimmingCharacters(in: .whitespacesAndNewlines)
                return cleaned.isEmpty ? "todo" : cleaned
            }
        }
        
        // Check for leading "-"
        if trimmed.hasPrefix("-") {
            let afterDash = trimmed.index(after: trimmed.startIndex)
            let cleaned = String(trimmed[afterDash...]).trimmingCharacters(in: .whitespacesAndNewlines)
            
            return cleaned.isEmpty ? "-" : cleaned
        }
        
        return trimmed
    }
}

/// Capturing errors for the Quick Capture system.
public enum CaptureError: Error, Equatable {
    case empty
}

/// Defines the paths for file operations.
public struct Paths: Sendable {
    public let ideasDir: URL            // <home>/Notes/ideas
    public let readLaterFiles: [URL]    // [<home>/Notes/read-later.md, <home>/Documents/Obsidian Vault/Read Later.md]
    
    public init(home: URL = FileManager.default.homeDirectoryForCurrentUser) {
        self.ideasDir = home.appendingPathComponent("Notes/ideas")
        self.readLaterFiles = [
            home.appendingPathComponent("Notes/read-later.md"),
            home.appendingPathComponent("Documents/Obsidian Vault/Read Later.md")
        ]
    }
}

/// Protocol for handling task sinks.
public protocol TaskSink: Sendable {
    func addTask(title: String) async throws
}

/// Writes idea files to disk.
public struct IdeaWriter: Sendable {
    public let dir: URL
    
    public init(dir: URL) {
        self.dir = dir
    }
    
    /// Writes a new idea file; returns its URL. Throws CaptureError.empty for blank text.
    public func write(_ text: String, now: Date = Date()) throws -> URL {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw CaptureError.empty
        }
        
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd-HHmmss"
        let timestamp = formatter.string(from: now)
        let filename = "idea-\(timestamp).md"
        let fileURL = dir.appendingPathComponent(filename)
        
        let content = trimmed + "\n"
        try content.write(to: fileURL, atomically: true, encoding: .utf8)
        
        return fileURL
    }
}

/// Appends link entries to read-later files.
public struct LinkWriter: Sendable {
    public let files: [URL]
    
    public init(files: [URL]) {
        self.files = files
    }
    
    /// Appends the line to every file. Throws CaptureError.empty for blank text.
    public func append(_ text: String, now: Date = Date()) throws {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw CaptureError.empty
        }
        
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd"
        let dateStr = formatter.string(from: now)
        let line = "- [ ] \(dateStr) <\(trimmed)>\n"
        
        for fileURL in files {
            // Create parent directories if needed
            try? FileManager.default.createDirectory(
                at: fileURL.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            
            // Read existing content as Data
            if let existingData = try? FileManager.default.contents(atPath: fileURL.path),
               let content = String(data: existingData, encoding: .utf8) {
                let existingContent = content.hasPrefix("# Read Later") ? content : "# Read Later\n\n" + content
                let newContent = existingContent + line
                try newContent.write(to: fileURL, atomically: true, encoding: .utf8)
            } else {
                // File doesn't exist or can't be read - create with header
                let newContent = "# Read Later\n\n" + line
                try newContent.write(to: fileURL, atomically: true, encoding: .utf8)
            }
        }
    }
}

/// Service for capturing and saving content to different destinations.
public struct CaptureService: Sendable {
    public let paths: Paths
    public let taskSink: any TaskSink
    
    public init(paths: Paths, taskSink: any TaskSink) {
        self.paths = paths
        self.taskSink = taskSink
    }
    
    /// Saves text to the destination; returns a short confirmation:
    /// idea -> "Saved idea", task -> "Added to Reminders", link -> "Saved to Read Later"
    public func save(_ text: String, to destination: Destination, now: Date = Date()) async throws -> String {
        let cleanedText = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanedText.isEmpty else {
            throw CaptureError.empty
        }
        
        switch destination {
        case .idea:
            let writer = IdeaWriter(dir: paths.ideasDir)
            _ = try writer.write(cleanedText, now: now)
            return "Saved idea"
            
        case .task:
            let title = Router.cleanTaskTitle(cleanedText)
            try await taskSink.addTask(title: title)
            return "Added to Reminders"
            
        case .link:
            let writer = LinkWriter(files: paths.readLaterFiles)
            try writer.append(cleanedText, now: now)
            return "Saved to Read Later"
        }
    }
}
