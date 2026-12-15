import XCTest
@testable import QuickCaptureCore

/// Lead-owned regressions from Claude's review (errors are NOT swallowed here).
final class LeadRegressionTests: XCTestCase {
    private func tmp() throws -> URL {
        let d = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d
    }

    func test_link_second_append_and_existing_file() throws {
        let d = try tmp()
        let a = d.appendingPathComponent("a.md"), b = d.appendingPathComponent("b.md")
        try Data("my notes".utf8).write(to: b)
        let w = LinkWriter(files: [a, b])
        let now = Date()
        try w.append("https://one.com", now: now)
        try w.append("https://two.com", now: now)
        let l1 = LinkWriter.line(for: "https://one.com", now: now), l2 = LinkWriter.line(for: "https://two.com", now: now)
        XCTAssertEqual(try String(contentsOf: a, encoding: .utf8), "# Read Later\n\n" + l1 + l2)
        XCTAssertEqual(try String(contentsOf: b, encoding: .utf8), "my notes\n" + l1 + l2)
    }

    func test_link_multiline_becomes_one_line() {
        let line = LinkWriter.line(for: "https://a.com\nsome note\n", now: Date())
        XCTAssertTrue(line.hasSuffix(" https://a.com some note\n"))
        XCTAssertEqual(line.filter { $0 == "\n" }.count, 1)
    }

    func test_clean_empty_result_returns_trimmed_original() {
        XCTAssertEqual(Router.cleanTaskTitle(" todo: "), "todo:")
        XCTAssertEqual(Router.cleanTaskTitle("TODO"), "TODO")
        XCTAssertEqual(Router.cleanTaskTitle("todo: buy milk"), "buy milk")
    }
}
