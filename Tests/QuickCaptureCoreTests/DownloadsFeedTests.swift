import XCTest
@testable import QuickCaptureCore

/// Extension to provide subpaths API compatible with path argument label
extension FileManager {
    func subpaths(atPath basePath: String) throws -> [String] {
        guard let enumerator = enumerator(at: URL(fileURLWithPath: basePath), includingPropertiesForKeys: nil) else {
            return []
        }
        var files: [String] = []
        for case let file as String in enumerator {
            files.append(file)
        }
        return files
    }
}

final class DownloadsFeedTests: XCTestCase {

    private let home: URL = URL(fileURLWithPath: "/Users/test")
    private var now: Date!

    override func setUp() {
        super.setUp()
        // ISO8601DateFormatter().date(from: "2026-12-14T15:00:00-10:00")!
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        now = formatter.date(from: "2026-12-14T15:00:00-10:00")!
    }

    // MARK: - Test 1: test_parses_six_digit_fraction

    func test_parses_six_digit_fraction() {
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try? FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)

        // Create run file with started "2026-12-14T11:31:16.315129-10:00" (6 fractional digits)
        let started = "2026-12-14T11:31:16.315129-10:00"
        let jsonDict: [String: Any] = [
            "run_id": "20261214-113116-314962",
            "started": started,
            "undone": false,
            "created_dirs": ["/Users/test/Downloads/Sorted/Installers"],
            "moves": [
                [
                    "src": "/Users/test/Downloads/Installers/source.dmg",
                    "dest": "/Users/test/Downloads/Sorted/Installers/a.dmg",
                    "status": "done"
                ]
            ]
        ]

        let runFile = tempDir.appendingPathComponent("20261214-113116-314962.json")
        let installersDir = tempDir.appendingPathComponent("Downloads/Sorted/Installers")
        do {
            try FileManager.default.createDirectory(at: installersDir, withIntermediateDirectories: true)
            
            // Create the destination file a.dmg
            let aDmgFile = installersDir.appendingPathComponent("a.dmg")
            try writeJSON(aDmgFile, ["test": "a.dmg"])
            
            try? writeJSON(runFile, jsonDict)
        } catch {
            XCTFail("Failed to set up test environment: \(error.localizedDescription)")
        }

        // Get all files and verify the destination file exists
        let files = try? FileManager.default.subpaths(atPath: tempDir.path)
        let aDmgPath = "Downloads/Sorted/Installers/a.dmg"
        let aDmgExists = files?.contains(aDmgPath) ?? false
        
        let items = DownloadsFeed.recent(
            runsDir: tempDir,
            now: now,
            home: home,
            exists: { path in
                if path.contains("a.dmg") {
                    return aDmgExists
                }
                return true
            }
        )

        XCTAssertEqual(items.count, 1, "Should have 1 item")
        XCTAssertEqual(items[0].name, "a.dmg", "Item name should be a.dmg")
        XCTAssertEqual(items[0].folder, "/Downloads/Sorted/Installers", "Folder path")
        XCTAssertNotNil(items[0].date, "Date should be set")
    }

    // MARK: - Test 2: test_skips_undone_runs

    func test_skips_undone_runs() {
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try? FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)

        // Create run file with "undone": true
        let jsonDict: [String: Any] = [
            "run_id": "20261214-120000-123456",
            "started": "2026-12-14T12:00:00-10:00",
            "undone": true,
            "moves": [
                [
                    "src": "/Users/test/Downloads/source.txt",
                    "dest": "/Users/test/Downloads/processed.txt",
                    "status": "done"
                ]
            ]
        ]

        let runFile = tempDir.appendingPathComponent("20261214-120000-123456.json")
        try? writeJSON(runFile, jsonDict)

        let items = DownloadsFeed.recent(
            runsDir: tempDir,
            now: now,
            home: home,
            exists: { _ in true }
        )

        XCTAssertEqual(items.count, 0, "Undone runs should be skipped")
    }

    // MARK: - Test 3: test_skips_non_done_moves

    func test_skips_non_done_moves() {
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try? FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)

        // Create run file with moves having status "undone"
        let jsonDict: [String: Any] = [
            "run_id": "20261214-130000-234567",
            "started": "2026-12-14T13:00:00-10:00",
            "undone": false,
            "moves": [
                [
                    "src": "/Users/test/Downloads/source1.txt",
                    "dest": "/Users/test/Downloads/Sorted/file1.txt",
                    "status": "undone"
                ],
                [
                    "src": "/Users/test/Downloads/source2.txt",
                    "dest": "/Users/test/Downloads/Sorted/file2.txt",
                    "status": "undone"
                ]
            ]
        ]

        let runFile = tempDir.appendingPathComponent("20261214-130000-234567.json")
        try? writeJSON(runFile, jsonDict)

        let items = DownloadsFeed.recent(
            runsDir: tempDir,
            now: now,
            home:home,
            exists: { _ in true }
        )

        XCTAssertEqual(items.count, 0, "Moves with status != 'done' should be skipped")
    }

    // MARK: - Test 4: test_skips_missing_dest

    func test_skips_missing_dest() {
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try? FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)

        // Create run file with all destinations missing
        let jsonDict: [String: Any] = [
            "run_id": "20261214-140000-345678",
            "started": "2026-12-14T14:00:00-10:00",
            "undone": false,
            "moves": [
                [
                    "src": "/Users/test/Downloads/source.txt",
                    "dest": "/Users/test/Downloads/Missing/dest.txt",
                    "status": "done"
                ]
            ]
        ]

        let runFile = tempDir.appendingPathComponent("20261214-140000-345678.json")
        try? writeJSON(runFile, jsonDict)

        let items = DownloadsFeed.recent(
            runsDir: tempDir,
            now:now,
            home:home,
            exists: { _ in false }
        )

        XCTAssertEqual(items.count, 0, "Items with missing destinations should be skipped")
    }

    // MARK: - Test 5: test_window_24h

    func test_window_24h() {
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try? FileManager.default.createDirectory(at:tempDir, withIntermediateDirectories: true)

        // Create two run files
        // First: 2026-12-13T14:00:00-10:00 (excluded - outside 24h window, > 24h old)
        let run1: [String: Any] = [
            "run_id": "20261213-140000-111111",
            "started": "2026-12-13T14:00:00-10:00",
            "undone": false,
            "moves": [
                ["src": "/source1.txt", "dest": "/Users/test/Excluded/old.txt", "status": "done"]
            ]
        ]

        // Second: 2026-12-13T16:00:00-10:00 (included - within 24h window)
        let run2: [String: Any] = [
            "run_id": "20261213-160000-222222",
            "started": "2026-12-13T16:00:00-10:00",
            "undone": false,
            "moves": [
                ["src": "/source2.txt", "dest": "/Users/test/Included/new.txt", "status": "done"]
            ]
        ]

        let file1 = tempDir.appendingPathComponent("20261213-140000-111111.json")
        let file2 = tempDir.appendingPathComponent("20261213-160000-222222.json")
        try? writeJSON(file1, run1)
        try? writeJSON(file2, run2)

        let items = DownloadsFeed.recent(
            runsDir: tempDir,
            now:now,
            window: 86_400,
            home:home,
            exists: { _ in true }
        )

        XCTAssertEqual(items.count, 1, "Should have 1 item from 2026-12-13T16:00:00-10:00")
        XCTAssertEqual(items[0].name, "new.txt", "First item should be new.txt")
    }

    // MARK: - Test 6: test_newest_first

    func test_newest_first() {
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try? FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)

        // Create two run files with different started times
        let run1: [String: Any] = [
            "run_id": "20261214-100000-333333",
            "started": "2026-12-14T10:00:00-10:00",
            "undone": false,
            "moves": [["src": "/source.txt", "dest": "/Users/test/Early/first.txt", "status": "done"]]
        ]

        let run2: [String: Any] = [
            "run_id": "20261214-120000-444444",
            "started": "2026-12-14T12:00:00-10:00",
            "undone": false,
            "moves": [["src": "/source.txt", "dest": "/Users/test/Late/second.txt", "status": "done"]]
        ]

        let file1 = tempDir.appendingPathComponent("20261214-100000-333333.json")
        let file2 = tempDir.appendingPathComponent("20261214-120000-444444.json")
        try? writeJSON(file1, run1)
        try? writeJSON(file2, run2)

        let items = DownloadsFeed.recent(
            runsDir: tempDir,
            now:now,
            window: 86_400,
            home: home,
            exists: { _ in true }
        )

        XCTAssertEqual(items.count, 2, "Should have 2 items")
        XCTAssertEqual(items[0].name, "second.txt", "First item should be second.txt (newer)")
        XCTAssertEqual(items[1].name, "first.txt", "Second item should be first.txt")
    }

    // MARK: - Test 7: test_bad_json_skipped

    func test_bad_json_skipped() {
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try? FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)

        // Create a bad JSON file
        let badFile = tempDir.appendingPathComponent("bad.json")
        try? "not json".write(to: badFile, atomically: true, encoding: .utf8)

        // Create a valid run file
        let validRun: [String: Any] = [
            "run_id": "20261214-150000-555555",
            "started": "2026-12-14T15:00:00-10:00",
            "undone": false,
            "moves": [["src": "/source.txt", "dest": "/Users/test/Valid/valid.txt", "status": "done"]]
        ]

        let validFile = tempDir.appendingPathComponent("20261214-150000-555555.json")
        try? writeJSON(validFile, validRun)

        let items = DownloadsFeed.recent(
            runsDir: tempDir,
            now:now,
            window: 86_400,
            home: home,
            exists: { _ in true }
        )

        XCTAssertEqual(items.count, 1, "Should have 1 item, skipping the bad JSON file")
        XCTAssertEqual(items[0].name, "valid.txt", "Valid item should be first.txt")
    }

    // MARK: - Helper Methods

    func writeJSON(_ file: URL, _ dict: [String: Any]) throws {
        let data: Data
        do {
            data = try JSONSerialization.data(withJSONObject: dict, options: [.prettyPrinted])
        } catch {
            throw error
        }
        try data.write(to: file)
    }

    func fileExists(at path: String) -> Bool {
        return FileManager.default.fileExists(atPath: path)
    }
}
