import DoonCore
import Foundation
import UserNotifications

/// Schedules to-do reminders and countdown alerts as macOS notifications, so they arrive even when Doon is closed.
@MainActor @Observable
final class MacReminders {
    static let shared = MacReminders()
    private static let defaultAlertHour = 9
    private static let limit = 60
    private(set) var denied = false
    @ObservationIgnored private var asked = false
    @ObservationIgnored private var pending: Task<Void, Never>?

    struct Due {
        let key: String
        let at: Int64
        let title: String
        let body: String
    }

    static func planCountdownAlerts(_ item: Countdown, _ today: DateStr, _ now: Int64) -> [(Int, Int64)] {
        if item.kind == "since" || item.archivedAt != nil || item.deletedAt != nil { return [] }
        let target = CountdownMath.nextOccurrence(item.dates, today)
        return item.notify.map { offset in
            let (h, m) = parseTime(offset == 0 ? item.targetTime : nil, fallbackHour: defaultAlertHour)
            return (offset, Dates.toMillis(Dates.addDays(target, -offset), hour: h, minute: m))
        }
        .filter { $0.1 > now }
        .sorted { $0.1 < $1.1 }
    }

    private func upcoming(_ now: Int64) -> [Due] {
        let todos = Db.rows(
            "SELECT id, text, remind_at FROM todos WHERE remind_at > ? AND completed_at IS NULL AND deleted_at IS NULL ORDER BY remind_at LIMIT 40",
            [now]
        ).map { Due(key: "todo:" + ($0.string(0) ?? ""), at: $0.long(2) ?? 0, title: "Reminder", body: Markdown.plainText($0.string(1) ?? "")) }
        let today = Dates.today()
        let countdowns = CountdownRepo.all().flatMap { item in
            Self.planCountdownAlerts(item, today, now).map { offset, at in
                let body = offset == 0 ? "It’s today" : offset == 1 ? "Tomorrow" : "In \(offset) days"
                return Due(key: "countdown:\(item.id):\(offset)", at: at, title: item.title, body: body)
            }
        }
        return (todos + countdowns).sorted { $0.at < $1.at }
    }

    func reschedule() {
        guard Bundle.main.bundleIdentifier != nil else { return }
        pending?.cancel()
        pending = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(150))
            guard let self, !Task.isCancelled else { return }
            await self.apply()
        }
    }

    private func apply() async {
        let due = Array(upcoming(Db.now()).prefix(Self.limit))
        let center = UNUserNotificationCenter.current()
        var status = await center.notificationSettings().authorizationStatus
        if status == .notDetermined && !due.isEmpty && !asked {
            asked = true
            _ = try? await center.requestAuthorization(options: [.alert, .sound])
            status = await center.notificationSettings().authorizationStatus
        }
        denied = status == .denied
        center.removeAllPendingNotificationRequests()
        guard status == .authorized || status == .provisional else { return }
        for d in due {
            let content = UNMutableNotificationContent()
            content.title = d.title
            content.body = d.body
            content.sound = .default
            let date = Date(timeIntervalSince1970: Double(d.at) / 1000)
            let parts = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute, .second], from: date)
            let trigger = UNCalendarNotificationTrigger(dateMatching: parts, repeats: false)
            try? await center.add(UNNotificationRequest(identifier: d.key, content: content, trigger: trigger))
        }
    }
}
