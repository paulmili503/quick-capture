import XCTest
@testable import QuickCaptureCore

final class RouterTests: XCTestCase {
    
    // MARK: - Link Tests
    
    func test_link_https() {
        let input = "Check out https://example.com for more info"
        let destination = Router.route(input)
        XCTAssertEqual(destination, .link, "Text containing https:// should be routed as .link")
    }
    
    func test_link_www() {
        let input = "Visit www.apple.com for the latest products"
        let destination = Router.route(input)
        XCTAssertEqual(destination, .link, "Text containing www. should be routed as .link")
    }
    
    func test_link_wins_over_todo() {
        // "todo read https://x.com" should be .link (not .task)
        let input = "todo read https://x.com"
        let destination = Router.route(input)
        XCTAssertEqual(destination, .link, "When text contains both 'todo' prefix and URL, .link should win")
        XCTAssertEqual(input, "todo read https://x.com")
    }
    
    // MARK: - Task Tests
    
    func test_task_todo_prefix() {
        let input = "todo: complete the project"
        let destination = Router.route(input)
        XCTAssertEqual(destination, .task, "Text starting with 'todo' should be routed as .task")
    }
    
    func test_task_TODO_uppercase() {
        let input = "TODO review the design specifications"
        let destination = Router.route(input)
        XCTAssertEqual(destination, .task, "Uppercase 'TODO' prefix should route as .task")
    }
    
    func test_task_dash() {
        let input = "- Purchase groceries for the week"
        let destination = Router.route(input)
        XCTAssertEqual(destination, .task, "Text starting with '-' should be routed as .task")
    }
    
    // MARK: - Idea Tests
    
    func test_idea_default() {
        let input = "Consider implementing dark mode support"
        let destination = Router.route(input)
        XCTAssertEqual(destination, .idea, "Simple text without special prefixes should be routed as .idea")
    }
    
    func test_idea_word_containing_todo_not_at_start() {
        // "my todo app idea" should be .idea (not .task)
        let input = "my todo app idea"
        let destination = Router.route(input)
        XCTAssertEqual(destination, .idea, "Word 'todo' appearing mid-text should result in .idea routing")
        XCTAssertEqual(input, "my todo app idea")
    }
    
    // MARK: - cleanTaskTitle Tests
    
    func test_clean_todo_colon() {
        // "todo: buy milk" -> "buy milk"
        let input = "todo: buy milk"
        let cleaned = Router.cleanTaskTitle(input)
        XCTAssertEqual(cleaned, "buy milk", "cleanTaskTitle should strip 'todo:' prefix and return 'buy milk'")
    }
    
    func test_clean_dash() {
        // "- call mom" -> "call mom"
        let input = "- call mom"
        let cleaned = Router.cleanTaskTitle(input)
        XCTAssertEqual(cleaned, "call mom", "cleanTaskTitle should strip '-' prefix and return 'call mom'")
    }
    
    func test_clean_upper() {
        // "TODO buy x" -> "buy x"
        let input = "TODO buy x"
        let cleaned = Router.cleanTaskTitle(input)
        XCTAssertEqual(cleaned, "buy x", "cleanTaskTitle should handle uppercase 'TODO' and return 'buy x'")
    }
    
    func test_clean_only_todo_returns_original() {
        // "todo" -> "todo"
        let input = "todo"
        let cleaned = Router.cleanTaskTitle(input)
        XCTAssertEqual(cleaned, "todo", "cleanTaskTitle should return 'todo' when input is only 'todo'")
        XCTAssertEqual(input, "todo")
    }
}
