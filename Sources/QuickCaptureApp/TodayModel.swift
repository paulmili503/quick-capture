import AppKit
import EventKit
import QuickCaptureCore

extension EventItem {
    init(event: EKEvent) {
        self.init(title: event.title ?? "",
                  start: event.startDate,
                  end: event.endDate,
                  isAllDay: event.isAllDay,
                  calendarTitle: event.calendar?.title ?? "")
    }
}

extension ReminderItem {
    init(reminder: EKReminder) {
        let due = reminder.dueDateComponents.flatMap { components in
            (components.calendar ?? Calendar.current).date(from: components)
        }
        self.init(id: reminder.calendarItemIdentifier,
                  title: reminder.title ?? "",
                  due: due,
                  isCompleted: reminder.isCompleted)
    }
}

/// Data behind the Today panel: calendar, reminders and recently filed downloads.
@MainActor
final class TodayModel: ObservableObject {
    enum Access: Equatable { case unknown, granted, denied }

    @Published private(set) var calendarAccess: Access = .unknown
    @Published private(set) var remindersAccess: Access = .unknown
    @Published private(set) var todayEvents: [EventItem] = []
    @Published private(set) var tomorrowFirst: EventItem?
    @Published private(set) var reminders: [ReminderItem] = []
    @Published private(set) var downloads: [FiledItem] = []
    @Published private(set) var now = Date()
    @Published private(set) var errorMessage: String?

    private let store: EKEventStore
    private var storeObserver: NSObjectProtocol?
    private var refreshTask: Task<Void, Never>?
    private var refreshAgain = false

    init(store: EKEventStore) {
        self.store = store
        storeObserver = NotificationCenter.default.addObserver(
            forName: .EKEventStoreChanged, object: store, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.refresh() }
        }
    }

    /// Reloads everything. Calls made while a load is running are coalesced into one more load.
    func refresh() {
        if refreshTask != nil {
            refreshAgain = true
            return
        }
        refreshTask = Task {
            repeat {
                refreshAgain = false
                await load()
            } while refreshAgain
            refreshTask = nil
        }
    }

    /// Marks the reminder done in Apple Reminders and drops it from the list.
    func complete(_ item: ReminderItem) {
        errorMessage = nil
        guard let reminder = store.calendarItem(withIdentifier: item.id) as? EKReminder else {
            reminders.removeAll { $0.id == item.id }
            refresh()
            return
        }
        reminder.isCompleted = true
        do {
            try store.save(reminder, commit: true)
            reminders.removeAll { $0.id == item.id }
        } catch {
            reminder.isCompleted = false
            errorMessage = "Couldn't complete “\(item.title)”: \(error.localizedDescription)"
        }
    }

    // MARK: - Loading

    private func load() async {
        let now = Date()
        let calendar = Calendar.current
        let startOfToday = calendar.startOfDay(for: now)
        let startOfTomorrow = calendar.date(byAdding: .day, value: 1, to: startOfToday) ?? now
        let endOfTomorrow = calendar.date(byAdding: .day, value: 2, to: startOfToday) ?? now

        // Run-log parsing is file I/O, so keep it off the main thread.
        let downloadsTask = Task.detached(priority: .userInitiated) {
            DownloadsFeed.recent(runsDir: DownloadsFeed.defaultRunsDir(), now: now)
        }

        self.now = now

        calendarAccess = await access(for: .event)
        if calendarAccess == .granted {
            let predicate = store.predicateForEvents(withStart: startOfToday, end: endOfTomorrow, calendars: nil)
            let items = store.events(matching: predicate).map(EventItem.init(event:))
            let result = TodayLogic.events(items, now: now, calendar: calendar)
            todayEvents = result.today
            tomorrowFirst = result.tomorrowFirst
        } else {
            todayEvents = []
            tomorrowFirst = nil
        }

        remindersAccess = await access(for: .reminder)
        if remindersAccess == .granted {
            let predicate = store.predicateForIncompleteReminders(
                withDueDateStarting: nil, ending: startOfTomorrow, calendars: nil)
            let items = await fetchReminders(matching: predicate)
            reminders = TodayLogic.reminders(items, now: now, calendar: calendar)
        } else {
            reminders = []
        }

        downloads = await downloadsTask.value
    }

    private func fetchReminders(matching predicate: NSPredicate) async -> [ReminderItem] {
        await withCheckedContinuation { cont in
            store.fetchReminders(matching: predicate) { reminders in
                cont.resume(returning: (reminders ?? []).map(ReminderItem.init(reminder:)))
            }
        }
    }

    private func access(for type: EKEntityType) async -> Access {
        switch EKEventStore.authorizationStatus(for: type) {
        case .fullAccess:
            return .granted
        case .notDetermined:
            let granted = await withCheckedContinuation { (cont: CheckedContinuation<Bool, Never>) in
                let done: @Sendable (Bool, (any Error)?) -> Void = { granted, _ in
                    cont.resume(returning: granted)
                }
                if type == .event {
                    store.requestFullAccessToEvents(completion: done)
                } else {
                    store.requestFullAccessToReminders(completion: done)
                }
            }
            return granted ? .granted : .denied
        default:
            return .denied
        }
    }

    // MARK: - Actions

    static func openPrivacySettings(for type: EKEntityType) {
        let pane = type == .event ? "Privacy_Calendars" : "Privacy_Reminders"
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?\(pane)") {
            NSWorkspace.shared.open(url)
        }
    }

    static func reveal(_ item: FiledItem) {
        NSWorkspace.shared.activateFileViewerSelecting([item.dest])
    }
}
