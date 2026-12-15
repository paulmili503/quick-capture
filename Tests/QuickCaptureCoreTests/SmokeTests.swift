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
}
