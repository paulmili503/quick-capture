import Foundation

/// Represents a calendar event with its temporal properties.
public struct EventItem: Equatable, Sendable {
    public let title: String
    public let start: Date
    public let end: Date
    public let isAllDay: Bool
    public let calendarTitle: String

    public init(title: String, start: Date, end: Date, isAllDay: Bool, calendarTitle: String) {
        self.title = title
        self.start = start
        self.end = end
        self.isAllDay = isAllDay
        self.calendarTitle = calendarTitle
    }
}

/// Represents a reminder with its completion status and due date.
public struct ReminderItem: Equatable, Sendable {
    public let id: String
    public let title: String
    public let due: Date?
    public let isCompleted: Bool

    public init(id: String, title: String, due: Date?, isCompleted: Bool) {
        self.id = id
        self.title = title
        self.due = due
        self.isCompleted = isCompleted
    }
}

/// Represents a filed download with its location and metadata.
public struct FiledItem: Equatable, Sendable {
    public let name: String
    public let dest: URL
    public let folder: String
    public let date: Date

    public init(name: String, dest: URL, folder: String, date: Date) {
        self.name = name
        self.dest = dest
        self.folder = folder
        self.date = date
    }
}

/// Logic for organizing today's view content.
public enum TodayLogic {
    /// today: events with end > now AND start < startOfTomorrow, sorted all-day first, then by start.
    /// tomorrowFirst: among events starting in [startOfTomorrow, startOfDayAfterTomorrow): the earliest
    /// non-all-day event; if there is none, the first all-day one; else nil.
    public static func events(_ all: [EventItem], now: Date, calendar: Calendar = .current) -> (today: [EventItem], tomorrowFirst: EventItem?) {
        let calendar = calendar
        let startOfToday = calendar.startOfDay(for: now)
        let startOfTomorrow = calendar.date(byAdding: .day, value: 1, to: startOfToday)!
        let startOfDayAfterTomorrow = calendar.date(byAdding: .day, value: 1, to: startOfTomorrow)!

        // Filter events that belong to today: end > now AND start < startOfTomorrow
        let todayEvents = all.filter { event in
            return event.end > now && event.start < startOfTomorrow
        }

        // Sort today events: all-day first, then by start
        let sortedToday = todayEvents.sorted { eventA, eventB in
            if eventA.isAllDay != eventB.isAllDay {
                return eventA.isAllDay
            }
            return eventA.start < eventB.start
        }

        // Find tomorrowFirst: events starting in [startOfTomorrow, startOfDayAfterTomorrow)
        let tomorrowWindow = all.filter { event in
            return event.start >= startOfTomorrow && event.start < startOfDayAfterTomorrow
        }

        // Prefer earliest non-all-day event; if none, use first all-day event
        let nonAllDay = tomorrowWindow.filter { !$0.isAllDay }
        let firstTomorrowNonAllDay = nonAllDay.min { $0.start < $1.start }

        let tomorrowFirst: EventItem? = firstTomorrowNonAllDay ?? tomorrowWindow.first

        return (today: sortedToday, tomorrowFirst: tomorrowFirst)
    }

    /// Incomplete reminders with a due date before startOfTomorrow, sorted by due ascending (ties: title).
    public static func reminders(_ all: [ReminderItem], now: Date, calendar: Calendar = .current) -> [ReminderItem] {
        let calendar = calendar
        let startOfToday = calendar.startOfDay(for: now)
        let startOfTomorrow = calendar.date(byAdding: .day, value: 1, to: startOfToday)!

        // Filter incomplete reminders with due date before startOfTomorrow
        let filtered = all.filter { reminder in
            return !reminder.isCompleted && (reminder.due != nil && reminder.due! < startOfTomorrow)
        }

        // Sort by due ascending, ties by title
        return filtered.sorted { reminderA, reminderB in
            if let dueA = reminderA.due, let dueB = reminderB.due {
                if dueA != dueB {
                    return dueA < dueB
                }
                return reminderA.title < reminderB.title
            }
            return reminderA.title < reminderB.title
        }
    }

    /// due < startOfToday(now).
    public static func isOverdue(_ r: ReminderItem, now: Date, calendar: Calendar = .current) -> Bool {
        guard let due = r.due else { return false }
        let startOfToday = calendar.startOfDay(for: now)
        return due < startOfToday
    }
}

/// Feed of recently filed downloads.
public enum DownloadsFeed {
    /// <home>/.local/state/downloads-organizer/runs
    public static func defaultRunsDir(home: URL = FileManager.default.homeDirectoryForCurrentUser) -> URL {
        return home.appendingPathComponent(".local/state/downloads-organizer/runs")
    }

    /// Reads every *.json in runsDir (unreadable/invalid files are skipped silently). Skips runs with
    /// "undone": true. Uses moves whose "status" == "done" and whose dest still exists (exists(destPath)).
    /// Keeps items with now - date <= window (and date <= now + 60 s). Newest first; ties by name.
    public static func recent(runsDir: URL, now: Date, window: TimeInterval = 86_400,
                              home: URL = FileManager.default.homeDirectoryForCurrentUser,
                              exists: (String) -> Bool = { FileManager.default.fileExists(atPath: $0) }) -> [FiledItem] {
        let runsDir = runsDir
        let home = home
        let exists = exists

        // List JSON files in runs directory
        let fm = FileManager.default
        guard let contents = try? fm.contentsOfDirectory(at: runsDir, includingPropertiesForKeys: [.isRegularFileKey]) else {
            return []
        }

        let jsonFiles = contents.filter { $0.pathExtension == "json" }

        var filedItems: [FiledItem] = []

        for file in jsonFiles {
            let fileURL = runsDir.appendingPathComponent(file.lastPathComponent)
            let jsonData = try? Data(contentsOf: fileURL)
            guard let json = jsonData, let jsonDict = try? JSONSerialization.jsonObject(with: json) as? [String: Any] else {
                continue
            }

            // Skip runs with "undone": true
            if let undone = jsonDict["undone"] as? Bool, undone {
                continue
            }

            // Parse date from "started" field using ISO8601DateFormatter with regex stripping of fractional seconds
            guard let startedStr = jsonDict["started"] as? String,
                  let date = parseStartedDate(startedStr) else {
                continue
            }

            // Parse moves with status == "done"
            if let moves = jsonDict["moves"] as? [[String: Any]] {
                for move in moves where move["status"] as? String == "done" {
                    if let destPath = move["dest"] as? String, exists(destPath) {
                        let dest = URL(fileURLWithPath: destPath)
                        let name = dest.lastPathComponent

                        // Compute folder path with home prefix replacement
                        let parentPath = dest.deletingLastPathComponent().path
                        let folder = folderPath(for: parentPath, home: home)

                        let item = FiledItem(name: name, dest: dest, folder: folder, date: date)
                        filedItems.append(item)
                    }
                }
            }
        }

        // Keep items with now - date <= window and date <= now + 60s
        filedItems = filedItems.filter { item in
            let timeDelta = now.timeIntervalSince(item.date)
            return timeDelta <= window && timeDelta >= -60
        }

        // Sort by date descending (newest first), ties by name
        filedItems.sort { $0.date > $1.date || ($0.date == $1.date && $0.name < $1.name) }

        return filedItems
    }

    /// Parses the "started" date string, stripping fractional seconds if present.
    private static func parseStartedDate(_ started: String) -> Date? {
        let plain = started.replacingOccurrences(of: #"\.\d+"#, with: "", options: .regularExpression)
        return ISO8601DateFormatter().date(from: plain)
    }

    /// Computes folder path with home prefix replacement.
    private static func folderPath(for path: String, home: URL) -> String {
        let homePath = home.path.hasPrefix("/") ? home.path : "/\(home.path)"
        let nsPath = path as NSString

        // Check if path starts with home prefix
        let isSameOrWithinHome = nsPath.length >= homePath.count &&
            nsPath.hasPrefix(homePath)

        var relativePath: String

        if isSameOrWithinHome {
            // Calculate the start index for relative path
            let startLoc = homePath.count
            let endLoc = nsPath.length
            let range = NSRange(location: startLoc, length: endLoc - startLoc)

            if range.location != NSNotFound && range.length > 0 {
                // Extract the relative portion after the home prefix
                relativePath = nsPath.substring(with: range)
            } else {
                // Path equals or closely matches home
                relativePath = ""
            }
        } else {
            // Path does not start with home prefix; use path as-is
            relativePath = path
        }

        // If no relative path, return "~", otherwise return the path with leading "/"
        if relativePath.isEmpty {
            return "~"
        }
        return relativePath.hasPrefix("/") ? relativePath : "/" + relativePath
    }
}

// MARK: - Date Parsing Helper

extension ISO8601DateFormatter {
    /// Parses date strings with fractional seconds by stripping the fraction before parsing.
    static func parseWithFraction(_ dateString: String) -> Date? {
        let pattern = "\\.[0-9]+"
        if let regex = try? NSRegularExpression(pattern: pattern) {
            let range = NSRange(location: 0, length: dateString.count)
            let cleanString = regex.stringByReplacingMatches(in: dateString, options: [], range: range, withTemplate: "")
            return ISO8601DateFormatter().date(from: cleanString)
        }
        return ISO8601DateFormatter().date(from: dateString)
    }
}
