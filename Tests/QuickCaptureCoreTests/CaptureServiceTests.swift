import XCTest
@testable import QuickCaptureCore

final class CaptureServiceTests: XCTestCase {
    
    private var tempHome: URL = FileManager.default.temporaryDirectory
    private var sink: FakeSink = FakeSink()
    
    override func setUp() {
        super.setUp()
        tempHome = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        sink = FakeSink()
    }
    
    private var paths: Paths {
        Paths(home:tempHome)
    }
    
    private var service: CaptureService {
        CaptureService(paths: paths, taskSink: sink)
    }
    
    // MARK: - Fake Sink Implementation
    
    actor FakeSink: TaskSink {
        var titles: [String] = []
        
        func addTask(title: String) async throws {
            titles.append(title)
        }
    }
    
    // MARK: - Tests
    
    func test_idea_saves_file_and_returns_message() async throws {
        let result = try await service.save("my idea", to: .idea)
        
        XCTAssertEqual(result, "Saved idea", "Should return 'Saved idea' message")
        
        // Verify exactly one .md file exists in ideasDir
        let fm = FileManager.default
        let files = try fm.contentsOfDirectory(at: paths.ideasDir, includingPropertiesForKeys: [.isRegularFileKey]).compactMap { fileURL -> String? in
            if fileURL.pathExtension == "md" {
                return fileURL.lastPathComponent
            }
            return nil
        }
        
        XCTAssertEqual(files.count, 1, "Exactly one .md file should exist in ideasDir")
        
        // Verify file content
        let mdFileURL = files.map { paths.ideasDir.appendingPathComponent($0) }.first
        XCTAssertNotNil(mdFileURL, "Should find the created .md file")
        
        let content = try fm.contents(atPath:mdFileURL!.path)
        let stringContent = String(data: content!, encoding: .utf8)
        XCTAssertEqual(stringContent, "my idea\n", "File content should be 'my idea\\n'")
    }
    
    func test_task_cleans_title_and_calls_sink() async throws {
        let result = try await service.save("todo: buy milk", to: .task)
        
        XCTAssertEqual(result, "Added to Reminders", "Should return 'Added to Reminders' message")
        
        // Verify sink received the cleaned title
        let allTitles = await sink.titles
        XCTAssertEqual(allTitles, ["buy milk"], "Sink should have received cleaned title 'buy milk'")
        
        // Verify ideasDir does not exist (task destination should not create idea files)
        let fm = FileManager.default
        let exists = fm.fileExists(atPath: paths.ideasDir.path)
        XCTAssertFalse(exists, "Ideas directory should not exist for task destination")
    }
    
    func test_link_writes_both_files() async throws {
        let result = try await service.save("https://a.com", to: .link)
        
        XCTAssertEqual(result, "Saved to Read Later", "Should return 'Saved to Read Later' message")
        
        // Verify both read-later files exist and contain the content
        let fm = FileManager.default
        for fileURL in paths.readLaterFiles {
            let exists = fm.fileExists(atPath:fileURL.path)
            XCTAssertTrue(exists, "File \(fileURL.lastPathComponent) should exist")
            
            let content = try fm.contents(atPath: fileURL.path)
            let stringContent = String(data: content!, encoding: .utf8)
            XCTAssertNotNil(stringContent, "Content should not be nil")
            XCTAssertTrue(stringContent!.contains("https://a.com"), "File should contain 'https://a.com'")
        }
    }
    
    func test_empty_throws() async throws {
        let emptyText = "   "
        
        do {
            _ = try await service.save(emptyText, to: .idea)
            XCTFail("Should have thrown CaptureError.empty for blank text")
        } catch let error as CaptureError {
            XCTAssertEqual(error, .empty, "Thrown error should be CaptureError.empty")
        } catch {
            XCTFail("Expected CaptureError.empty but got: \(error)")
        }
    }
}

// MARK: - Helper Extension

extension URL {
    func appendingPathComponent(_ pathComponent: String) -> URL {
        self.appendingPathComponent(pathComponent)
    }
}
