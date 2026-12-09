import Foundation

public enum Home: Equatable, Hashable, Sendable {
    case day(DateStr)
    case inList(String)
}

public struct Todo: Identifiable, Equatable, Hashable, Sendable {
    public let id: String
    public let text: String
    public let description: String?
    public let isHeading: Bool
    public let listId: String?
    public let date: DateStr?
    public let position: String
    public let highlight: String?
    public let completedAt: Int64?
    public let seriesId: String?
    public let seriesDate: DateStr?
    public let rolloverCount: Int
    public let remindAt: Int64?
    public let notificationId: String?
    public let collapsed: Bool
    public let createdAt: Int64
    public let deletedAt: Int64?

    public var completed: Bool { completedAt != nil }

    public init(_ c: Row) {
        id = c.str("id")
        text = c.str("text")
        description = c.strOrNull("description")
        isHeading = c.bool("is_heading")
        listId = c.strOrNull("list_id")
        date = c.strOrNull("date")
        position = c.str("position")
        highlight = c.strOrNull("highlight")
        completedAt = c.longOrNull("completed_at")
        seriesId = c.strOrNull("series_id")
        seriesDate = c.strOrNull("series_date")
        rolloverCount = c.int("rollover_count")
        remindAt = c.longOrNull("remind_at")
        notificationId = c.strOrNull("notification_id")
        collapsed = c.bool("collapsed")
        createdAt = c.long("created_at")
        deletedAt = c.longOrNull("deleted_at")
    }
}

public struct Placement: Equatable, Sendable {
    public let date: DateStr?
    public let listId: String?
    public let position: String
}

public struct Series: Identifiable, Equatable, Sendable {
    public let id: String
    public let text: String
    public let description: String?
    public let rule: RepeatRule
    public let startDate: DateStr
    public let endDate: DateStr?
    public let highlight: String?

    public static func from(_ c: Row) -> Series? {
        guard let rule = RepeatRule.fromJson(c.str("rule")) else { return nil }
        return Series(id: c.str("id"), text: c.str("text"), description: c.strOrNull("description"), rule: rule,
                      startDate: c.str("start_date"), endDate: c.strOrNull("end_date"), highlight: c.strOrNull("highlight"))
    }
}

public struct ListGroup: Identifiable, Equatable, Sendable {
    public let id: String
    public let name: String
    public let position: String
    public let collapsed: Bool

    public init(_ c: Row) {
        id = c.str("id")
        name = c.str("name")
        position = c.str("position")
        collapsed = c.bool("collapsed")
    }
}

public struct TodoList: Identifiable, Equatable, Hashable, Sendable {
    public let id: String
    public let name: String
    public let emoji: String?
    public let groupId: String
    public let position: String

    public init(_ c: Row) {
        id = c.str("id")
        name = c.str("name")
        emoji = c.strOrNull("emoji")
        groupId = c.str("group_id")
        position = c.str("position")
    }
}

public struct Countdown: Identifiable, Equatable, Sendable {
    public let id: String
    public let title: String
    public let emoji: String
    public let kind: String
    public let targetDate: DateStr
    public let targetTime: String?
    public let birthYear: Int?
    public let showInWidget: Bool
    public let notify: [Int]
    public let notificationIds: [String]
    public let archivedAt: Int64?
    public let createdAt: Int64
    public let deletedAt: Int64?

    public var dates: CountdownDates { CountdownDates(kind, targetDate, birthYear: birthYear) }

    public init(_ c: Row) {
        id = c.str("id")
        title = c.str("title")
        emoji = c.str("emoji")
        kind = c.str("kind")
        targetDate = c.str("target_date")
        targetTime = c.strOrNull("target_time")
        birthYear = c.intOrNull("birth_year")
        showInWidget = c.bool("show_in_widget")
        notify = Countdown.ints(c.str("notify"))
        notificationIds = Countdown.strings(c.str("notification_ids"))
        archivedAt = c.longOrNull("archived_at")
        createdAt = c.long("created_at")
        deletedAt = c.longOrNull("deleted_at")
    }

    static func ints(_ json: String) -> [Int] {
        ((try? JSONSerialization.jsonObject(with: Data(json.utf8))) as? [NSNumber])?.map(\.intValue) ?? []
    }

    static func strings(_ json: String) -> [String] {
        ((try? JSONSerialization.jsonObject(with: Data(json.utf8))) as? [Any])?.compactMap { $0 as? String } ?? []
    }
}

public struct Habit: Identifiable, Equatable, Sendable {
    public let id: String
    public let title: String
    public let emoji: String
    public let kind: String
    public let target: Int
    public let days: Int
    public let startDate: DateStr
    public let position: String
    public let archivedAt: Int64?
    public let deletedAt: Int64?
    public let cue: String?

    public var schedule: Schedule { Schedule(kind, target, days, startDate) }

    public init(_ c: Row) {
        id = c.str("id")
        title = c.str("title")
        emoji = c.str("emoji")
        kind = c.str("kind")
        target = c.int("target")
        days = c.int("days")
        startDate = c.str("start_date")
        position = c.str("position")
        archivedAt = c.longOrNull("archived_at")
        deletedAt = c.longOrNull("deleted_at")
        cue = c.strOrNull("cue")
    }
}

public func jsonArray(_ ints: [Int]) -> String { "[" + ints.map(String.init).joined(separator: ",") + "]" }
