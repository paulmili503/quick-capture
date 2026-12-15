import XCTest
@testable import QuickCaptureCore

/// Lead-owned: checks the real destinations Paul uses (read-only, writes nothing).
final class SmokeTests: XCTestCase {
    func test_real_paths_point_at_pauls_folders() throws {
        let home = FileManager.default.homeDirectoryForCurrentUser
        let paths = Paths()
        XCTAssertEqual(paths.ideasDir.path, home.appendingPathComponent("Notes/ideas").path)
        XCTAssertEqual(paths.readLaterFiles.map(\.lastPathComponent), ["read-later.md", "Read Later.md"])

        var isDir: ObjCBool = false
        guard FileManager.default.fileExists(atPath: paths.ideasDir.path, isDirectory: &isDir) else {
            throw XCTSkip("~/Notes/ideas not present on this machine")
        }
        XCTAssertTrue(isDir.boolValue, "Backburner ideas folder must be a directory")
        let vault = paths.readLaterFiles[1].deletingLastPathComponent()
        XCTAssertTrue(FileManager.default.fileExists(atPath: vault.appendingPathComponent(".obsidian").path),
                      "Read Later.md must live in a real Obsidian vault")
    }

    func test_real_downloads_runs_decode() throws {
        let dir = DownloadsFeed.defaultRunsDir()
        let files = (try? FileManager.default.contentsOfDirectory(atPath: dir.path))?.filter { $0.hasSuffix(".json") } ?? []
        guard !files.isEmpty else { throw XCTSkip("no organizer run logs on this machine") }
        // Wide window: every still-in-place move from Paul's real logs must decode.
        let items = DownloadsFeed.recent(runsDir: dir, now: Date(), window: 3650 * 86_400)
        XCTAssertFalse(items.isEmpty, "real run logs must decode into FiledItems")
        XCTAssertTrue(items.allSatisfy { $0.folder.hasPrefix("~/") })
        XCTAssertEqual(items, items.sorted { $0.date > $1.date || ($0.date == $1.date && $0.name < $1.name) })
    }
}
