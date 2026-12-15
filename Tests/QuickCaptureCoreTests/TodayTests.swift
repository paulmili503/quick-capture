import XCTest
@testable import QuickCaptureCore

final class TodayTests: XCTestCase {
    
    private var calendar: Calendar = Calendar(identifier: .gregorian)
    private var now: Date = Date()
    
    override func setUp() {
        super.setUp()
        // Use a fixed calendar with Honolulu timezone for consistent date calculations
        calendar.timeZone = TimeZone(identifier: "Pacific/Honolulu")!
        // now = Dec 14 14:00
        now = calendar.date(from: DateComponents(year: 2026, month: 12, day: 14, hour: 14, minute: 0))!
    }
    
    // MARK: - Helper Methods
    
    /// Creates a date for the given year, month, day, hour, and minute using the fixed calendar.
    func createDate(year: Int, month: Int, day: Int, hour: Int,minute: Int) -> Date {
        return calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
    }
    
    /// Returns today's start and end dates (Dec 14, 2026).
    var today: (start: Date, end: Date) {
        let start = createDate(year: 2026, month: 12, day: 14, hour: 0, minute: 0)
        let end = createDate(year: 2026, month: 12, day: 15, hour: 0, minute: 0)
        return (start: start, end: end)
    }
    
    /// Returns tomorrow's start and the day after tomorrow's start.
    var tomorrowWindow: (start: Date, end: Date) {
        let start = createDate(year: 2026, month: 12, day: 15, hour: 0, minute: 0)
        let end = createDate(year: 2026, month: 12, day: 16, hour: 0, minute: 0)
        return (start: start, end: end)
    }
    
    /// Creates an event item.
    func event(title: String, start: Date, end: Date, isAllDay: Bool) -> EventItem {
        return EventItem(title: title, start: start, end: end, isAllDay: isAllDay, calendarTitle: "Calendar")
    }
    
    /// Creates a reminder item.
    func reminder(id: String, title: String, due: Date?,isCompleted: Bool) -> ReminderItem {
        return ReminderItem(id: id, title: title, due: due, isCompleted: isCompleted)
    }
    
    // MARK: - Event Tests
    
    func test_past_event_excluded() {
        // Event from 13:00-13:30 today should be excluded as it has already ended
        let pastEvent = event(
            title: "Past Meeting",
            start: createDate(year: 2026, month: 12, day: 14, hour: 13, minute: 0),
            end: createDate(year: 2026, month: 12, day: 14, hour: 13, minute: 30),
            isAllDay: false
        )
        
        let allEvents = [pastEvent]
        let result = TodayLogic.events(allEvents, now: now,calendar: calendar)
        
        XCTAssertEqual(result.today.count, 0, "Past event should not be in today's list")
        XCTAssertNil(result.tomorrowFirst, "No tomorrowFirst event expected")
    }
    
    func test_ongoing_event_included() {
        // Event from 13:30-14:30 today should be included as it's ongoing
        let ongoingEvent = event(
            title: "Ongoing Discussion",
            start: createDate(year: 2026, month: 12, day: 14, hour: 13, minute: 30),
            end: createDate(year: 2026, month: 12, day: 14, hour: 14, minute: 30),
            isAllDay: false
        )
        
        let allEvents = [ongoingEvent]
        let result = TodayLogic.events(allEvents, now: now,calendar: calendar)
        
        XCTAssertEqual(result.today.count, 1, "Ongoing event should be included")
        XCTAssertEqual(result.today.first?.title, "Ongoing Discussion")
    }
    
    func test_later_today_included_and_sorted() {
        // Two events scheduled for later today at 15:00 and 16:00
        let event15 = event(
            title: "15:00 Session",
            start: createDate(year: 2026, month: 12, day: 14, hour: 15, minute: 0),
            end: createDate(year: 2026, month: 12, day: 14, hour: 16, minute: 0),
            isAllDay: false
        )
        
        let event16 = event(
            title: "16:00 Session",
            start: createDate(year: 2026, month: 12, day: 14, hour: 16, minute: 0),
            end: createDate(year: 2026, month: 12, day: 14, hour: 17, minute:0),
            isAllDay: false
        )
        
        let allEvents = [event16, event15] // Deliberately out of order
        let result = TodayLogic.events(allEvents, now: now, calendar:calendar)
        
        XCTAssertEqual(result.today.count, 2, "Both events should be included")
        XCTAssertEqual(result.today.map({ $0.title }), ["15:00 Session", "16:00 Session"], "Events should be sorted by start time")
    }
    
    func test_all_day_first() {
        // All-day event starting today at 00:00 and ending at 00:00 tomorrow
        let allDayEvent = event(
            title: "All Day Event",
            start: createDate(year: 2026, month: 12, day: 14, hour: 0, minute: 0),
            end: createDate(year: 2026, month:12, day:15, hour:0, minute:0),
            isAllDay: true
        )
        
        // Timed event at 15:00
        let timedEvent = event(
            title: "Timed Session",
            start: createDate(year: 2026, month: 12, day: 14, hour: 15, minute: 0),
            end: createDate(year: 2026, month: 12, day: 14, hour: 16, minute: 0),
            isAllDay: false
        )
        
        let allEvents = [timedEvent, allDayEvent]
        let result = TodayLogic.events(allEvents, now:now, calendar:calendar)
        
        XCTAssertEqual(result.today.count, 2, "Both events should be included")
        XCTAssertEqual(result.today.first?.title, "All Day Event", "All-day event should appear first")
        XCTAssertEqual(result.today.map({ $0.title }), ["All Day Event", "Timed Session"])
    }
    
    func test_tomorrow_first_prefers_timed() {
        // Tomorrow all-day event (starts Dec 15 at 00:00)
        let tomorrowAllDay = event(
            title: "Tomorrow All Day",
            start: createDate(year: 2026, month: 12, day: 15, hour: 0, minute: 0),
            end: createDate(year: 2026, month: 12, day: 16, hour: 0, minute: 0),
            isAllDay: true
        )
        
        // Tomorrow timed events at 09:00 and 08:00
        let tomorrowMorning08 = event(
            title: "Morning 08:00",
            start: createDate(year: 2026, month: 12, day: 15, hour: 8, minute: 0),
            end: createDate(year: 2026, month: 12, day: 15, hour: 9, minute: 0),
            isAllDay: false
        )
        
        let tomorrowMorning09 = event(
            title: "Morning 09:00",
            start: createDate(year: 2026, month: 12, day: 15, hour: 9, minute: 0),
            end: createDate(year: 2026, month: 12, day: 15, hour: 10, minute:0),
            isAllDay: false
        )
        
        let allEvents = [tomorrowAllDay, tomorrowMorning09, tomorrowMorning08]
        let result = TodayLogic.events(allEvents, now: now,calendar: calendar)
        
        XCTAssertEqual(result.tomorrowFirst?.title, "Morning 08:00", "Earliest timed event should be selected as tomorrowFirst")
        XCTAssertNotNil(result.tomorrowFirst, "Should have a tomorrowFirst event")
    }
    
    func test_tomorrow_first_all_day_fallback() {
        // Only a tomorrow all-day event
        let tomorrowAllDay = event(
            title: "Future Event",
            start: createDate(year: 2026, month: 12, day: 15, hour: 0, minute: 0),
            end: createDate(year: 2026, month: 12, day: 16, hour: 0, minute: 0),
            isAllDay: true
        )
        
        let allEvents = [tomorrowAllDay]
        let result = TodayLogic.events(allEvents, now: now,calendar: calendar)
        
        XCTAssertEqual(result.tomorrowFirst?.title, "Future Event", "All-day event should be selected when no timed events available")
        XCTAssertNotNil(result.tomorrowFirst, "Should have a tomorrowFirst event")
    }
    
    func test_day_after_tomorrow_ignored() {
        // Event on Dec 16 (day after tomorrow) at 10:00
        let dayAfterEvent = event(
            title: "Day After Event",
            start: createDate(year: 2026, month: 12, day: 16, hour: 10, minute: 0),
            end: createDate(year: 2026, month: 12, day: 16, hour: 11, minute: 0),
            isAllDay: false
        )
        
        let allEvents = [dayAfterEvent]
        let result = TodayLogic.events(allEvents, now: now,calendar: calendar)
        
        XCTAssertTrue(result.today.isEmpty, "Day after tomorrow event should not be in today's list")
        XCTAssertNil(result.tomorrowFirst, "tomorrowFirst should be nil for events beyond tomorrow window")
    }
    
    // MARK: - Reminder Tests
    
    func test_reminders_due_today_and_overdue_sorted() {
        // Dec 13 09:00 - overdue (before startOfToday: Dec 14 00:00)
        let overdueReminder = reminder(id: "1", title: "Overdue Task", due: createDate(year: 2026, month: 12, day: 13, hour: 9, minute: 0), isCompleted: false)
        
        // Dec 14 17:00 - due today but later than now (Dec 14 14:00)
        let dueTodayReminder = reminder(id: "2", title: "Due Today", due: createDate(year: 2026, month: 12, day: 14, hour: 17, minute: 0), isCompleted: false)
        
        // Dec 15 09:00 - due tomorrow (before startOfTomorrow: Dec 15 00:00)
        let futureReminder = reminder(id: "3", title: "Future Task", due: createDate(year: 2026, month: 12, day: 15, hour: 9, minute: 0), isCompleted: false)
        
        // No due date - should be included (nil due date means no specific due date constraint)
        let noDueReminder = reminder(id: "4", title: "No Due Date", due: nil, isCompleted: false)
        
        // Completed reminder - should be excluded
        let completedReminder = reminder(id: "5", title: "Completed Task", due: createDate(year: 2026, month: 12, day: 14, hour: 12, minute: 0), isCompleted: true)
        
        let allReminders = [overdueReminder, dueTodayReminder, futureReminder,noDueReminder,completedReminder]
        let result = TodayLogic.reminders(allReminders, now: now,calendar: calendar)
        
        XCTAssertEqual(result.count, 4, "Should include 4 reminders (excluding completed and those due after tomorrow)")
        XCTAssertEqual(result.map({ $0.title }), ["Overdue Task", "Due Today", "Future Task", "No Due Date"], "Reminders should be sorted correctly")
    }
    
    func test_is_overdue() {
        // Dec 13 09:00 - should be overdue
        let pastDueDate = createDate(year: 2026, month: 12, day: 13, hour: 9, minute: 0)
        let pastReminder = reminder(id: "1", title: "Past Reminder", due: pastDueDate, isCompleted: false)
        
        // Dec 14 08:00 - should not be overdue
        let todayMorning = createDate(year: 2026, month: 12, day: 14, hour: 8, minute: 0)
        let morningReminder = reminder(id: "2", title: "Morning Reminder", due: todayMorning, isCompleted: false)
        
        let pastOverdue = TodayLogic.isOverdue(pastReminder, now: now, calendar:calendar)
        let morningNotOverdue = TodayLogic.isOverdue(morningReminder, now: now,calendar: calendar)
        
        XCTAssertTrue(pastOverdue, "Past reminder should be marked as overdue")
        XCTAssertFalse(morningNotOverdue, "Morning reminder should not be overdue")
    }
}
