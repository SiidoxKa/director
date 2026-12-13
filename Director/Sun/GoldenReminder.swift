import Foundation
import UserNotifications

@MainActor enum GoldenReminder {
    static func schedule(
        locationID: String, name: String, date: Date, latitude: Double, longitude: Double, timeZone: TimeZone,
        minutes: Int
    ) async throws {
        let center = UNUserNotificationCenter.current()
        guard try await center.requestAuthorization(options: [.alert, .sound]) else { throw ReminderError.denied }
        let plan = DayPlan(date: date, latitude: latitude, longitude: longitude, timeZone: timeZone)
        let starts = plan.sunEvents.filter {
            $0.name == "Morning blue hour ends / golden hour begins" || $0.name == "Evening golden hour begins"
        }
        var count = 0
        for event in starts {
            let fire = event.date.addingTimeInterval(-Double(minutes) * 60)
            guard fire > Date() else { continue }
            var cal = Calendar(identifier: .gregorian)
            cal.timeZone = timeZone
            var parts = cal.dateComponents([.year, .month, .day, .hour, .minute, .second], from: fire)
            parts.timeZone = timeZone
            let content = UNMutableNotificationContent()
            content.title = String(localized: "Golden hour is approaching")
            content.body = name
            content.sound = .default
            let id = "golden.\(locationID).\(Int(event.date.timeIntervalSince1970))"
            try await center.add(
                UNNotificationRequest(
                    identifier: id, content: content,
                    trigger: UNCalendarNotificationTrigger(dateMatching: parts, repeats: false)))
            count += 1
        }
        if count == 0 { throw ReminderError.noEvent }
    }
    static func cancelAll() { UNUserNotificationCenter.current().removeAllPendingNotificationRequests() }
}
enum ReminderError: LocalizedError {
    case denied, noEvent
    var errorDescription: String? {
        switch self {
        case .denied: String(localized: "Notifications are disabled in iPhone Settings.")
        case .noEvent: String(localized: "There is no upcoming golden hour on this date at this location.")
        }
    }
}
