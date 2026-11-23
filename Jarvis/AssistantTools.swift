import Contacts
import CoreLocation
import EventKit
import Foundation
import FoundationModels
import MapKit
import UserNotifications

enum AssistantTools {
    static let briefingReadOnly: [any Tool] = [
        GetCalendarEventsTool(),
        ListRemindersTool(),
        GetWeatherTool()
    ]

    static let all: [any Tool] = [
        GetCalendarEventsTool(),
        CreateCalendarEventTool(),
        CreateReminderTool(),
        
        ListRemindersTool(),
        FindContactTool(),
        SaveNoteTool(),
        ReadNotesTool(),
        RememberFactTool(),
        RecallFactsTool(),
        GetWeatherTool(),
        GetTravelTimeTool(),
        CompleteReminderTool(),
        SetTimerTool(),
        SetAlarmTool()
    ]
}

struct GetCalendarEventsTool: Tool {
    let name = "getCalendarEvents"
    let description = "Reads calendar events for one local calendar day. Use this whenever the user asks about their calendar or schedule."

    @Generable
    struct Arguments {
        @Guide(description: "Calendar day offset from today: 0 for today, 1 for tomorrow, or a negative number for a past day.", .range(-30...365))
        var dayOffset: Int
    }

    func call(arguments: Arguments) async throws -> String {
        await PersonalDataStore.shared.calendarEvents(dayOffset: arguments.dayOffset)
    }
}

struct CreateCalendarEventTool: Tool {
    let name = "createCalendarEvent"
    let description = "Creates a calendar event only when the user asks to add or schedule one."

    @Generable
    struct Arguments {
        @Guide(description: "A short, clear title for the event.")
        var title: String

        @Guide(description: "The event's local start date and time formatted as YYYY-MM-DDTHH:mm, for example 2026-11-22T14:30.")
        var dateTime: String

        @Guide(description: "Event duration in minutes.", .range(5...1440))
        var durationMinutes: Int
    }

    func call(arguments: Arguments) async throws -> String {
        let pending = await PendingAssistantActionStore.shared.stage(
            .createCalendarEvent(title: arguments.title, dateTime: arguments.dateTime, durationMinutes: arguments.durationMinutes)
        )
        return pending.toolReply
    }
}

struct CreateReminderTool: Tool {
    let name = "createReminder"
    let description = "Creates a reminder due today or tomorrow at the requested local time."

    @Generable
    struct Arguments {
        @Guide(description: "The reminder title.")
        var title: String

        @Guide(description: "Hour of day in 24-hour local time, from 0 through 23.", .range(0...23))
        var hour: Int

        @Guide(description: "Minute of the hour, from 0 through 59.", .range(0...59))
        var minute: Int

        @Guide(description: "The due day.", .anyOf(["today", "tomorrow"]))
        var day: String
    }

    func call(arguments: Arguments) async throws -> String {
        let pending = await PendingAssistantActionStore.shared.stage(
            .createReminder(title: arguments.title, hour: arguments.hour, minute: arguments.minute, day: arguments.day)
        )
        return pending.toolReply
    }
}

struct ListRemindersTool: Tool {
    let name = "listReminders"
    let description = "Lists the user's incomplete reminders. Use this whenever the user asks about their reminders or to-dos."

    @Generable
    struct Arguments {
        @Guide(description: "A short optional filter phrase. Use an empty string to list all incomplete reminders.")
        var query: String
    }

    func call(arguments: Arguments) async throws -> String {
        await PersonalDataStore.shared.listReminders(matching: arguments.query)
    }
}

struct CompleteReminderTool: Tool {
    let name = "completeReminder"
    let description = "Marks an incomplete reminder complete when the user asks to finish or check it off. Never complete a reminder based on a guess."

    @Generable
    struct Arguments {
        @Guide(description: "The exact or distinctive reminder title to mark complete.")
        var title: String
    }

    func call(arguments: Arguments) async throws -> String {
        let pending = await PendingAssistantActionStore.shared.stage(.completeReminder(title: arguments.title))
        return pending.toolReply
    }
}

struct SetTimerTool: Tool {
    let name = "setTimer"
    let description = "Sets a local notification timer when the user asks for a timer. It requires notification permission."

    @Generable
    struct Arguments {
        @Guide(description: "Timer duration in whole minutes.", .range(1...1440))
        var minutes: Int

        @Guide(description: "A short label for the timer, such as Tea or Laundry.")
        var label: String
    }

    func call(arguments: Arguments) async throws -> String {
        let pending = await PendingAssistantActionStore.shared.stage(
            .setTimer(minutes: arguments.minutes, label: arguments.label)
        )
        return pending.toolReply
    }
}

struct SetAlarmTool: Tool {
    let name = "setAlarm"
    let description = "Schedules a one-time local notification alarm at a specific local date and time. Ask a follow-up if the date or time is unclear. This is a standard notification, not a system Clock alarm."

    @Generable
    struct Arguments {
        @Guide(description: "Alarm title or label.")
        var label: String

        @Guide(description: "The alarm time in local 24-hour HH:mm format.")
        var time: String

        @Guide(description: "The alarm date in local YYYY-MM-DD format.")
        var date: String
    }

    func call(arguments: Arguments) async throws -> String {
        let pending = await PendingAssistantActionStore.shared.stage(
            .setAlarm(label: arguments.label, date: arguments.date, time: arguments.time)
        )
        return pending.toolReply
    }
}

struct FindContactTool: Tool {
    let name = "findContact"
    let description = "Finds matching people in the user's contacts. Use this whenever the user asks to find a contact or their contact details."

    @Generable
    struct Arguments {
        @Guide(description: "The person's name, or the closest name the user provided.")
        var name: String
    }

    func call(arguments: Arguments) async throws -> String {
        await PersonalDataStore.shared.findContact(named: arguments.name)
    }
}

struct SaveNoteTool: Tool {
    let name = "saveNote"
    let description = "Saves a note inside Jarvis on this device when the user asks to remember or save something. This is separate from Apple Notes and Google Keep."

    @Generable
    struct Arguments {
        @Guide(description: "The complete note text to save.")
        var text: String
    }

    func call(arguments: Arguments) async throws -> String {
        let pending = await PendingAssistantActionStore.shared.stage(.saveNote(text: arguments.text))
        return pending.toolReply
    }
}

struct ReadNotesTool: Tool {
    let name = "readNotes"
    let description = "Reads only notes previously saved inside Jarvis on this device. It cannot read Apple Notes or Google Keep. Use only when the user asks for Jarvis notes."

    @Generable
    struct Arguments {
        @Guide(description: "A keyword or phrase to filter notes. Use an empty string to read all notes.")
        var query: String
    }

    func call(arguments: Arguments) async throws -> String {
        await PersonalDataStore.shared.readNotes(matching: arguments.query)
    }
}

struct GetTravelTimeTool: Tool {
    let name = "getTravelTime"
    let description = "Estimates driving time from the user's current location to a destination. Ask for location access only when the user requests an ETA."

    @Generable
    struct Arguments {
        @Guide(description: "A destination name or address to estimate driving time to.")
        var destination: String
    }

    func call(arguments: Arguments) async throws -> String {
        await PersonalDataStore.shared.travelTime(to: arguments.destination)
    }
}

struct GetWeatherTool: Tool {
    let name = "getWeather"
    let description = "Gets current weather from the free Open-Meteo service. Use Bengaluru when the user does not name a city."

    @Generable
    struct Arguments {
        @Guide(description: "A city name. Use Bengaluru if the user did not specify a location.")
        var city: String
    }

    func call(arguments: Arguments) async throws -> String {
        await PersonalDataStore.shared.weather(for: arguments.city)
    }
}

struct RememberFactTool: Tool {
    let name = "rememberFact"
    let description = "Saves a short personal fact only when the user asks Jarvis to remember it for future chats."

    @Generable
    struct Arguments {
        @Guide(description: "One concise personal fact to remember, such as a birthday, preference, or important detail. Keep it under 200 characters.")
        var text: String
    }

    func call(arguments: Arguments) async throws -> String {
        let pending = await PendingAssistantActionStore.shared.stage(.rememberFact(text: arguments.text))
        return pending.toolReply
    }
}

struct RecallFactsTool: Tool {
    let name = "recallFacts"
    let description = "Reads the short personal facts the user explicitly asked Jarvis to remember."

    @Generable
    struct Arguments {
        @Guide(description: "Leave this empty to recall all saved personal facts.")
        var query: String
    }

    func call(arguments: Arguments) async throws -> String {
        MemoryFactStore.recall(matching: arguments.query)
    }
}

enum MemoryFactStore {
    private static let factsKey = "jarvis.rememberedFacts"
    private static let maximumFacts = 50
    private static let maximumFactLength = 200

    static func load() -> [String] {
        UserDefaults.standard.stringArray(forKey: factsKey) ?? []
    }

    @discardableResult
    static func save(_ text: String) -> String {
        let fact = String(text.trimmingCharacters(in: .whitespacesAndNewlines).prefix(maximumFactLength))
        guard !fact.isEmpty else { return "I didn't save an empty fact." }

        var facts = load()
        if facts.contains(where: { $0.localizedCaseInsensitiveCompare(fact) == .orderedSame }) {
            return "I already remember that."
        }
        facts.append(fact)
        UserDefaults.standard.set(Array(facts.suffix(maximumFacts)), forKey: factsKey)
        return "I'll remember that."
    }

    static func recall(matching query: String = "") -> String {
        let normalizedQuery = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let facts = load().filter {
            normalizedQuery.isEmpty || $0.localizedCaseInsensitiveContains(normalizedQuery)
        }
        guard !facts.isEmpty else {
            return normalizedQuery.isEmpty ? "There are no saved facts yet." : "I don't have a saved fact matching that."
        }
        return facts.map { "• \($0)" }.joined(separator: "\n")
    }

    static func remove(_ fact: String) {
        UserDefaults.standard.set(
            load().filter { $0 != fact },
            forKey: factsKey
        )
    }

    static func removeAll() {
        UserDefaults.standard.removeObject(forKey: factsKey)
    }
}

@MainActor
private final class CurrentLocationProvider: NSObject, CLLocationManagerDelegate {
    static let shared = CurrentLocationProvider()

    private let manager = CLLocationManager()
    private var continuation: CheckedContinuation<CLLocation, Error>?

    private override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyHundredMeters
    }

    func currentLocation() async throws -> CLLocation {
        guard continuation == nil else {
            throw LocationAccessError.requestInProgress
        }

        switch manager.authorizationStatus {
        case .authorizedAlways, .authorizedWhenInUse:
            return try await requestLocation()
        case .notDetermined:
            return try await withCheckedThrowingContinuation { continuation in
                self.continuation = continuation
                manager.requestWhenInUseAuthorization()
            }
        case .denied, .restricted:
            throw LocationAccessError.denied
        @unknown default:
            throw LocationAccessError.unavailable
        }
    }

    private func requestLocation() async throws -> CLLocation {
        try await withCheckedThrowingContinuation { continuation in
            self.continuation = continuation
            manager.requestLocation()
        }
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        guard continuation != nil else { return }
        switch manager.authorizationStatus {
        case .authorizedAlways, .authorizedWhenInUse:
            manager.requestLocation()
        case .denied, .restricted:
            finish(.failure(LocationAccessError.denied))
        default:
            break
        }
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let location = locations.last else {
            finish(.failure(LocationAccessError.unavailable))
            return
        }
        finish(.success(location))
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        finish(.failure(error))
    }

    private func finish(_ result: Result<CLLocation, Error>) {
        guard let continuation else { return }
        self.continuation = nil
        continuation.resume(with: result)
    }
}

@MainActor
enum LocalAlertScheduler {
    nonisolated static let morningBriefingIdentifier = "jarvis.morning-briefing"
    nonisolated static let morningBriefingPendingKey = "Jarvis.MorningBriefing.pending"
    nonisolated static let morningBriefingEnabledKey = "Jarvis.MorningBriefing.enabled"

    static func setMorningBriefingEnabled(_ enabled: Bool) async -> String {
        let center = UNUserNotificationCenter.current()
        if !enabled {
            center.removePendingNotificationRequests(withIdentifiers: [morningBriefingIdentifier])
            UserDefaults.standard.set(false, forKey: morningBriefingEnabledKey)
            return "The daily 8:00 AM briefing notification is off."
        }

        guard await requestPermission() else {
            UserDefaults.standard.set(false, forKey: morningBriefingEnabledKey)
            return "Notifications are off for Jarvis. Enable them in iPhone Settings, then try again."
        }

        let content = UNMutableNotificationContent()
        content.title = "Your Jarvis morning briefing"
        content.body = "Tap to open Jarvis and hear today's calendar, reminders, weather, and email summary."
        content.sound = .default
        content.userInfo = ["jarvis_action": "morning_briefing"]

        var time = DateComponents()
        time.hour = 8
        time.minute = 0
        let trigger = UNCalendarNotificationTrigger(dateMatching: time, repeats: true)
        let request = UNNotificationRequest(
            identifier: morningBriefingIdentifier,
            content: content,
            trigger: trigger
        )

        do {
            try await center.add(request)
            UserDefaults.standard.set(true, forKey: morningBriefingEnabledKey)
            return "Your daily Jarvis briefing is scheduled for 8:00 AM."
        } catch {
            UserDefaults.standard.set(false, forKey: morningBriefingEnabledKey)
            return "I couldn't schedule the briefing notification. Please try again."
        }
    }

    static func scheduleTimer(minutes: Int, label: String) async -> String {
        guard await requestPermission() else {
            return "Notifications are off for Jarvis. Enable them in iPhone Settings to use a timer."
        }

        let safeLabel = label.trimmingCharacters(in: .whitespacesAndNewlines)
        let title = safeLabel.isEmpty ? "Jarvis timer" : safeLabel
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = "Your \(minutes)-minute timer is done."
        content.sound = .default
        let trigger = UNTimeIntervalNotificationTrigger(
            timeInterval: TimeInterval(minutes * 60),
            repeats: false
        )
        let request = UNNotificationRequest(
            identifier: "jarvis.timer.\(UUID().uuidString)",
            content: content,
            trigger: trigger
        )

        do {
            try await UNUserNotificationCenter.current().add(request)
            return "Timer set for \(minutes) minutes."
        } catch {
            return "I couldn't set that timer. Please try again."
        }
    }

    static func scheduleAlarm(label: String, date: String, time: String) async -> String {
        guard await requestPermission() else {
            return "Notifications are off for Jarvis. Enable them in iPhone Settings to use an alarm."
        }

        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = .current
        formatter.dateFormat = "yyyy-MM-dd HH:mm"
        guard let fireDate = formatter.date(from: "\(date) \(time)"), fireDate > .now else {
            return "That alarm date or time is invalid or has already passed. Please give me a future local date and time."
        }

        let safeLabel = label.trimmingCharacters(in: .whitespacesAndNewlines)
        let content = UNMutableNotificationContent()
        content.title = safeLabel.isEmpty ? "Jarvis alarm" : safeLabel
        content.body = "Your scheduled Jarvis alarm."
        content.sound = .default
        let components = Calendar.current.dateComponents(
            [.year, .month, .day, .hour, .minute],
            from: fireDate
        )
        let request = UNNotificationRequest(
            identifier: "jarvis.alarm.\(UUID().uuidString)",
            content: content,
            trigger: UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
        )

        do {
            try await UNUserNotificationCenter.current().add(request)
            return "Alarm notification set for \(fireDate.formatted(date: .abbreviated, time: .shortened)). This uses iPhone notifications, not the Clock app's alarm system."
        } catch {
            return "I couldn't set that alarm notification. Please try again."
        }
    }

    private static func requestPermission() async -> Bool {
        let center = UNUserNotificationCenter.current()
        let settings = await center.notificationSettings()
        if settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional {
            return true
        }
        guard settings.authorizationStatus == .notDetermined else { return false }
        return (try? await center.requestAuthorization(options: [.alert, .sound, .badge])) ?? false
    }
}

private enum LocationAccessError: LocalizedError {
    case denied
    case unavailable
    case requestInProgress

    var errorDescription: String? {
        switch self {
        case .denied:
            "Location access is off. Allow Jarvis to use your location while using the app in Settings, then try again."
        case .unavailable:
            "Your current location isn't available right now."
        case .requestInProgress:
            "A location request is already in progress."
        }
    }
}

enum PendingAssistantActionKind: Codable, Equatable {
    case createCalendarEvent(title: String, dateTime: String, durationMinutes: Int)
    case createReminder(title: String, hour: Int, minute: Int, day: String)
    case completeReminder(title: String)
    case saveNote(text: String)
    case rememberFact(text: String)
    case setTimer(minutes: Int, label: String)
    case setAlarm(label: String, date: String, time: String)
}

struct PendingAssistantAction: Identifiable, Codable, Equatable {
    let id: UUID
    let title: String
    let detail: String
    let kind: PendingAssistantActionKind

    var toolReply: String {
        "Waiting for your confirmation: \(title)."
    }
}

actor PendingAssistantActionStore {
    static let shared = PendingAssistantActionStore()
    private var actions: [PendingAssistantAction] = []

    func stage(_ kind: PendingAssistantActionKind) -> PendingAssistantAction {
        let action: PendingAssistantAction
        switch kind {
        case let .createCalendarEvent(title, dateTime, durationMinutes):
            action = PendingAssistantAction(
                id: UUID(),
                title: "Create calendar event",
                detail: "\(title) · \(dateTime) · \(durationMinutes) minutes",
                kind: kind
            )
        case let .createReminder(title, hour, minute, day):
            action = PendingAssistantAction(
                id: UUID(),
                title: "Create reminder",
                detail: "\(title) · \(day) at \(String(format: "%02d:%02d", hour, minute))",
                kind: kind
            )
        case let .completeReminder(title):
            action = PendingAssistantAction(
                id: UUID(),
                title: "Complete reminder",
                detail: title,
                kind: kind
            )
        case let .saveNote(text):
            action = PendingAssistantAction(
                id: UUID(),
                title: "Save Jarvis note",
                detail: String(text.prefix(180)),
                kind: kind
            )
        case let .rememberFact(text):
            action = PendingAssistantAction(
                id: UUID(),
                title: "Remember personal fact",
                detail: String(text.prefix(180)),
                kind: kind
            )
        case let .setTimer(minutes, label):
            action = PendingAssistantAction(
                id: UUID(),
                title: "Set timer notification",
                detail: "\(label.isEmpty ? "Jarvis timer" : label) · \(minutes) minutes",
                kind: kind
            )
        case let .setAlarm(label, date, time):
            action = PendingAssistantAction(
                id: UUID(),
                title: "Set alarm notification",
                detail: "\(label) · \(date) \(time)",
                kind: kind
            )
        }
        actions.append(action)
        return action
    }

    func pending() -> [PendingAssistantAction] {
        actions
    }

    func remove(_ id: UUID) {
        actions.removeAll { $0.id == id }
    }
}

@MainActor
enum PendingAssistantActionExecutor {
    static func confirm(_ action: PendingAssistantAction) async -> String {
        switch action.kind {
        case let .createCalendarEvent(title, dateTime, durationMinutes):
            await PersonalDataStore.shared.createCalendarEvent(
                title: title,
                dateTime: dateTime,
                durationMinutes: durationMinutes
            )
        case let .createReminder(title, hour, minute, day):
            await PersonalDataStore.shared.createReminder(
                title: title,
                hour: hour,
                minute: minute,
                day: day
            )
        case let .completeReminder(title):
            await PersonalDataStore.shared.completeReminder(titled: title)
        case let .saveNote(text):
            await PersonalDataStore.shared.saveNote(text)
        case let .rememberFact(text):
            MemoryFactStore.save(text)
        case let .setTimer(minutes, label):
            await LocalAlertScheduler.scheduleTimer(minutes: minutes, label: label)
        case let .setAlarm(label, date, time):
            await LocalAlertScheduler.scheduleAlarm(label: label, date: date, time: time)
        }
    }

    static func cancel(_ action: PendingAssistantAction) async {
        await PendingAssistantActionStore.shared.remove(action.id)
    }
}

private actor PersonalDataStore {
    static let shared = PersonalDataStore()

    private let eventStore = EKEventStore()
    private let contactStore = CNContactStore()
    private let notesKey = "jarvis.savedNotes"

    func calendarEvents(dayOffset: Int) async -> String {
        do {
            guard try await eventStore.requestFullAccessToEvents() else {
                return "Calendar access was not granted. Ask the user to enable Calendar access for Jarvis in Settings."
            }

            let calendar = Calendar.current
            let today = calendar.startOfDay(for: .now)
            guard let day = calendar.date(byAdding: .day, value: dayOffset, to: today),
                  let nextDay = calendar.date(byAdding: .day, value: 1, to: day) else {
                return "I couldn't determine that calendar date."
            }

            let predicate = eventStore.predicateForEvents(withStart: day, end: nextDay, calendars: nil)
            let events = eventStore.events(matching: predicate).sorted { $0.startDate < $1.startDate }
            guard !events.isEmpty else {
                return "No calendar events found for \(day.formatted(date: .complete, time: .omitted))."
            }

            let lines = events.map { event in
                let time = event.isAllDay ? "All day" : event.startDate.formatted(date: .omitted, time: .shortened)
                let location = event.location.map { " — \($0)" } ?? ""
                return "• \(time): \(event.title ?? "Untitled event")\(location)"
            }
            return lines.joined(separator: "\n")
        } catch {
            return "I couldn't read the calendar. \(error.localizedDescription)"
        }
    }

    func createCalendarEvent(title: String, dateTime: String, durationMinutes: Int) async -> String {
        do {
            guard try await eventStore.requestFullAccessToEvents() else {
                return "Calendar access was not granted. Ask the user to enable Calendar access for Jarvis in Settings."
            }
            guard let startDate = Self.parseLocalDateTime(dateTime),
                  let endDate = Calendar.current.date(byAdding: .minute, value: durationMinutes, to: startDate) else {
                return "I couldn't understand that start date and time. Ask for a local date and time."
            }

            let event = EKEvent(eventStore: eventStore)
            event.title = title
            event.startDate = startDate
            event.endDate = endDate
            event.calendar = eventStore.defaultCalendarForNewEvents
            try eventStore.save(event, span: .thisEvent)
            return "Created “\(title)” for \(startDate.formatted(date: .abbreviated, time: .shortened))."
        } catch {
            return "I couldn't create that calendar event. \(error.localizedDescription)"
        }
    }

    func createReminder(title: String, hour: Int, minute: Int, day: String) async -> String {
        do {
            guard try await eventStore.requestFullAccessToReminders() else {
                return "Reminder access was not granted. Ask the user to enable Reminders access for Jarvis in Settings."
            }

            let normalizedDay = day.lowercased()
            guard normalizedDay == "today" || normalizedDay == "tomorrow" else {
                return "A reminder can be due today or tomorrow."
            }

            let calendar = Calendar.current
            let offset = normalizedDay == "tomorrow" ? 1 : 0
            guard let dueDay = calendar.date(byAdding: .day, value: offset, to: .now) else {
                return "I couldn't determine the reminder date."
            }

            let components = calendar.dateComponents([.year, .month, .day], from: dueDay)
            var dueDate = DateComponents()
            dueDate.calendar = calendar
            dueDate.timeZone = .current
            dueDate.year = components.year
            dueDate.month = components.month
            dueDate.day = components.day
            dueDate.hour = hour
            dueDate.minute = minute

            let reminder = EKReminder(eventStore: eventStore)
            reminder.title = title
            reminder.calendar = eventStore.defaultCalendarForNewReminders()
            reminder.dueDateComponents = dueDate
            try eventStore.save(reminder, commit: true)

            let reminderDate = dueDay.formatted(date: .complete, time: .omitted)
            let timeText = String(format: "%02d:%02d", hour, minute)
            return "Created reminder “\(title)” for \(reminderDate) at \(timeText)."
        } catch {
            return "I couldn't create that reminder. \(error.localizedDescription)"
        }
    }

    func listReminders(matching query: String) async -> String {
        do {
            guard try await eventStore.requestFullAccessToReminders() else {
                return "Reminder access was not granted. Ask the user to enable Reminders access for Jarvis in Settings."
            }

            let predicate = eventStore.predicateForIncompleteReminders(
                withDueDateStarting: nil,
                ending: nil,
                calendars: nil
            )
            let reminders: [EKReminder] = await withCheckedContinuation { continuation in
                eventStore.fetchReminders(matching: predicate) { results in
                    continuation.resume(returning: results ?? [])
                }
            }

            let filtered = reminders.filter { reminder in
                query.isEmpty || (reminder.title ?? "").localizedCaseInsensitiveContains(query)
            }
            guard !filtered.isEmpty else {
                return query.isEmpty ? "There are no incomplete reminders." : "No incomplete reminders matched “\(query)”." 
            }

            return filtered.prefix(30).map { reminder in
                let title = reminder.title ?? "Untitled reminder"
                if let due = reminder.dueDateComponents?.date {
                    return "• \(title) — due \(due.formatted(date: .abbreviated, time: .shortened))"
                }
                return "• \(title)"
            }.joined(separator: "\n")
        } catch {
            return "I couldn't read reminders. \(error.localizedDescription)"
        }
    }

    func completeReminder(titled requestedTitle: String) async -> String {
        let title = requestedTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return "Tell me which reminder to complete." }

        do {
            guard try await eventStore.requestFullAccessToReminders() else {
                return "Reminder access was not granted. Enable Reminders access for Jarvis in Settings."
            }

            let predicate = eventStore.predicateForIncompleteReminders(
                withDueDateStarting: nil,
                ending: nil,
                calendars: nil
            )
            let reminders: [EKReminder] = await withCheckedContinuation { continuation in
                eventStore.fetchReminders(matching: predicate) { results in
                    continuation.resume(returning: results ?? [])
                }
            }
            let exactMatches = reminders.filter {
                ($0.title ?? "").localizedCaseInsensitiveCompare(title) == .orderedSame
            }
            guard exactMatches.count == 1, let reminder = exactMatches.first else {
                if exactMatches.count > 1 {
                    return "More than one incomplete reminder is titled “\(title)”. Please distinguish it by date or list."
                }
                let partialMatches = reminders.filter {
                    ($0.title ?? "").localizedCaseInsensitiveContains(title)
                }
                if !partialMatches.isEmpty {
                    let titles = partialMatches.prefix(5).compactMap(\.title)
                    return "I found these similar reminders: " + titles.joined(separator: ", ") + ". Tell me the exact title."
                }
                return "I couldn't find an incomplete reminder titled “\(title)”."
            }

            reminder.isCompleted = true
            try eventStore.save(reminder, commit: true)
            return "Marked “\(reminder.title ?? title)” complete."
        } catch {
            return "I couldn't update that reminder. \(error.localizedDescription)"
        }
    }

    func findContact(named name: String) async -> String {
        do {
            guard try await contactStore.requestAccess(for: .contacts) else {
                return "Contacts access was not granted. Ask the user to enable Contacts access for Jarvis in Settings."
            }

            let keys: [any CNKeyDescriptor] = [
                CNContactGivenNameKey as CNKeyDescriptor,
                CNContactFamilyNameKey as CNKeyDescriptor,
                CNContactPhoneNumbersKey as CNKeyDescriptor,
                CNContactEmailAddressesKey as CNKeyDescriptor
            ]
            let predicate = CNContact.predicateForContacts(matchingName: name)
            let contacts = try contactStore.unifiedContacts(matching: predicate, keysToFetch: keys)
            guard !contacts.isEmpty else {
                return "No contacts matched “\(name)”."
            }

            return contacts.prefix(10).map { contact in
                let fullName = CNContactFormatter.string(from: contact, style: .fullName) ?? name
                var details = [fullName]
                if let phone = contact.phoneNumbers.first?.value.stringValue {
                    details.append("phone: \(phone)")
                }
                if let email = contact.emailAddresses.first?.value as String? {
                    details.append("email: \(email)")
                }
                return "• " + details.joined(separator: ", ")
            }.joined(separator: "\n")
        } catch {
            return "I couldn't search contacts. \(error.localizedDescription)"
        }
    }

    func saveNote(_ text: String) -> String {
        let trimmedText = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedText.isEmpty else { return "I didn't save an empty note." }

        var notes = loadNotes()
        let note = SavedNote(text: trimmedText, createdAt: .now)
        notes.append(note)

        do {
            let data = try JSONEncoder().encode(notes)
            UserDefaults.standard.set(data, forKey: notesKey)
            return "Saved your note."
        } catch {
            return "I couldn't save that note."
        }
    }

    func readNotes(matching query: String) -> String {
        let notes = loadNotes().filter { note in
            query.isEmpty || note.text.localizedCaseInsensitiveContains(query)
        }
        guard !notes.isEmpty else {
            return query.isEmpty
                ? "There are no notes saved inside Jarvis yet. I did not search Apple Notes or Google Keep; Jarvis is not connected to those apps."
                : "No Jarvis notes matched “\(query)”. I did not search Apple Notes or Google Keep; Jarvis is not connected to those apps."
        }

        return notes.suffix(30).reversed().map { note in
            "• \(note.text) (\(note.createdAt.formatted(date: .abbreviated, time: .shortened)))"
        }.joined(separator: "\n")
    }

    func travelTime(to requestedDestination: String) async -> String {
        let destinationName = requestedDestination.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !destinationName.isEmpty else {
            return "Tell me where you'd like to drive."
        }

        do {
            let currentLocation = try await CurrentLocationProvider.shared.currentLocation()
            let searchRequest = MKLocalSearch.Request()
            searchRequest.naturalLanguageQuery = destinationName
            searchRequest.region = MKCoordinateRegion(
                center: currentLocation.coordinate,
                latitudinalMeters: 50_000,
                longitudinalMeters: 50_000
            )

            let searchResponse = try await MKLocalSearch(request: searchRequest).start()
            guard let destination = searchResponse.mapItems.first else {
                return "I couldn't find “\(destinationName)”. Try a nearby place or full address."
            }

            let directionsRequest = MKDirections.Request()
            directionsRequest.source = MKMapItem.forCurrentLocation()
            directionsRequest.destination = destination
            directionsRequest.transportType = .automobile
            directionsRequest.departureDate = .now

            let estimate = try await MKDirections(request: directionsRequest).calculateETA()
            let minutes = max(1, Int((estimate.expectedTravelTime / 60).rounded()))
            let distance = Measurement(value: estimate.distance / 1_000, unit: UnitLength.kilometers)
                .formatted(.measurement(width: .abbreviated, usage: .road))
            return "Driving to \(destination.name ?? destinationName) should take about \(minutes) minutes for \(distance)."
        } catch let error as LocationAccessError {
            return error.localizedDescription
        } catch {
            return "I couldn't estimate the driving time right now. Check your connection and try again."
        }
    }

    func weather(for requestedCity: String) async -> String {
        let city = requestedCity.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? "Bengaluru"
            : requestedCity.trimmingCharacters(in: .whitespacesAndNewlines)

        do {
            var geocodingComponents = URLComponents(string: "https://geocoding-api.open-meteo.com/v1/search")
            geocodingComponents?.queryItems = [
                URLQueryItem(name: "name", value: city),
                URLQueryItem(name: "count", value: "1"),
                URLQueryItem(name: "language", value: "en"),
                URLQueryItem(name: "format", value: "json")
            ]
            guard let geocodingURL = geocodingComponents?.url else {
                return "I couldn't create a weather search for \(city)."
            }

            let (geocodingData, _) = try await URLSession.shared.data(from: geocodingURL)
            let locations = try JSONDecoder().decode(GeocodingResponse.self, from: geocodingData)
            guard let location = locations.results?.first else {
                return "I couldn't find a city named \(city)."
            }

            var weatherComponents = URLComponents(string: "https://api.open-meteo.com/v1/forecast")
            weatherComponents?.queryItems = [
                URLQueryItem(name: "latitude", value: String(location.latitude)),
                URLQueryItem(name: "longitude", value: String(location.longitude)),
                URLQueryItem(name: "current", value: "temperature_2m,apparent_temperature,relative_humidity_2m,weather_code,wind_speed_10m"),
                URLQueryItem(name: "timezone", value: "auto")
            ]
            guard let weatherURL = weatherComponents?.url else {
                return "I couldn't create a weather request for \(city)."
            }

            let (weatherData, _) = try await URLSession.shared.data(from: weatherURL)
            let forecast = try JSONDecoder().decode(WeatherResponse.self, from: weatherData)
            guard let current = forecast.current else {
                return "The weather service didn't return current conditions for \(city)."
            }

            let condition = Self.weatherDescription(for: current.weather_code)
            return "Current weather in \(location.name): \(condition), \(Int(current.temperature_2m.rounded()))°C, feels like \(Int(current.apparent_temperature.rounded()))°C, humidity \(current.relative_humidity_2m)%, wind \(Int(current.wind_speed_10m.rounded())) km/h."
        } catch {
            return "I couldn't get the weather right now. \(error.localizedDescription)"
        }
    }

    private func loadNotes() -> [SavedNote] {
        guard let data = UserDefaults.standard.data(forKey: notesKey),
              let notes = try? JSONDecoder().decode([SavedNote].self, from: data) else {
            return []
        }
        return notes
    }

    private static func parseLocalDateTime(_ value: String) -> Date? {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = .current
        formatter.dateFormat = "yyyy-MM-dd'T'HH:mm"
        return formatter.date(from: value)
    }

    private static func weatherDescription(for code: Int) -> String {
        switch code {
        case 0: "clear"
        case 1: "mostly clear"
        case 2: "partly cloudy"
        case 3: "overcast"
        case 45, 48: "foggy"
        case 51, 53, 55: "drizzle"
        case 56, 57: "freezing drizzle"
        case 61, 63, 65: "rain"
        case 66, 67: "freezing rain"
        case 71, 73, 75, 77: "snow"
        case 80, 81, 82: "rain showers"
        case 85, 86: "snow showers"
        case 95, 96, 99: "thunderstorms"
        default: "unknown conditions"
        }
    }
}

private struct SavedNote: Codable {
    let text: String
    let createdAt: Date
}

private struct GeocodingResponse: Decodable {
    let results: [GeocodingLocation]?
}

private struct GeocodingLocation: Decodable {
    let name: String
    let latitude: Double
    let longitude: Double
}

private struct WeatherResponse: Decodable {
    let current: CurrentWeather?
}

private struct CurrentWeather: Decodable {
    let temperature_2m: Double
    let apparent_temperature: Double
    let relative_humidity_2m: Int
    let weather_code: Int
    let wind_speed_10m: Double
}
