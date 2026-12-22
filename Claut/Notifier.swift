import Foundation
import UserNotifications

/// Local notifications. While the iPhone is locked, iOS shows them on the watch.
enum Notifier {
    static let reminderPrefix = "reminder-"

    static func requestPermission() async {
        _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])
    }

    static func announce(reply: ChatMessage) {
        post(id: "reply-\(reply.id)", title: appName, body: reply.text)
    }

    static func announce(problem: String, for messageID: String) {
        post(id: "reply-\(messageID)", title: "Couldn't finish that", body: problem)
    }

    private static func post(id: String, title: String, body: String, trigger: UNNotificationTrigger? = nil) {
        UNUserNotificationCenter.current().add(request(id: id, title: title, body: body, trigger: trigger))
    }

    private static func request(id: String, title: String, body: String, trigger: UNNotificationTrigger?) -> UNNotificationRequest {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        content.threadIdentifier = "wristhand"
        return UNNotificationRequest(identifier: id, content: content, trigger: trigger)
    }

    /// Runs Claude's schedule_reminder tool. Returns the tool result and whether it is an error.
    static func scheduleReminder(input: [String: Any], now: Date = Date()) async -> (text: String, isError: Bool) {
        switch parseReminder(input: input, now: now) {
        case .failure(let problem): return (problem.message, true)
        case .success(let reminder):
            let center = UNUserNotificationCenter.current()
            let status = await center.notificationSettings().authorizationStatus
            guard status == .authorized || status == .provisional else {
                return ("Notifications are turned off for \(appName), so the reminder was not set. "
                    + "The person can turn them on in the iPhone's Settings app.", true)
            }
            let parts = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute, .second], from: reminder.date)
            let trigger = UNCalendarNotificationTrigger(dateMatching: parts, repeats: false)
            do {
                try await center.add(request(id: reminderPrefix + UUID().uuidString, title: "Reminder",
                                             body: reminder.text, trigger: trigger))
                return ("Reminder set for \(reminder.date.formatted(date: .complete, time: .shortened)).", false)
            } catch {
                return ("The reminder could not be set: \(error.localizedDescription)", true)
            }
        }
    }

    struct Reminder { var text: String; var date: Date }
    struct ReminderProblem: Error { var message: String }

    static func parseReminder(input: [String: Any], now: Date) -> Result<Reminder, ReminderProblem> {
        guard let text = input["text"] as? String, !text.isEmpty else { return .failure(.init(message: "The text is missing.")) }
        let plain = ISO8601DateFormatter()
        let fractional = ISO8601DateFormatter()
        fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        guard let at = input["at"] as? String, let date = plain.date(from: at) ?? fractional.date(from: at) else {
            return .failure(.init(message: "The time must be ISO 8601 with a UTC offset, such as 2026-03-01T17:30:00+07:00."))
        }
        guard date > now else { return .failure(.init(message: "That time has already passed.")) }
        return .success(Reminder(text: text, date: date))
    }
}
