import Foundation

public struct TodoDetails: Equatable {
    public var text: String
    public var description: String?
    public var highlight: String?
    public var remindAt: Int64?
    public var rule: RepeatRule?

    public init(text: String, description: String?, highlight: String?, remindAt: Int64?, rule: RepeatRule?) {
        self.text = text
        self.description = description
        self.highlight = highlight
        self.remindAt = remindAt
        self.rule = rule
    }
}

/// User actions on to-dos, with undo where the Kotlin app offers it.
@MainActor
public enum TodoActions {
    private static var ui: Ui { Ui.shared }

    private static func dayLabel(_ date: DateStr) -> String {
        if date == ui.today { return "today" }
        if date == Dates.addDays(ui.today, 1) { return "tomorrow" }
        return Dates.format(date, "EEE, d MMM")
    }

    private static func homeLabel(_ home: Home, _ listName: String?) -> String {
        switch home {
        case .inList: listName ?? "list"
        case .day(let d): dayLabel(d)
        }
    }

    public static func toggle(_ id: String) {
        guard let todo = TodoRepo.get(id) else { return }
        if todo.completed {
            TodoRepo.setCompleted([id], nil)
            Reminders.syncTodo(id)
            return
        }
        TodoRepo.setCompleted([id], Db.now())
        Reminders.cancelTodo(id)
        if let date = todo.date, TodoRepo.countOpenOn(date) == 0, Prefs.shared.celebration { ui.cleared += 1 }
    }

    public static func completeAll(_ date: DateStr) {
        let ids = TodoRepo.items(.day(date)).filter { !$0.isHeading && !$0.completed }.map(\.id)
        if ids.isEmpty { return }
        TodoRepo.setCompleted(ids, Db.now())
        ids.forEach(Reminders.cancelTodo)
        Snack.show("Completed \(ids.count) \(ids.count == 1 ? "to-do" : "to-dos")") {
            TodoRepo.setCompleted(ids, nil)
            ids.forEach(Reminders.syncTodo)
        }
    }

    private static func softDeleteWithUndo(_ todo: Todo) {
        TodoRepo.softDelete(todo.id)
        Reminders.cancelTodo(todo.id)
        Snack.show("To-do deleted") {
            TodoRepo.restore(todo.id)
            Reminders.syncTodo(todo.id)
        }
    }

    public static func delete(_ id: String) {
        guard let todo = TodoRepo.get(id) else { return }
        guard let seriesId = todo.seriesId, let seriesDate = todo.seriesDate else {
            softDeleteWithUndo(todo)
            return
        }
        Dialogs.shared.show("Delete repeating to-do", Markdown.plainText(todo.text), [
            DialogAction("Delete this one") {
                Reminders.cancelTodo(id)
                SeriesRepo.skipInstance(id, seriesId, seriesDate)
            },
            DialogAction("Delete series", "destructive") {
                Reminders.cancelTodo(id)
                SeriesRepo.delete(seriesId, from: seriesDate)
            },
            DialogAction("Cancel", "cancel"),
        ])
    }

    private static func detachIfSeries(_ todo: Todo) {
        if let s = todo.seriesId, let d = todo.seriesDate { SeriesRepo.detachInstance(s, d) }
    }

    public static func moveTo(_ id: String, _ home: Home, listName: String? = nil) {
        guard let todo = TodoRepo.get(id) else { return }
        let before = TodoRepo.placementOf(todo)
        detachIfSeries(todo)
        TodoRepo.move(id, home)
        Reminders.syncTodo(id)
        Snack.show("Moved to \(homeLabel(home, listName))") {
            TodoRepo.restorePlacement(id, before)
            Reminders.syncTodo(id)
        }
    }

    public static func moveToTomorrow(_ id: String) {
        guard let date = TodoRepo.get(id)?.date else { return }
        moveTo(id, .day(Dates.addDays(date, 1)))
    }

    public static func moveToToday(_ id: String) { moveTo(id, .day(ui.today)) }

    public static func moveUnfinished(_ from: DateStr, _ home: Home, listName: String? = nil) {
        let moved = TodoRepo.moveOpenItems(from, to: home)
        if moved.isEmpty { return }
        Snack.show("Moved \(moved.count) to \(homeLabel(home, listName))") {
            for (id, placement) in moved { TodoRepo.restorePlacement(id, placement) }
        }
    }

    public static func setHighlight(_ id: String, _ highlight: String?) {
        guard let todo = TodoRepo.get(id) else { return }
        TodoRepo.update(id, ("highlight", highlight))
        detachIfSeries(todo)
    }

    @discardableResult
    public static func addFromInput(_ input: String, _ home: Home, _ where_: Where, keepWords: Bool = false, note: String = "") -> Todo? {
        let text = input.trimmed()
        if text.isEmpty { return nil }
        let description: String? = note.trimmed().isEmpty ? nil : note.trimmed()
        if keepWords { return TodoRepo.create(home, text, description: description, where: where_) }
        let base: DateStr
        if case .day(let d) = home { base = d } else { base = ui.today }
        let smart = SmartInput.parse(text, today: ui.today)
        if !smart.found { return TodoRepo.create(home, text, description: description, where: where_) }
        let title = smart.title.isEmpty ? text : smart.title
        let (hour, minute) = parseTime(smart.time)

        if let rule = smart.rule {
            let from = smart.date ?? base
            let start = Recurrence.expand(rule, start: from, end: nil, from: from, to: Dates.addDays(from, 400)).first ?? from
            let series = SeriesRepo.create(title, rule, start, description: description)
            SeriesRepo.materialize(start, start)
            let todo = TodoRepo.items(.day(start)).first { $0.seriesId == series.id }
            if let todo, smart.time != nil { Reminders.setTodoReminder(todo.id, Dates.toMillis(start, hour: hour, minute: minute)) }
            if home != .day(start) { Snack.show("Repeats from \(dayLabel(start))") }
            return home == .day(start) ? todo : nil
        }

        let day = smart.date ?? base
        let target: Home
        if case .day = home { target = .day(day) } else { target = home }
        guard let todo = TodoRepo.create(target, title, description: description, where: target == home ? where_ : .bottom) else { return nil }
        var inList = false
        if case .inList = home { inList = true }
        if smart.time != nil || inList { Reminders.setTodoReminder(todo.id, Dates.toMillis(day, hour: hour, minute: minute)) }
        if target != home { Snack.show("Added to \(dayLabel(day))") }
        return target == home ? todo : nil
    }

    public static func saveEdit(_ id: String, _ input: String, description: String? = nil, keepDescription: Bool = true) {
        guard let todo = TodoRepo.get(id) else { return }
        let text = input.trimmed()
        if text.isEmpty {
            delete(id)
            return
        }
        let nextDescription: String? = keepDescription ? todo.description : description.flatMap { $0.trimmed().isEmpty ? nil : $0.trimmed() }
        if text == todo.text && nextDescription == todo.description { return }

        if let seriesId = todo.seriesId, let seriesDate = todo.seriesDate {
            Dialogs.shared.show("Edit repeating to-do", Markdown.plainText(text), [
                DialogAction("This one") {
                    SeriesRepo.detachInstance(seriesId, seriesDate)
                    TodoRepo.update(id, ("text", text), ("description", nextDescription))
                    Reminders.syncTodo(id)
                },
                DialogAction("All future", "primary") {
                    SeriesRepo.updateText(seriesId, from: seriesDate, ("text", text), ("description", nextDescription))
                },
                DialogAction("Cancel", "cancel"),
            ])
            return
        }
        TodoRepo.update(id, ("text", text), ("description", nextDescription))
        Reminders.syncTodo(id)
    }

    public static func saveDetails(_ id: String, _ next: TodoDetails, currentRule: RepeatRule?) {
        guard let todo = TodoRepo.get(id) else { return }
        if next.highlight != todo.highlight { setHighlight(id, next.highlight) }
        if next.remindAt != todo.remindAt { Reminders.setTodoReminder(id, next.remindAt) }
        let ruleChanged = next.rule != currentRule
        let text = next.text.trimmed()
        let description: String? = next.description.flatMap { $0.trimmed().isEmpty ? nil : $0.trimmed() }
        if ruleChanged, let seriesId = todo.seriesId, let seriesDate = todo.seriesDate {
            if text != todo.text || description != todo.description {
                SeriesRepo.updateText(seriesId, from: seriesDate, ("text", text), ("description", description))
            }
            applyRule(id, next.rule)
            return
        }
        saveEdit(id, text, description: description, keepDescription: false)
        if ruleChanged { applyRule(id, next.rule) }
    }

    private static func applyRule(_ id: String, _ rule: RepeatRule?) {
        guard let todo = TodoRepo.get(id), let date = todo.date else { return }
        if let seriesId = todo.seriesId, let seriesDate = todo.seriesDate {
            if let rule {
                SeriesRepo.changeRule(seriesId, from: seriesDate, rule)
                SeriesRepo.materialize(seriesDate, seriesDate)
            } else {
                TodoRepo.update(id, ("series_id", SqlValue.null), ("series_date", SqlValue.null))
                SeriesRepo.delete(seriesId, from: seriesDate)
            }
            return
        }
        if let rule {
            let created = SeriesRepo.create(todo.text, rule, date, highlight: todo.highlight, description: todo.description)
            TodoRepo.update(id, ("series_id", created.id), ("series_date", date))
        }
    }
}
