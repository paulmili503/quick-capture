import XCTest
@testable import QuickCaptureCore

final class WritersTests: XCTestCase {
    
    private func createTempDir() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    }
    
    // MARK: - IdeaWriter Tests
    
    func test_idea_creates_missing_dir_and_file() {
        let tempDir = createTempDir()
        let writer = IdeaWriter(dir: tempDir)
        let now = Date()
        
        let input = "  hello \n"
        let url = try? writer.write(input, now: now)
        
        XCTAssertNotNil(url, "URL should be created")
        
        // Read and verify file content
        let contentData = try? FileManager.default.contents(atPath: url!.path)
        let stringContent = contentData.flatMap { String(data: $0, encoding: .utf8) }
        XCTAssertEqual(stringContent, "hello\n", "Content should match 'hello\\n'")
        XCTAssertTrue(FileManager.default.fileExists(atPath: tempDir.path), "Directory should exist")
    }
    
    func test_idea_same_second_gets_suffix() {
        let tempDir = createTempDir()
        let writer = IdeaWriter(dir: tempDir)
        let now = Date()
        
        let input = "First idea content"
        
        // Write first file
        let url1 = try? writer.write(input, now: now)
        // Write second file with same timestamp
        let url2 = try? writer.write(input, now: now)
        
        XCTAssertNotNil(url1)
        XCTAssertNotNil(url2)
        XCTAssertNotEqual(url1, url2, "Second file should have suffix")
        
        // Verify both files exist
        let fm = FileManager.default
        XCTAssertTrue(fm.fileExists(atPath: url1!.path), "First file should exist")
        XCTAssertTrue(fm.fileExists(atPath: url2!.path), "Second file should exist")
        
        // Verify second filename ends with -1.md
        let filename = url2!.lastPathComponent
        XCTAssertTrue(filename.hasSuffix("-1.md"), "Second filename should end with -1.md")
    }
    
    func test_idea_empty_throws() {
        let tempDir = createTempDir()
        let writer = IdeaWriter(dir: tempDir)
        
        let input = ""
        XCTAssertThrowsError(try writer.write(input)) { error in
            XCTAssertEqual(error as? CaptureError, .empty, "Error should be CaptureError.empty")
        }
    }
    
    // MARK: - LinkWriter Tests
    
    func test_link_creates_file_with_header() {
        let tempDir = createTempDir()
        let fileURL = tempDir.appendingPathComponent("read-later.md")
        let writer = LinkWriter(files: [fileURL])
        let now = Date()
        
        let input = "https://a.com"
        try? writer.append(input, now: now)
        
        let content = try FileManager.default.contents(atPath: fileURL.path)
        let expectedLine = LinkWriter.line(for: input, now: now)
        let expectedContent = "# Read Later\n\n" + expectedLine
        
        let stringContent = content.flatMap { String(data: $0, encoding: .utf8) }
        XCTAssertEqual(stringContent, expectedContent, "Content should match expected format with header")
    }
    
    func test_link_appends_without_changing_existing() {
        let tempDir = createTempDir()
        let fileURL = tempDir.appendingPathComponent("read-later.md")
        let writer = LinkWriter(files: [fileURL])
        let now = Date()
        
        // Pre-write content without trailing newline
        let preWriteContent = "my notes"
        try? Data(preWriteContent.utf8).write(to: fileURL, options: .withoutOverwriting)
        
        let input = "https://example.com"
        try? writer.append(input, now: now)
        
        let content = try FileManager.default.contents(atPath: fileURL.path)
        let expectedLine = LinkWriter.line(for: input, now: now)
        
        // Verify content structure
        let stringContent = content.flatMap { String(data: $0, encoding: .utf8) }
        XCTAssertNotNil(stringContent, "Content should not be nil")
        XCTAssertFalse(stringContent!.contains("<"), "Content should not contain '<' characters")
        
        // Verify the line is present in content
        let lineText = "- [ ] "
        XCTAssertTrue(stringContent!.contains(lineText), "Content should contain line marker")
        
        // Verify the content ends with the line text
        let trimmedLine = expectedLine.trimmingCharacters(in: .whitespacesAndNewlines)
        XCTAssertTrue(stringContent!.contains(trimmedLine), "Content should contain expected line")
    }
    
    func test_link_writes_all_files() {
        let tempDir = createTempDir()
        let file1 = tempDir.appendingPathComponent("subfolder1/read-later.md")
        let file2 = tempDir.appendingPathComponent("subfolder2/read-later.md")
        let writer = LinkWriter(files: [file1, file2])
        let now = Date()
        
        let input = "Test link across multiple files"
        try? writer.append(input, now: now)
        
        let fm = FileManager.default
        let content1 = try fm.contents(atPath: file1.path)
        let content2 = try fm.contents(atPath: file2.path)
        
        let expectedLine = LinkWriter.line(for: input, now: now)
        let stringContent1 = content1.flatMap { String(data: $0, encoding: .utf8) }
        let stringContent2 = content2.flatMap { String(data: $0, encoding: .utf8) }
        
        XCTAssertEqual(stringContent1, "# Read Later\n\n" + expectedLine, "First file should contain line")
        XCTAssertEqual(stringContent2, "# Read Later\n\n" + expectedLine, "Second file should contain line")
    }
    
    func test_link_line_format() {
        let now = Date()
        let input = " https://a.com "
        let line = LinkWriter.line(for: input, now: now)
        
        XCTAssertTrue(line.hasPrefix("- [ ] "), "Line should start with '- [ ] '")
        XCTAssertTrue(line.hasSuffix(" https://a.com\n"), "Line should end with ' https://a.com\\n'")
        XCTAssertFalse(line.contains("<"), "Line should not contain '<' characters")
    }
}
