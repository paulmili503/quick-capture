import EventKit
import Foundation
import QuickCaptureCore

enum RemindersError: LocalizedError {
    case accessDenied
    case noDefaultList

    var errorDescription: String? {
        switch self {
        case .accessDenied:
            "No access to Reminders. Allow it in System Settings › Privacy & Security › Reminders."
        case .noDefaultList:
            "No default Reminders list. Set one in the Reminders app."
        }
    }
}

/// Adds tasks to the default Reminders list via EventKit.
/// `EKEventStore` is documented as safe to use from multiple threads, hence `@unchecked Sendable`.
final class RemindersSink: TaskSink, @unchecked Sendable {
    private let store = EKEventStore()

    func addTask(title: String) async throws {
        try await ensureAccess()
        guard let calendar = store.defaultCalendarForNewReminders() else {
            throw RemindersError.noDefaultList
        }
        let reminder = EKReminder(eventStore: store)
        reminder.title = title
        reminder.calendar = calendar
        try store.save(reminder, commit: true)
    }

    private func ensureAccess() async throws {
        switch EKEventStore.authorizationStatus(for: .reminder) {
        case .fullAccess:
            return
        case .notDetermined:
            guard try await store.requestFullAccessToReminders() else {
                throw RemindersError.accessDenied
            }
        default:
            throw RemindersError.accessDenied
        }
    }
}
