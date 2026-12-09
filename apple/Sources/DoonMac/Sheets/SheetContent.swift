import DoonCore
import SwiftUI

private let RULE_PRESETS: [(String, RepeatRule)] = [
    ("Every day", RepeatRule("daily", 1)),
    ("Every weekday", RepeatRule("weekly", 1, [1, 2, 3, 4, 5])),
    ("Every week", RepeatRule("weekly", 1)),
    ("Every month", RepeatRule("monthly", 1)),
    ("Every year", RepeatRule("yearly", 1)),
]

struct SheetContent: View {
    let entry: SheetEntry

    var body: some View {
        switch entry.route {
        case .todoDetails(let id): TodoDetailsSheet(id: id)
        case .moveTo(let id, let fromDate): MoveToSheet(id: id, fromDate: fromDate)
        case .listEditor(let listId, let groupId, let mode): ListEditorSheet(listId: listId, groupId: groupId, mode: mode)
        case .countdownEditor(let id): CountdownEditorSheet(id: id)
        case .habitEditor(let id): HabitEditorSheet(id: id)
        case .emoji(let pick): EmojiSheet(onPick: pick.onPick)
        case .reorderFolders: ReorderFoldersSheet()
        case .account(let create, let fromOnboarding): AccountSheet(startCreating: create, fromOnboarding: fromOnboarding)
        }
    }
}

/// An unbordered multi-line text field with a placeholder.
struct PlainField: View {
    @Binding var value: String
    let placeholder: String
    let style: TextStyle
    var autoFocus = false
    var singleLine = false
    var onSubmit: (() -> Void)? = nil
    @FocusState private var focused: Bool

    var body: some View {
        let s = style.fitted
        ZStack(alignment: .topLeading) {
            if value.isEmpty { Txt(placeholder, s, c.inkMuted).allowsHitTesting(false) }
            Group {
                if singleLine { TextField("", text: $value) } else { TextField("", text: $value, axis: .vertical) }
            }
            .textFieldStyle(.plain)
            .font(Font(s.nsFont))
            .foregroundStyle(c.ink)
            .tint(c.accent)
            .focused($focused)
            .onSubmit { onSubmit?() }
            .onChange(of: value) { _, v in if v.count > 2000 { value = String(v.prefix(2000)) } }
        }
        .onAppear { if autoFocus { DispatchQueue.main.async { focused = true } } }
    }
}

private struct DetailRow: View {
    let ic: Ic
    let label: String
    var value: String? = nil
    var tint: Color? = nil
    let onClick: () -> Void

    var body: some View {
        HStack(spacing: Space.l) {
            Icon(ic, tint ?? c.inkMuted, 20)
            Txt(label, Ty.body, tint ?? c.ink).frame(maxWidth: .infinity, alignment: .leading)
            if let value { Txt(value, Ty.secondary, value == "None" || value == "Never" ? c.inkMuted : c.accentText, maxLines: 1).frame(maxWidth: 200, alignment: .trailing) }
        }
        .padding(.horizontal, GUTTER)
        .frame(minHeight: 56)
        .hairlineBottom(c.hairline)
        .tap(pressedColor: c.hairline, label: label, action: onClick)
    }
}

private struct EditorLabel: View {
    let text: String

    var body: some View {
        Txt(text.uppercased(), Ty.label, c.inkMuted)
            .padding(.horizontal, GUTTER)
            .padding(.top, Space.xxl)
            .padding(.bottom, Space.s)
    }
}

private struct BigButton: View {
    let label: String
    let ready: Bool
    let action: () -> Void

    var body: some View {
        Txt(label, Ty.nav, ready ? c.onAccent : c.inkMuted)
            .frame(maxWidth: .infinity, minHeight: 56)
            .background(ready ? c.accent : c.hairline)
            .tap(pressedScale: 0.97, label: label, enabled: ready, action: action)
            .padding(.horizontal, GUTTER)
    }
}

// MARK: To-do details

private struct TodoDetailsSheet: View {
    let id: String
    @Environment(\.sheetClose) private var close
    @St private var initial: Todo?
    @St private var openedAt = Db.now()
    @St private var currentRule: RepeatRule?
    @St private var text = ""
    @St private var description = ""
    @St private var highlight: String?
    @St private var reminder: (DateStr, String)?
    @St private var rule: RepeatRule?
    @St private var phrase = ""
    @St private var panel: String?
    @St private var loaded = false

    init(id: String) {
        self.id = id
        let t = TodoRepo.get(id)
        let r = t?.seriesId.flatMap { SeriesRepo.get($0)?.rule }
        _initial = State(initialValue: t)
        _currentRule = State(initialValue: r)
        _text = State(initialValue: t?.text ?? "")
        _description = State(initialValue: t?.description ?? "")
        _highlight = State(initialValue: t?.highlight)
        _reminder = State(initialValue: t?.remindAt.map { (Dates.dateOfMillis($0), Dates.formatMillis($0, "HH:mm")) })
        _rule = State(initialValue: r)
    }

    var body: some View {
        let today = Ui.shared.today
        let _ = Live.shared.version(T.todos)
        let live = TodoRepo.get(id)
        if let initial, let live, live.deletedAt == nil {
            let typed = phrase.isEmpty ? nil : ParseRepeat.ruleOnly(phrase)
            let chosenRule = phrase.isEmpty ? rule : (typed ?? rule)
            let remindAt = reminder.map { r -> Int64 in let (h, m) = parseTime(r.1); return Dates.toMillis(r.0, hour: h, minute: m) }
            let inPast = remindAt != nil && remindAt != initial.remindAt && remindAt! <= openedAt
            let save = {
                close()
                TodoActions.saveDetails(id, TodoDetails(text: text, description: description, highlight: highlight, remindAt: remindAt, rule: chosenRule), currentRule: currentRule)
            }
            let place = live.date.map { $0 == today ? "Today" : $0 == Dates.addDays(today, 1) ? "Tomorrow" : Dates.format($0, "EEEE, d MMMM") }
                ?? live.listId.flatMap { ListRepo.get($0)?.name } ?? "List"
            SheetFrame(title: "", expandable: true, action: SheetAction(label: "Save", enabled: !text.trimmed().isEmpty && !inPast, run: save)) {
                Txt(place.uppercased(), Ty.label, c.inkMuted).padding(.horizontal, GUTTER).padding(.bottom, Space.s)
                HStack(alignment: .top, spacing: 0) {
                    Checkbox(checked: live.completed) { TodoActions.toggle(id) }
                    PlainField(value: $text, placeholder: "Task name", style: TextStyle(font: Fonts.medium, size: 20, lineHeight: 26)).padding(.top, 10)
                }
                .padding(.leading, GUTTER - 11)
                .padding(.trailing, GUTTER)
                HStack(alignment: .top, spacing: Space.l) {
                    Icon(.textLines, c.inkMuted, 20).padding(.top, 1)
                    PlainField(value: $description, placeholder: "Add a description", style: Ty.secondary.size(15, 21)).frame(minHeight: 48, alignment: .top)
                }
                .padding(.horizontal, GUTTER)
                .padding(.top, Space.s)
                .padding(.bottom, Space.l)
                .hairlineBottom(c.hairline)

                DetailRow(ic: .bell, label: "Reminder", value: reminder.map { "\(Dates.format($0.0, "EEE d MMM")) · \($0.1)" } ?? "None") {
                    if reminder == nil { reminder = (live.date ?? today, "09:00") }
                    panel = panel == "reminder" ? nil : "reminder"
                }
                if panel == "reminder", let r = reminder {
                    VStack(alignment: .leading, spacing: 0) {
                        if live.date == nil { DatePicker(value: r.0) { reminder = ($0, r.1) } }
                        TimePicker(value: r.1) { reminder = (r.0, $0) }
                        if inPast { Txt("That time has already passed.", Ty.caption, c.inkMuted).padding(.horizontal, GUTTER).padding(.vertical, Space.xs) }
                        OptionRow("No reminder", destructive: true) {
                            reminder = nil
                            panel = nil
                        }
                    }
                    .padding(.bottom, Space.s)
                }
                if live.date != nil {
                    let ruleText = chosenRule.map { r -> String in
                        let d = Recurrence.describe(r)
                        return (d.hasPrefix("Repeats ") ? String(d.dropFirst(8)) : d).capitalizedFirst()
                    } ?? "Never"
                    DetailRow(ic: .repeat, label: "Repeat", value: ruleText) { panel = panel == "repeat" ? nil : "repeat" }
                    if panel == "repeat" {
                        VStack(alignment: .leading, spacing: 0) {
                            Field(value: $phrase, placeholder: "Type a rule, like every mon and thu").padding(.horizontal, GUTTER).padding(.top, Space.s)
                            if !phrase.isEmpty && typed == nil {
                                Txt("Not understood yet. Try “every 2 weeks” or “every 15th”.", Ty.caption, c.inkMuted).padding(.horizontal, GUTTER).padding(.vertical, Space.xs)
                            }
                            ForEach(RULE_PRESETS, id: \.0) { label, preset in
                                OptionRow(label, selected: phrase.isEmpty && rule == preset) {
                                    phrase = ""
                                    rule = preset
                                }
                            }
                            OptionRow("Never", selected: phrase.isEmpty && rule == nil) {
                                phrase = ""
                                rule = nil
                            }
                        }
                        .padding(.bottom, Space.s)
                    }
                }
                HStack(spacing: Space.l) {
                    Circle().fill(highlight.map { c.highlightBar($0) } ?? .clear)
                        .overlay(Circle().strokeBorder(c.inkMuted, lineWidth: 1.5))
                        .frame(width: 20, height: 20)
                    Txt("Highlight").frame(maxWidth: .infinity, alignment: .leading)
                    HStack(spacing: 0) {
                        ForEach(highlightIds, id: \.self) { hid in
                            Circle().fill(c.highlightBar(hid))
                                .overlay(Circle().strokeBorder(highlight == hid ? c.ink : .clear, lineWidth: 2))
                                .frame(width: 22, height: 22)
                                .frame(width: 32, height: HIT_TARGET)
                                .tap(pressedScale: 0.85, label: "Highlight \(hid)") { highlight = highlight == hid ? nil : hid }
                        }
                    }
                }
                .padding(.leading, GUTTER)
                .padding(.trailing, GUTTER - Space.s)
                .frame(minHeight: 56)
                .hairlineBottom(c.hairline)
                DetailRow(ic: .trash, label: "Delete task", tint: c.dangerText) {
                    close()
                    TodoActions.delete(id)
                }
            }
        } else {
            Color.clear.frame(height: 1).onAppear { close() }
        }
    }
}

// MARK: Move to

private struct MoveToSheet: View {
    let id: String?
    let fromDate: DateStr?
    @Environment(\.sheetClose) private var close

    private func go(_ home: Home, _ listName: String? = nil) {
        if let id { TodoActions.moveTo(id, home, listName: listName) } else if let fromDate { TodoActions.moveUnfinished(fromDate, home, listName: listName) }
        close()
    }

    var body: some View {
        let today = Ui.shared.today
        let tomorrow = Dates.addDays(today, 1)
        let groups = ListRepo.groups()
        let lists = ListRepo.lists()
        SheetFrame(title: fromDate != nil ? "Move unfinished to…" : "Move to…") {
            OptionRow("Today", detail: Dates.format(today, "EEE, d MMM")) { go(.day(today)) }
            OptionRow("Tomorrow", detail: Dates.format(tomorrow, "EEE, d MMM")) { go(.day(tomorrow)) }
            SectionLabel(text: "Pick a date")
            DatePicker(value: nil) { go(.day($0)) }
            ForEach(groups) { group in
                let inGroup = lists.filter { $0.groupId == group.id }
                if !inGroup.isEmpty {
                    SectionLabel(text: group.name)
                    ForEach(inGroup) { list in OptionRow(list.name) { go(.inList(list.id), list.name) } }
                }
            }
        }
    }
}

// MARK: Lists and folders

private struct ListEditorSheet: View {
    let listId: String?
    let groupId: String?
    let mode: String?
    @Environment(\.sheetClose) private var close
    @St private var name = ""
    @St private var chosenGroup: String?
    @St private var groups: [ListGroup] = []
    @St private var existingList: TodoList?
    @FocusState private var focused: Bool

    init(listId: String?, groupId: String?, mode: String?) {
        self.listId = listId
        self.groupId = groupId
        self.mode = mode
        let groups = ListRepo.groups()
        let isGroup = mode == "group" || (groupId != nil && mode != "list")
        let existingGroup = isGroup ? groups.first { $0.id == groupId } : nil
        let existingList = listId.flatMap { ListRepo.get($0) }
        _groups = State(initialValue: groups)
        _existingList = State(initialValue: existingList)
        _name = State(initialValue: existingList?.name ?? existingGroup?.name ?? "")
        _chosenGroup = State(initialValue: existingList?.groupId ?? (mode == "list" ? groupId : nil))
    }

    var body: some View {
        let isGroup = mode == "group" || (groupId != nil && mode != "list")
        let existingGroup = isGroup ? groups.first { $0.id == groupId } : nil
        let targetGroup = chosenGroup ?? groups.first?.id
        let editing = existingList != nil || existingGroup != nil
        let noun = isGroup ? "folder" : "list"
        let blank = name.trimmed().isEmpty
        let save = {
            let trimmed = name.trimmed()
            guard !trimmed.isEmpty else { return }
            if isGroup {
                if let existingGroup { ListRepo.updateGroup(existingGroup.id, ("name", trimmed)) } else { _ = ListRepo.createGroup(trimmed) }
            } else if let existingList {
                ListRepo.updateList(existingList.id, ("name", trimmed))
            } else if let targetGroup {
                _ = ListRepo.createList(trimmed, targetGroup)
            }
            close()
        }
        let remove = {
            Dialogs.shared.show("Delete this \(noun)?", "Everything in it is deleted too.", [
                DialogAction("Cancel", "cancel"),
                DialogAction("Delete", "destructive") {
                    if let existingGroup { ListRepo.deleteGroup(existingGroup.id) }
                    if let existingList {
                        ListRepo.deleteList(existingList.id)
                        Nav.shared.open(1)
                    }
                    close()
                },
            ])
        }
        let s = Ty.listName.fitted
        VStack(alignment: .leading, spacing: 0) {
            Txt((editing ? "Rename \(noun)" : "New \(noun)").uppercased(), Ty.label, c.inkMuted).padding(.horizontal, GUTTER)
            VStack(spacing: 0) {
                ZStack(alignment: .leading) {
                    if name.isEmpty { Txt((isGroup ? "Folder name" : "List name").uppercased(), s, c.inkMuted).allowsHitTesting(false) }
                    TextField("", text: $name)
                        .textFieldStyle(.plain)
                        .font(Font(s.nsFont))
                        .foregroundStyle(c.ink)
                        .tint(c.accent)
                        .focused($focused)
                        .onSubmit(save)
                }
                .padding(.vertical, Space.s)
                Rectangle().fill(c.accent).frame(height: 2)
            }
            .padding(.horizontal, GUTTER)
            .padding(.top, Space.s)
            if !isGroup && existingList == nil && groups.count > 1 {
                Txt("FOLDER", Ty.label, c.inkMuted).padding(.horizontal, GUTTER).padding(.top, Space.xl).padding(.bottom, Space.s)
                ScrollView(.horizontal) {
                    HStack(spacing: Space.s) {
                        ForEach(groups) { g in
                            let selected = g.id == targetGroup
                            Txt(g.name.uppercased(), Ty.nav.size(17, 20), selected ? c.onAccent : c.ink, maxLines: 1)
                                .padding(.horizontal, Space.m)
                                .frame(height: 40)
                                .background(selected ? c.accent : c.hairline)
                                .tap(label: g.name) { chosenGroup = g.id }
                        }
                    }
                    .padding(.horizontal, GUTTER)
                }
                .scrollIndicators(.never)
            }
            HStack(spacing: 0) {
                if editing {
                    Txt("DELETE", Ty.nav.size(18, 24), c.dangerText).padding(.vertical, Space.s).tap(label: "Delete \(noun)", action: remove)
                }
                Spacer()
                Txt("CANCEL", Ty.nav.size(18, 24), c.inkMuted).padding(Space.s).tap(label: "Cancel", action: close)
                Txt("SAVE", Ty.nav.size(18, 24), blank ? c.inkMuted : c.onAccent)
                    .padding(.horizontal, Space.xl)
                    .frame(height: 44)
                    .background(blank ? c.hairline : c.accent)
                    .tap(label: "Save", enabled: !blank, action: save)
                    .padding(.leading, Space.s)
            }
            .padding(.horizontal, GUTTER)
            .padding(.top, Space.xl)
        }
        .padding(.top, Space.xl)
        .padding(.bottom, Space.l)
        .frame(maxWidth: 640)
        .background(c.surface)
        .contentShape(Rectangle())
        .onTapGesture {}
        .onAppear { DispatchQueue.main.async { focused = true } }
        .onExitCommand(perform: close)
    }
}

private struct ReorderFoldersSheet: View {
    @Environment(\.sheetClose) private var close
    @St private var dragging: String?
    @St private var offset: CGFloat = 0
    private let rowHeight: CGFloat = 60

    var body: some View {
        let _ = Live.shared.version(T.groups)
        let groups = ListRepo.groups()
        let from = groups.firstIndex { $0.id == dragging } ?? -1
        let to = from < 0 ? -1 : min(max(0, from + Int((offset / rowHeight).rounded())), groups.count - 1)
        VStack(spacing: 0) {
            HStack {
                Txt("REORDER FOLDERS", Ty.label, c.inkMuted).frame(maxWidth: .infinity, alignment: .leading)
                Txt("DONE", Ty.nav.size(18, 24), c.accentText).padding(Space.s).tap(label: "Done", action: close)
            }
            .padding(.horizontal, GUTTER)
            .padding(.bottom, Space.s)
            ForEach(Array(groups.enumerated()), id: \.element.id) { index, group in
                let isDragged = group.id == dragging
                let shift: CGFloat = from < 0 || isDragged ? 0 : (index > from && index <= to) ? -rowHeight : (index >= to && index < from) ? rowHeight : 0
                HStack {
                    Txt(group.name.uppercased(), Ty.listName.size(22, 30), maxLines: 1).frame(maxWidth: .infinity, alignment: .leading)
                    Icon(.grip, c.inkMuted, 22)
                }
                .padding(.horizontal, GUTTER)
                .frame(height: rowHeight)
                .background(isDragged ? c.bg : c.surface)
                .hairlineBottom(c.hairline)
                .shadow(color: .black.opacity(isDragged ? 0.2 : 0), radius: 8)
                .offset(y: isDragged ? offset : shift)
                .zIndex(isDragged ? 1 : 0)
                .animation(isDragged ? nil : .spring(response: 0.3, dampingFraction: 0.85), value: shift)
                .gesture(
                    DragGesture(minimumDistance: 2)
                        .onChanged { v in
                            dragging = group.id
                            offset = v.translation.height
                        }
                        .onEnded { _ in
                            let f = groups.firstIndex { $0.id == group.id } ?? -1
                            let t = min(max(0, f + Int((offset / rowHeight).rounded())), groups.count - 1)
                            if f >= 0 && t != f {
                                let rest = groups.filter { $0.id != group.id }
                                ListRepo.reorderGroup(group.id, t > 0 ? rest[t - 1].position : nil, t < rest.count ? rest[t].position : nil)
                            }
                            dragging = nil
                            offset = 0
                        }
                )
            }
        }
        .padding(.top, Space.xl)
        .padding(.bottom, Space.l)
        .frame(maxWidth: 640)
        .background(c.surface)
        .contentShape(Rectangle())
        .onTapGesture {}
        .onExitCommand(perform: close)
    }
}

// MARK: Countdowns

private let COUNTDOWN_KINDS = [
    ("until", "Once", "Counts down to one date"),
    ("yearly", "Yearly", "Comes back every year. Birthdays show the age they’ll turn"),
    ("monthly", "Monthly", "Comes back every month, like pay day"),
    ("since", "Since", "Counts up from a day that has passed"),
]

private let YEARLY_WORDS = ["birthday", "bday", "anniversary", "jayanti"]

private struct CountdownEditorSheet: View {
    let id: String?
    @Environment(\.sheetClose) private var close
    @St private var existing: Countdown?
    @St private var title = ""
    @St private var kind = "until"
    @St private var kindChosen = false
    @St private var targetDate = Ui.shared.today
    @St private var hasTime = false
    @St private var time = "09:00"
    @St private var showInWidget = true
    @St private var notify: [Int] = Prefs.shared.defaultCountdownAlerts

    init(id: String?) {
        self.id = id
        let e = id.flatMap { CountdownRepo.get($0) }
        _existing = State(initialValue: e)
        if let e {
            _title = State(initialValue: e.title)
            _kind = State(initialValue: e.kind)
            _kindChosen = State(initialValue: true)
            _targetDate = State(initialValue: e.targetDate)
            _hasTime = State(initialValue: e.targetTime != nil)
            _time = State(initialValue: e.targetTime ?? "09:00")
            _showInWidget = State(initialValue: e.showInWidget)
            _notify = State(initialValue: e.notify)
        }
    }

    var body: some View {
        let today = Ui.shared.today
        let emoji = existing?.emoji ?? "🎉"
        let birthYear = existing.flatMap { targetDate == $0.targetDate ? $0.birthYear : nil }
        let draft = CountdownDates(kind, targetDate, birthYear: birthYear)
        let counted = CountdownMath.display(draft, today)
        let ready = !title.trimmed().isEmpty
        let save = {
            let name = title.trimmed()
            guard !name.isEmpty else { return }
            let targetTime: String? = hasTime && kind == "until" ? time : nil
            let alerts = kind == "since" ? [] : notify
            let savedId: String
            if let existing {
                CountdownRepo.update(existing.id, ("title", name), ("emoji", emoji), ("kind", kind), ("target_date", targetDate), ("target_time", targetTime),
                                     ("show_in_widget", showInWidget), ("notify", jsonArray(alerts)), ("birth_year", birthYear))
                savedId = existing.id
            } else {
                savedId = CountdownRepo.create(name, emoji: emoji, kind: kind, targetDate: targetDate, targetTime: targetTime, showInWidget: showInWidget, notify: alerts)
            }
            Reminders.syncCountdown(savedId)
            close()
        }
        SheetFrame(title: existing != nil ? "Edit countdown" : "New countdown", tall: true, action: SheetAction(label: "Save", enabled: ready, run: save)) {
            Field(value: $title, placeholder: "What’s coming up?", style: Ty.display.size(26, 32), autoFocus: existing == nil)
                .padding(.horizontal, GUTTER)
                .padding(.top, Space.s)
                .onChange(of: title) { _, t in
                    if !kindChosen && kind == "until" && YEARLY_WORDS.contains(where: { t.lowercased().contains($0) }) { kind = "yearly" }
                }
            EditorLabel(text: "Type")
            HStack(spacing: 6) {
                ForEach(COUNTDOWN_KINDS, id: \.0) { k, label, _ in
                    Choice(label: label, selected: kind == k) {
                        kind = k
                        kindChosen = true
                    }
                }
            }
            .padding(.horizontal, GUTTER)
            Txt(COUNTDOWN_KINDS.first { $0.0 == kind }?.2 ?? "", Ty.caption, c.inkMuted).padding(.horizontal, GUTTER).padding(.top, Space.s)

            HStack(alignment: .bottom, spacing: Space.m) {
                Txt(counted.value.replacingOccurrences(of: " 🎉", with: "").uppercased(), Ty.display.size(56, 58), c.accentText, maxLines: 1, tabular: true)
                VStack(alignment: .leading, spacing: 2) {
                    if !counted.unit.isEmpty { Txt(counted.unit.uppercased(), Ty.nav, c.ink, maxLines: 1) }
                    Txt("\(CountdownMath.dateLine(draft, today)) \(CountdownMath.titleWithAge(draft, "", today).trimmed())".trimmed(), Ty.caption, c.inkMuted, maxLines: 2)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.bottom, 6)
            }
            .padding(.horizontal, GUTTER)
            .padding(.top, Space.xxl)

            EditorLabel(text: kind == "since" ? "Started on" : "Date")
            DatePicker(value: targetDate) { d in
                targetDate = d
                if kind == "until" && d < today { kind = "yearly" }
            }
            if kind == "until" {
                SwitchOptionRow(label: "Add a time", value: hasTime) { hasTime = $0 }
                if hasTime { TimePicker(value: time) { time = $0 }.padding(.vertical, Space.s) }
            }
            if kind != "since" {
                EditorLabel(text: "Remind me")
                HStack(spacing: 6) {
                    ForEach(CountdownMath.alerts, id: \.0) { offset, label in
                        Choice(label: label, selected: notify.contains(offset)) {
                            if notify.contains(offset) { notify.removeAll { $0 == offset } } else { notify.append(offset) }
                        }
                    }
                }
                .padding(.horizontal, GUTTER)
            }
            SwitchOptionRow(label: "Show on the home-screen widget", value: showInWidget) { showInWidget = $0 }.padding(.top, Space.l)
            BigButton(label: existing != nil ? "SAVE CHANGES" : "ADD COUNTDOWN", ready: ready, action: save).padding(.top, Space.l)
        }
    }
}

// MARK: Habits

private let MAX_TARGET = 20
private let CUES = ["When I wake up", "After breakfast", "After work", "Before bed"]

private struct HabitEditorSheet: View {
    let id: String?
    @Environment(\.sheetClose) private var close
    @St private var existing: Habit?
    @St private var title = ""
    @St private var kind = "build"
    @St private var target = 1
    @St private var days = HabitMath.everyDay
    @St private var picking = false
    @St private var startDate = Ui.shared.today
    @St private var earlier = false
    @St private var cue = ""

    init(id: String?) {
        self.id = id
        let e = id.flatMap { HabitRepo.get($0) }
        _existing = State(initialValue: e)
        if let e {
            _title = State(initialValue: e.title)
            _kind = State(initialValue: e.kind)
            _target = State(initialValue: e.target)
            _days = State(initialValue: e.days)
            _picking = State(initialValue: e.days != HabitMath.everyDay && e.days != HabitMath.weekdays)
            _startDate = State(initialValue: e.startDate)
            _earlier = State(initialValue: e.startDate != Ui.shared.today)
            _cue = State(initialValue: e.cue ?? "")
        }
    }

    var body: some View {
        let today = Ui.shared.today
        let build = kind == "build"
        let ready = !title.trimmed().isEmpty
        let save = {
            let name = title.trimmed()
            guard !name.isEmpty else { return }
            let t = build ? target : 1
            let d = build ? days : HabitMath.everyDay
            let when_: String? = build && !cue.trimmed().isEmpty ? cue.trimmed() : nil
            if let existing {
                HabitRepo.update(existing.id, ("title", name), ("kind", kind), ("target", t), ("days", d), ("start_date", startDate), ("cue", when_))
            } else {
                HabitRepo.create(name, kind: kind, target: t, days: d, startDate: startDate, cue: when_)
            }
            close()
        }
        SheetFrame(title: existing != nil ? "Edit habit" : "New habit", tall: true, action: SheetAction(label: "Save", enabled: ready, run: save)) {
            if existing == nil {
                EditorLabel(text: "Start or stop?")
                HStack(spacing: 6) {
                    Choice(label: "Start doing", selected: build) { kind = "build" }
                    Choice(label: "Stop doing", selected: !build) { kind = "quit" }
                }
                .padding(.horizontal, GUTTER)
                Txt(build ? "Something you want to do more." : "Something you want to do less.", Ty.caption, c.inkMuted).padding(.horizontal, GUTTER).padding(.top, Space.s)
            }
            EditorLabel(text: build ? "What will you do?" : "What will you stop?")
            Field(value: $title, placeholder: build ? "Read 2 pages" : "Smoking", style: Ty.display.size(24, 30), autoFocus: existing == nil).padding(.horizontal, GUTTER)
            if build {
                Txt("Keep it tiny. Two minutes is enough to start.", Ty.caption, c.inkMuted).padding(.horizontal, GUTTER).padding(.top, Space.s)
                EditorLabel(text: "When will you do it?")
                Field(value: $cue, placeholder: "After I make tea", maxLength: 60).padding(.horizontal, GUTTER)
                VStack(spacing: 6) {
                    ForEach(0..<2, id: \.self) { r in
                        HStack(spacing: 6) {
                            ForEach(CUES[(r * 2)..<(r * 2 + 2)], id: \.self) { option in
                                Choice(label: option, selected: cue == option) { cue = cue == option ? "" : option }
                            }
                        }
                    }
                }
                .padding(.horizontal, GUTTER)
                .padding(.top, Space.s)
                Txt("Linking it to something you already do helps it stick.", Ty.caption, c.inkMuted).padding(.horizontal, GUTTER).padding(.top, Space.s)

                EditorLabel(text: "How often?")
                HStack(spacing: 6) {
                    Choice(label: "Every day", selected: !picking && days == HabitMath.everyDay) { picking = false; days = HabitMath.everyDay }
                    Choice(label: "Weekdays", selected: !picking && days == HabitMath.weekdays) { picking = false; days = HabitMath.weekdays }
                    Choice(label: "Pick days", selected: picking) { picking = true }
                }
                .padding(.horizontal, GUTTER)
                if picking {
                    HStack(spacing: 4) {
                        ForEach((0..<7).map { (Prefs.shared.weekStart + $0) % 7 }, id: \.self) { weekday in
                            let name = Dates.format(Dates.addDays("2026-11-01", weekday), "EEE")
                            Choice(label: name, selected: days & (1 << weekday) != 0, style: Ty.nav.size(14, 16)) {
                                let next = days ^ (1 << weekday)
                                if next != 0 { days = next }
                            }
                        }
                    }
                    .padding(.horizontal, GUTTER)
                    .padding(.top, Space.s)
                }
                EditorLabel(text: "How many times a day?")
                HStack(spacing: 6) {
                    Choice(label: "−", selected: false, style: Ty.nav.size(24, 26)) { target = max(1, target - 1) }.frame(width: 56, height: 48)
                    Txt(target == 1 ? "ONCE" : "\(target) TIMES", Ty.nav, c.ink).frame(maxWidth: .infinity, minHeight: 48)
                    Choice(label: "+", selected: false, style: Ty.nav.size(24, 26)) { target = min(MAX_TARGET, target + 1) }.frame(width: 56, height: 48)
                }
                .padding(.horizontal, GUTTER)
            } else {
                EditorLabel(text: "When did you stop?")
                HStack(spacing: 6) {
                    Choice(label: "Today", selected: !earlier) { earlier = false; startDate = today }
                    Choice(label: "Earlier", selected: earlier) { earlier = true }
                }
                .padding(.horizontal, GUTTER)
                if earlier { DatePicker(value: startDate) { startDate = $0 > today ? today : $0 }.padding(.top, Space.s) }
                Txt("Slips happen. You can log them, and the count starts again.", Ty.caption, c.inkMuted).padding(.horizontal, GUTTER).padding(.top, Space.s)
            }
            BigButton(label: existing != nil ? "SAVE CHANGES" : build ? "START THIS HABIT" : "START COUNTING", ready: ready, action: save).padding(.top, Space.xxl)
        }
    }
}

// MARK: Emoji

private let COMMON_EMOJI = [
    "🎂", "🎉", "🎁", "🎈", "💍", "❤️", "👶", "🎓", "🏆", "⭐",
    "✈️", "🌴", "🏖️", "🏔️", "🗺️", "🚗", "🚆", "🏠", "🔑", "🛋️",
    "💼", "📅", "📌", "📝", "💰", "💳", "🧾", "📦", "🛒", "🍽️",
    "☕", "🍕", "🥂", "🍰", "🏃", "🚴", "🧘", "💪", "⚽", "🎾",
    "🎬", "🎵", "🎸", "🎮", "📚", "🎨", "📷", "🌱", "🌸", "🌞",
    "🌙", "❄️", "🎄", "🎃", "🪔", "🐶", "🐾", "💊", "🦷", "🧠",
]

private struct EmojiSheet: View {
    let onPick: (String) -> Void
    @Environment(\.sheetClose) private var close
    @St private var typed = ""

    var body: some View {
        SheetFrame(title: "Emoji") {
            LazyVGrid(columns: Array(repeating: GridItem(.fixed(HIT_TARGET + 8), spacing: 0), count: 10), spacing: 0) {
                ForEach(COMMON_EMOJI, id: \.self) { e in
                    Txt(e, Ty.h2).frame(width: HIT_TARGET + 8, height: HIT_TARGET + 8).tap(label: e) {
                        onPick(e)
                        close()
                    }
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.horizontal, Space.m)
            Field(value: $typed, placeholder: "Or type any emoji")
                .padding(.horizontal, GUTTER)
                .padding(.top, Space.l)
                .onChange(of: typed) { _, t in
                    let trimmed = t.trimmed()
                    guard let first = trimmed.first else { return }
                    onPick(String(first))
                    close()
                }
        }
    }
}

// MARK: Account

private let MIN_PASSWORD = 8

struct AccountSheet: View {
    let startCreating: Bool
    let fromOnboarding: Bool
    @Environment(\.sheetClose) private var close
    @St private var creating = false
    @St private var address = ""
    @St private var password = ""
    @St private var busy = false
    @St private var error: String?
    @St private var notice: String?

    init(startCreating: Bool, fromOnboarding: Bool) {
        self.startCreating = startCreating
        self.fromOnboarding = fromOnboarding
        _creating = State(initialValue: startCreating)
    }

    var body: some View {
        let email = address.trimmed()
        let ready = !busy && email.contains("@") && email.contains(".") && password.count >= (creating ? MIN_PASSWORD : 1)
        let submit = {
            guard ready else { return }
            busy = true
            error = nil
            notice = nil
            let wasCreating = creating
            Task { @MainActor in
                let result = wasCreating ? await Account.shared.createAccount(email, password) : await Account.shared.logIn(email, password)
                busy = false
                switch result {
                case .done:
                    if fromOnboarding { Prefs.shared.setOnboarded(true) }
                    Snack.show(wasCreating ? "Account created. Syncing" : "Logged in. Syncing")
                    close()
                case .confirmEmail:
                    creating = false
                    password = ""
                    notice = "Check your inbox for a link to confirm \(email), then log in here."
                case .failed(let message):
                    error = message
                }
            }
        }
        SheetFrame(title: creating ? "Create account" : "Log in", tall: true) {
            label("Email")
            Field(value: $address, placeholder: "you@example.com", autoFocus: true, maxLength: 254)
                .padding(.horizontal, GUTTER)
                .onChange(of: address) { _, _ in error = nil }
            label("Password")
            Field(value: $password, placeholder: creating ? "At least \(MIN_PASSWORD) characters" : "Your password", secret: true, maxLength: 128, onSubmit: submit)
                .padding(.horizontal, GUTTER)
                .onChange(of: password) { _, _ in error = nil }
            if let message = error ?? notice {
                Txt(message, Ty.secondary, error != nil ? c.dangerText : c.accentText).padding(.horizontal, GUTTER).padding(.top, Space.m)
            }
            Txt(busy ? (creating ? "CREATING…" : "LOGGING IN…") : creating ? "CREATE ACCOUNT" : "LOG IN", Ty.nav, ready || busy ? c.onAccent : c.inkMuted)
                .frame(maxWidth: .infinity, minHeight: 56)
                .background(ready || busy ? c.accent : c.hairline)
                .tap(pressedScale: 0.97, label: creating ? "Create account" : "Log in", enabled: ready, action: submit)
                .padding(.horizontal, GUTTER)
                .padding(.top, Space.xl)
            Txt(creating ? "Have an account? Log in" : "New to Doon? Create an account", Ty.secondaryStrong, c.accentText)
                .frame(maxWidth: .infinity, minHeight: 48)
                .tap(label: "Switch", enabled: !busy) {
                    creating.toggle()
                    error = nil
                    notice = nil
                }
                .padding(.top, Space.s)
            Txt("Your to-dos are encrypted with your password before they leave this device, so only your devices can read them. If you forget the password, synced data can't be recovered.", Ty.caption, c.inkMuted)
                .padding(.horizontal, GUTTER)
                .padding(.top, Space.l)
                .padding(.bottom, Space.xxl)
        }
    }

    private func label(_ text: String) -> some View {
        Txt(text.uppercased(), Ty.label, c.inkMuted)
            .padding(.horizontal, GUTTER)
            .padding(.top, Space.xl)
            .padding(.bottom, Space.s)
    }
}

struct AccountRows: View {
    var body: some View {
        let account = Account.shared
        if let email = account.email {
            let status = account.syncing ? "Syncing…" : account.problem ?? (account.lastSynced > 0 ? "Synced at " + Dates.formatMillis(account.lastSynced, "HH:mm") : "Waiting to sync")
            OptionRow(email, detail: status, onClick: account.needsLogIn ? { Nav.shared.openSheet(.account()) } : nil)
            OptionRow("Sync now") { account.requestSync(pull: true) }
            OptionRow("Log out", detail: "Your data stays on this device", destructive: true) {
                Dialogs.shared.show("Log out?", "Doon stops syncing. Everything already here stays on this device.", [
                    DialogAction("Log out", "destructive") {
                        account.logOut()
                        Snack.show("Logged out")
                    },
                    DialogAction("Cancel", "cancel"),
                ])
            }
        } else {
            OptionRow("Log in", detail: "Sync your to-dos, countdowns and habits across devices") { Nav.shared.openSheet(.account()) }
            OptionRow("Create account", detail: "Free. Email and password only") { Nav.shared.openSheet(.account(create: true)) }
        }
    }
}
