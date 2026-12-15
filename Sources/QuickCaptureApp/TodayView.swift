import AppKit
import EventKit
import QuickCaptureCore
import SwiftUI

struct TodayView: View {
    @ObservedObject var model: TodayModel
    let onNewCapture: () -> Void
    let onOpenIdeas: () -> Void
    let onOpenReadLater: () -> Void

    @State private var contentHeight: CGFloat = 200
    private let maxScrollHeight: CGFloat = 460

    var body: some View {
        VStack(spacing: 0) {
            ScrollView(.vertical) {
                VStack(alignment: .leading, spacing: 14) {
                    calendarSection
                    remindersSection
                    downloadsSection
                    if let error = model.errorMessage {
                        Text(error)
                            .font(.callout)
                            .foregroundStyle(.red)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 12)
                .background(
                    GeometryReader { proxy in
                        Color.clear.preference(key: ContentHeightKey.self, value: proxy.size.height)
                    }
                )
            }
            .frame(height: min(contentHeight, maxScrollHeight))
            .onPreferenceChange(ContentHeightKey.self) { contentHeight = $0 }

            Divider()

            VStack(spacing: 0) {
                MenuRow(title: "New Capture", systemImage: "square.and.pencil", shortcut: "⌃⌥Space",
                        action: onNewCapture)
                MenuRow(title: "Open Ideas Folder", systemImage: "folder", action: onOpenIdeas)
                MenuRow(title: "Open Read Later", systemImage: "book", action: onOpenReadLater)
                Divider().padding(.vertical, 4)
                MenuRow(title: "Quit", systemImage: "power", shortcut: "⌘Q") { NSApp.terminate(nil) }
                    .keyboardShortcut("q")
            }
            .padding(6)
        }
        .frame(width: 360)
        .onAppear { model.refresh() }
    }

    // MARK: - Sections

    private var calendarSection: some View {
        TodaySection(title: "Calendar", systemImage: "calendar") {
            switch model.calendarAccess {
            case .denied:
                AccessDeniedRow(type: .event)
            case .unknown:
                QuietLine(text: "Loading…")
            case .granted:
                if model.todayEvents.isEmpty {
                    QuietLine(text: "Nothing else today")
                } else {
                    ForEach(Array(model.todayEvents.enumerated()), id: \.offset) { _, event in
                        EventRow(event: event)
                    }
                }
                if let tomorrow = model.tomorrowFirst {
                    Text("Tomorrow")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .padding(.top, 4)
                    EventRow(event: tomorrow)
                }
            }
        }
    }

    private var remindersSection: some View {
        TodaySection(title: "Reminders", systemImage: "checklist") {
            switch model.remindersAccess {
            case .denied:
                AccessDeniedRow(type: .reminder)
            case .unknown:
                QuietLine(text: "Loading…")
            case .granted:
                if model.reminders.isEmpty {
                    QuietLine(text: "No reminders due")
                } else {
                    ForEach(model.reminders, id: \.id) { reminder in
                        ReminderRow(reminder: reminder,
                                    overdue: TodayLogic.isOverdue(reminder, now: model.now)) {
                            withAnimation(.easeOut(duration: 0.2)) { model.complete(reminder) }
                        }
                        .transition(.opacity)
                    }
                }
            }
        }
    }

    private var downloadsSection: some View {
        TodaySection(title: "Filed Downloads", systemImage: "arrow.down.circle") {
            if model.downloads.isEmpty {
                QuietLine(text: "No new downloads")
            } else {
                ForEach(model.downloads, id: \.dest) { item in
                    DownloadRow(item: item) { TodayModel.reveal(item) }
                }
            }
        }
    }
}

private struct ContentHeightKey: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
}

// MARK: - Building blocks

private struct TodaySection<Content: View>: View {
    let title: String
    let systemImage: String
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label(title, systemImage: systemImage)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
            VStack(alignment: .leading, spacing: 2) { content }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct QuietLine: View {
    let text: String
    var body: some View {
        Text(text)
            .font(.callout)
            .foregroundStyle(.tertiary)
            .padding(.vertical, 2)
    }
}

private struct AccessDeniedRow: View {
    let type: EKEntityType
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Allow access in System Settings → Privacy & Security")
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Button("Open System Settings") { TodayModel.openPrivacySettings(for: type) }
                .controlSize(.small)
        }
        .padding(.vertical, 2)
    }
}

private struct EventRow: View {
    let event: EventItem

    private static let intervalFormatter: DateIntervalFormatter = {
        let f = DateIntervalFormatter()
        f.dateStyle = .none
        f.timeStyle = .short
        return f
    }()

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(event.isAllDay ? "All day" : Self.intervalFormatter.string(from: event.start, to: event.end))
                .font(.callout.monospacedDigit())
                .foregroundStyle(.secondary)
                .frame(width: 118, alignment: .leading)
                .lineLimit(1)
            VStack(alignment: .leading, spacing: 0) {
                Text(event.title.isEmpty ? "Untitled" : event.title)
                    .font(.callout)
                    .lineLimit(2)
                if !event.calendarTitle.isEmpty {
                    Text(event.calendarTitle)
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 3)
    }
}

private struct ReminderRow: View {
    let reminder: ReminderItem
    let overdue: Bool
    let onComplete: () -> Void
    @State private var hovering = false

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Button(action: onComplete) {
                Image(systemName: hovering ? "checkmark.circle" : "circle")
                    .foregroundStyle(hovering ? Color.accentColor : Color.secondary)
                    .imageScale(.large)
            }
            .buttonStyle(.plain)
            .onHover { hovering = $0 }
            .help("Mark as completed")

            Text(reminder.title.isEmpty ? "Untitled" : reminder.title)
                .font(.callout)
                .lineLimit(2)
            Spacer(minLength: 4)
            if let label = dueLabel {
                Text(label)
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(overdue ? Color.red : Color.secondary)
            }
        }
        .padding(.vertical, 3)
    }

    private var dueLabel: String? {
        guard let due = reminder.due else { return nil }
        let calendar = Calendar.current
        let hasTime = calendar.dateComponents([.hour, .minute], from: due) != DateComponents(hour: 0, minute: 0)
        if overdue {
            return calendar.isDateInYesterday(due)
                ? "Yesterday"
                : due.formatted(.dateTime.month(.abbreviated).day())
        }
        return hasTime ? due.formatted(date: .omitted, time: .shortened) : "Today"
    }
}

private struct DownloadRow: View {
    let item: FiledItem
    let onReveal: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: onReveal) {
            HStack(spacing: 8) {
                Image(nsImage: NSWorkspace.shared.icon(forFile: item.dest.path))
                    .resizable()
                    .frame(width: 18, height: 18)
                VStack(alignment: .leading, spacing: 0) {
                    Text(item.name)
                        .font(.callout)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Text("→ \(item.folder)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.head)
                }
                Spacer(minLength: 0)
            }
            .padding(.vertical, 3)
            .padding(.horizontal, 4)
            .contentShape(Rectangle())
            .background(
                RoundedRectangle(cornerRadius: 5)
                    .fill(hovering ? Color.primary.opacity(0.08) : Color.clear)
            )
        }
        .buttonStyle(.plain)
        .padding(.horizontal, -4)
        .onHover { hovering = $0 }
        .help("Show in Finder")
    }
}

/// A menu-like row: highlights with the accent color on hover, like a native menu item.
private struct MenuRow: View {
    let title: String
    let systemImage: String
    var shortcut: String?
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: systemImage)
                    .frame(width: 16)
                Text(title)
                Spacer()
                if let shortcut {
                    Text(shortcut)
                        .foregroundStyle(hovering ? Color.white.opacity(0.85) : Color.secondary)
                }
            }
            .font(.body)
            .foregroundStyle(hovering ? Color.white : Color.primary)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .contentShape(Rectangle())
            .background(
                RoundedRectangle(cornerRadius: 5)
                    .fill(hovering ? Color.accentColor : Color.clear)
            )
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
    }
}
