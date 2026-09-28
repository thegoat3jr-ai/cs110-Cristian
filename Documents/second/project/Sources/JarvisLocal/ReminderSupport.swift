import Foundation
import EventKit

struct ReminderDraft: Equatable, Codable {
    let title: String
    let date: Date
    let listName: String
}

enum ReminderParseError: Error, Equatable {
    case unsupported
    case missingTitle
}

enum ReminderServiceError: Error {
    case permissionRequired
    case saveFailed(String)
}

enum ReminderParser {
    static func parse(_ input: String, now: Date = Date(), calendar: Calendar = .current) -> Result<ReminderDraft, ReminderParseError> {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        let lower = text.lowercased()
        guard lower.hasPrefix("remind me ") || lower.hasPrefix("reminder ") else { return .failure(.unsupported) }
        let prefixLength = lower.hasPrefix("remind me ") ? "remind me ".count : "reminder ".count
        let body = String(text.dropFirst(prefixLength)).trimmingCharacters(in: .whitespaces)
        let parts = body.components(separatedBy: " to ")
        guard parts.count == 2, !parts[1].trimmingCharacters(in: .whitespaces).isEmpty else { return .failure(.missingTitle) }
        let schedule = parts[0].lowercased()
        let title = parts[1].trimmingCharacters(in: .whitespacesAndNewlines).trimmingCharacters(in: CharacterSet(charactersIn: ".!?"))
        let baseDay = calendar.startOfDay(for: now)
        var date = calendar.date(byAdding: .day, value: schedule.contains("tomorrow") ? 1 : 0, to: baseDay) ?? baseDay
        if let hourRange = schedule.range(of: #"(\d{1,2})(?::(\d{2}))?\s*(am|pm)?"#, options: .regularExpression) {
            let match = String(schedule[hourRange])
            let numbers = match.components(separatedBy: CharacterSet.decimalDigits.inverted).filter { !$0.isEmpty }
            var hour = Int(numbers.first ?? "9") ?? 9
            let minute = Int(numbers.dropFirst().first ?? "0") ?? 0
            if match.contains("pm") && hour < 12 { hour += 12 }
            if match.contains("am") && hour == 12 { hour = 0 }
            date = calendar.date(bySettingHour: hour, minute: minute, second: 0, of: date) ?? date
        } else {
            date = calendar.date(bySettingHour: 9, minute: 0, second: 0, of: date) ?? date
        }
        return .success(ReminderDraft(title: title, date: date, listName: "Reminders"))
    }
}

@MainActor
final class ReminderService: ObservableObject {
    private let store = EKEventStore()
    @Published private(set) var authorization: EKAuthorizationStatus = .notDetermined
    @Published private(set) var status = "Reminders permission not requested"

    func refreshAuthorization() {
        authorization = EKEventStore.authorizationStatus(for: .reminder)
        status = authorizationLabel
    }

    func requestAccess() async -> Bool {
        let granted: Bool
        if #available(macOS 14.0, *) { granted = (try? await store.requestFullAccessToReminders()) ?? false }
        else { granted = (try? await store.requestAccess(to: .reminder)) ?? false }
        refreshAuthorization()
        return granted
    }

    func list() -> [EKReminder] {
        guard authorization == .authorized || (ifAvailableFullAccess) else { return [] }
        let predicate = store.predicateForReminders(in: nil)
        var result: [EKReminder] = []
        let semaphore = DispatchSemaphore(value: 0)
        store.fetchReminders(matching: predicate) { reminders in
            result = (reminders ?? []).sorted { ($0.dueDateComponents?.date ?? .distantFuture) < ($1.dueDateComponents?.date ?? .distantFuture) }
            semaphore.signal()
        }
        semaphore.wait()
        return result
    }

    func complete(_ reminder: EKReminder) throws { reminder.isCompleted = true; try store.save(reminder, commit: true) }
    func delete(_ reminder: EKReminder) throws { try store.remove(reminder, commit: true) }
    func edit(_ reminder: EKReminder, title: String, date: Date) throws {
        reminder.title = title
        reminder.dueDateComponents = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: date)
        try store.save(reminder, commit: true)
    }

    private var ifAvailableFullAccess: Bool {
        if #available(macOS 14.0, *) { return authorization == .fullAccess }
        return authorization == .authorized
    }

    func create(_ draft: ReminderDraft) -> Result<Void, ReminderServiceError> {
        let allowed: Bool
        if #available(macOS 14.0, *) { allowed = authorization == .fullAccess }
        else { allowed = authorization == .authorized }
        guard allowed else { return .failure(.permissionRequired) }
        let reminder = EKReminder(eventStore: store)
        reminder.title = draft.title
        reminder.calendar = store.calendars(for: .reminder).first { $0.title == draft.listName } ?? store.defaultCalendarForNewReminders()
        let components = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: draft.date)
        reminder.dueDateComponents = components
        do { try store.save(reminder, commit: true); return .success(()) } catch { return .failure(.saveFailed(error.localizedDescription)) }
    }

    private var authorizationLabel: String {
        if #available(macOS 14.0, *) {
            switch authorization { case .authorized, .fullAccess: return "Reminders ready"; case .writeOnly: return "Reminders write access only"; case .denied: return "Reminders permission denied"; case .restricted: return "Reminders unavailable"; case .notDetermined: return "Reminders permission not requested"; @unknown default: return "Reminders unavailable" }
        }
        switch authorization { case .authorized: return "Reminders ready"; case .fullAccess: return "Reminders ready"; case .writeOnly: return "Reminders write access only"; case .denied: return "Reminders permission denied"; case .restricted: return "Reminders unavailable"; case .notDetermined: return "Reminders permission not requested"; @unknown default: return "Reminders unavailable" }
    }
}
