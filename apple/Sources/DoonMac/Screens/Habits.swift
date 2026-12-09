import DoonCore
import SwiftUI

private enum Slot: CaseIterable { case due, done, rest, stop }

private struct HabitDay: Identifiable {
    let habit: Habit
    let logs: [DayLog]
    let count: Int
    let slot: Slot
    var id: String { habit.id }
}

private func dayOf(_ habit: Habit, _ logs: [DayLog], _ today: DateStr) -> HabitDay {
    let count = HabitMath.countOn(logs, today)
    let slot: Slot = habit.kind == "quit" ? .stop : count >= habit.target ? .done : HabitMath.isScheduled(habit.days, today) ? .due : .rest
    return HabitDay(habit: habit, logs: logs, count: count, slot: slot)
}

@MainActor
private func logOnce(_ habit: Habit, _ count: Int, _ today: DateStr) {
    let next = HabitMath.nextCount(habit.schedule, count)
    HabitRepo.setCount(habit.id, today, next)
    NSHapticFeedbackManager.defaultPerformer.perform(.generic, performanceTime: .now)
    if habit.kind == "quit" && next > 0 { Snack.show("It’s okay. Start again today.") { HabitRepo.setCount(habit.id, today, count) } }
}

struct HabitsScreen: View {
    var body: some View {
        let today = Ui.shared.today
        let _ = (Live.shared.version(T.habits), Live.shared.version(T.habitLogs))
        let habits = HabitRepo.all().filter { $0.archivedAt == nil }
        let days = habits.map { dayOf($0, HabitRepo.logs($0.id), today) }
        let groups = Dictionary(grouping: days) { $0.slot }
        let doneCount = groups[.done]?.filter { HabitMath.isScheduled($0.habit.days, today) }.count ?? 0
        let dueCount = (groups[.due]?.count ?? 0) + doneCount
        VStack(spacing: 0) {
            ScreenHeader(title: "Habits")
            if habits.isEmpty {
                EmptyState(title: "Start with something tiny", text: "Pick one small thing to do more, or one thing to do less. Tap + to begin.")
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        if dueCount > 0 { TodayProgress(done: doneCount, total: dueCount) }
                        ForEach([(Slot.due, "To do today"), (.done, "Done today"), (.rest, "Not today"), (.stop, "Stopping")], id: \.1) { slot, title in
                            if let rows = groups[slot] {
                                Txt(title.uppercased(), Ty.label, c.inkMuted)
                                    .padding(.horizontal, GUTTER)
                                    .padding(.top, Space.xl)
                                    .padding(.bottom, Space.xs)
                                ForEach(rows) { HabitRow(day: $0, today: today) }
                            }
                        }
                        Color.clear.frame(height: 120)
                    }
                    .animation(.spring(response: 0.3, dampingFraction: 0.85), value: days.map { "\($0.id)\($0.slot)" })
                }
                .scrollIndicators(.never)
            }
        }
    }
}

private struct TodayProgress: View {
    let done: Int
    let total: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .bottom, spacing: 0) {
                Txt("\(done)", Ty.display.size(40, 42), c.accentText, tabular: true)
                Txt(" OF \(total) DONE TODAY", Ty.nav.size(18, 22), c.ink).padding(.bottom, 4)
            }
            HStack(spacing: 4) {
                ForEach(0..<total, id: \.self) { i in
                    Rectangle().fill(i < done ? c.accent : c.hairline).frame(height: 6)
                        .animation(.easeOut(duration: 0.3).delay(0.04 * Double(i)), value: done)
                }
            }
            .padding(.top, Space.s)
            if done == total { Txt("All done. That’s how habits are made.", Ty.caption, c.inkMuted).padding(.top, Space.s) }
        }
        .padding(.horizontal, GUTTER)
        .padding(.top, Space.xs)
    }
}

private struct WeekDot: View {
    let state: DayState

    var body: some View {
        switch state {
        case .done, .clean: Rectangle().fill(c.accent)
        case .partial: Rectangle().fill(c.accent.opacity(0.45))
        case .slip: Rectangle().strokeBorder(c.inkMuted, lineWidth: 1.5)
        case .open: Rectangle().strokeBorder(c.accent, lineWidth: 1.5)
        case .missed: Rectangle().fill(c.inkMuted.opacity(0.3))
        default: Rectangle().fill(c.hairline)
        }
    }
}

private struct HabitRow: View {
    let day: HabitDay
    let today: DateStr

    var body: some View {
        let habit = day.habit
        let s = habit.schedule
        let quit = habit.kind == "quit"
        let streak = HabitMath.currentStreak(s, day.logs, today)
        let best = HabitMath.bestStreak(s, day.logs, today)
        let stats: String = quit && best > streak ? "Longest run: \(best) \(best == 1 ? "day" : "days")"
            : quit ? "Since \(Dates.format(habit.startDate, "d MMM"))"
            : streak > 0 ? "\(streak) in a row · best \(best)"
            : best > 0 ? "Best run: \(best) \(best == 1 ? "day" : "days")"
            : HabitMath.scheduleLine(s, Prefs.shared.weekStart)
        let selected = Nav.shared.stacks[3].last == .habitDetail(habit.id)
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: Space.l) {
                VStack(alignment: .leading, spacing: 4) {
                    Txt(habit.title, Ty.bodyStrong.size(19, 24), maxLines: 2)
                    if let cue = habit.cue, !cue.trimmed().isEmpty { Txt(cue, Ty.secondary, c.inkMuted, maxLines: 1) }
                    Txt(stats, Ty.caption, c.inkMuted, maxLines: 1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if quit {
                    VStack(alignment: .trailing, spacing: 0) {
                        Txt(streak < 10 ? "0\(streak)" : "\(streak)", Ty.display.size(34, 36), c.accentText, maxLines: 1, tabular: true)
                        Txt(HabitMath.streakUnit(s, streak).uppercased(), Ty.label.size(10, 16), c.inkMuted)
                    }
                } else {
                    LogBlock(count: day.count, target: habit.target) { logOnce(habit, day.count, today) }
                }
            }
            if Prefs.shared.habitWeekDots || quit {
                HStack {
                    if Prefs.shared.habitWeekDots {
                        HStack(spacing: 5) {
                            ForEach(0..<7, id: \.self) { i in
                                let date = Dates.addDays(today, i - 6)
                                VStack(spacing: 3) {
                                    WeekDot(state: HabitMath.dayState(s, day.logs, date, today)).frame(width: 14, height: 14)
                                    Txt(Dates.format(date, "EEEEE"), TextStyle(font: Fonts.medium, size: 9, lineHeight: 10), i == 6 ? c.ink : c.inkMuted)
                                }
                            }
                        }
                    }
                    Spacer()
                    if quit {
                        let slipped = day.count > 0
                        Txt(slipped ? "UNDO SLIP" : "I SLIPPED", Ty.nav.size(15, 18), slipped ? c.ink : c.inkMuted)
                            .padding(.horizontal, Space.m)
                            .frame(minHeight: 40)
                            .border(slipped ? c.inkMuted : c.hairline)
                            .tap(pressedScale: 0.92, label: slipped ? "Undo slip" : "I slipped") { logOnce(habit, day.count, today) }
                    }
                }
                .padding(.top, Space.l)
            }
        }
        .padding(Space.l)
        .background(selected ? c.hairline : .clear)
        .border(day.slot == .done ? c.accent.opacity(0.5) : c.hairline)
        .tap(pressedColor: c.hairline, pressedScale: 0.985, label: habit.title) { Nav.shared.push(.habitDetail(habit.id)) }
        .opacity(day.slot == .rest ? 0.6 : 1)
        .padding(.horizontal, GUTTER)
        .padding(.vertical, 5)
    }
}

private struct LogBlock: View {
    let count: Int
    let target: Int
    let onClick: () -> Void
    @St private var pop: CGFloat = 1

    var body: some View {
        let done = count >= target
        let part = min(1, CGFloat(count) / CGFloat(max(1, target)))
        let text = done ? "DONE" : target > 1 ? "\(count)/\(target)" : "DO IT"
        ZStack(alignment: .leading) {
            Rectangle().fill(c.accent).frame(width: 72 * part)
            Txt(text, Ty.nav.size(17, 20), part >= 0.5 ? c.onAccent : c.ink, maxLines: 1, tabular: true).frame(maxWidth: .infinity)
        }
        .frame(width: 72, height: 44)
        .border(count > 0 ? c.accent : c.inkMuted.opacity(0.5), 1.5)
        .animation(.easeOut(duration: 0.22), value: part)
        .scaleEffect(pop)
        .tap(pressedScale: 0.9, label: done ? "Undo" : "Done", action: onClick)
        .onChange(of: done) { _, d in
            guard d else { return }
            pop = 0.85
            withAnimation(.spring(response: 0.3, dampingFraction: 0.35)) { pop = 1 }
        }
    }
}

private struct AnimatedInt: View, Animatable {
    var value: Double
    let style: TextStyle
    let color: Color

    var animatableData: Double {
        get { value }
        set { value = newValue }
    }

    var body: some View { Txt("\(Int(value))", style, color, maxLines: 1, tabular: true) }
}

struct HabitDetailScreen: View {
    let id: String
    @St private var shownStreak: Double = 0

    var body: some View {
        let today = Ui.shared.today
        let _ = (Live.shared.version(T.habits), Live.shared.version(T.habitLogs))
        if let habit = HabitRepo.get(id), habit.deletedAt == nil {
            content(habit, HabitRepo.logs(id), today)
        } else {
            ScreenHeader(title: "", back: true)
            Spacer()
        }
    }

    @ViewBuilder
    private func content(_ habit: Habit, _ logs: [DayLog], _ today: DateStr) -> some View {
        let s = habit.schedule
        let quit = habit.kind == "quit"
        let streak = HabitMath.currentStreak(s, logs, today)
        let best = HabitMath.bestStreak(s, logs, today)
        let count = HabitMath.countOn(logs, today)
        let done = count >= habit.target
        let scheduled = HabitMath.isScheduled(habit.days, today)
        let inRange = logs.filter { $0.date >= habit.startDate && $0.date <= today }
        let total = quit ? inRange.count : inRange.filter { $0.count >= habit.target }.count
        let rate = quit ? nil : HabitMath.recentRate(s, logs, today)
        let edit = { Nav.shared.openSheet(.habitEditor(id)) }
        let remove = {
            Dialogs.shared.show("Delete this habit?", "\(habit.title) and all its days", [
                DialogAction("Delete", "destructive") {
                    HabitRepo.softDelete(id)
                    Nav.shared.popScreen()
                    Snack.show("Habit deleted") { HabitRepo.restore(id) }
                },
                DialogAction("Cancel", "cancel"),
            ])
        }
        let nudge: String = quit && streak == 0 ? "Day one. You can do this."
            : quit ? "\(streak) \(streak == 1 ? "day" : "days") without it. Keep going."
            : done ? (streak > 1 ? "Nice. That’s \(streak) days in a row." : "Nice. You showed up today.")
            : !scheduled ? "Not planned for today. Doing it anyway still counts."
            : HabitMath.missedLastTime(s, logs, today) ? "Missed last time? That’s fine. Just don’t miss twice."
            : "Small is fine. Just start."
        let button: String = quit ? (count > 0 ? "UNDO SLIP" : "I SLIPPED TODAY")
            : done ? "DONE TODAY"
            : habit.target > 1 ? "DONE ONCE · \(count) OF \(habit.target)"
            : "I DID IT TODAY"
        let filled = !quit && !done

        VStack(spacing: 0) {
            ScreenHeader(title: "", back: true) {
                HeaderButton(ic: .pencil, label: "Edit habit", action: edit)
                HeaderButton(ic: .trash, label: "Delete habit", action: remove)
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    VStack(alignment: .leading, spacing: 0) {
                        Txt((quit ? "Stopping" : "Doing").uppercased(), Ty.label, c.accentText)
                        Txt(habit.title.uppercased(), Ty.display.size(34, 38)).padding(.top, Space.s).tap(label: "Edit habit", action: edit)
                        let cue = habit.cue.flatMap { $0.trimmed().isEmpty ? nil : $0 }
                        Txt([cue, HabitMath.scheduleLine(s, Prefs.shared.weekStart)].compactMap { $0 }.joined(separator: " · "), Ty.secondary, c.inkMuted).padding(.top, Space.xs)
                        HStack(alignment: .bottom, spacing: Space.m) {
                            AnimatedInt(value: shownStreak, style: Ty.display.size(96, 98), color: c.accentText)
                            Txt(HabitMath.streakUnit(s, streak).uppercased(), Ty.nav, c.ink).padding(.bottom, Space.m)
                        }
                        .padding(.top, Space.xxl)
                        Txt(nudge, Ty.secondary, c.inkMuted).padding(.top, Space.xs)
                        Txt(button, Ty.nav, filled ? c.onAccent : quit ? c.ink : c.accentText)
                            .frame(maxWidth: .infinity, minHeight: 56)
                            .background(filled ? c.accent : .clear)
                            .border(filled ? c.accent : c.hairline, 1.5)
                            .animation(.easeOut(duration: 0.2), value: filled)
                            .tap(pressedScale: 0.97, label: button) { logOnce(habit, count, today) }
                            .padding(.top, Space.l)
                    }
                    .padding(.horizontal, GUTTER)

                    let cells: [(String, String)] = [(String(best), quit ? "Longest run" : "Best run"), (String(total), quit ? "Slips" : "Days done")] + (rate.map { [("\($0)%", "Last 30 days")] } ?? [])
                    HStack(spacing: 0) {
                        ForEach(Array(cells.enumerated()), id: \.offset) { i, cell in
                            if i > 0 { Rectangle().fill(c.hairline).frame(width: 1) }
                            VStack(alignment: .leading, spacing: 2) {
                                Txt(cell.0, Ty.display.size(28, 30), maxLines: 1, tabular: true)
                                Txt(cell.1.uppercased(), Ty.label.size(10, 16), c.inkMuted, maxLines: 1)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(Space.m)
                        }
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    .border(c.hairline)
                    .padding(.horizontal, GUTTER)
                    .padding(.top, Space.xxl)

                    VStack(alignment: .leading, spacing: 0) {
                        Txt("YOUR DAYS", Ty.label, c.inkMuted)
                        HabitGrid(today: today, weekStartsOn: Prefs.shared.weekStart, stateOf: { HabitMath.dayState(s, logs, $0, today) }) { date in
                            if date >= habit.startDate { HabitRepo.setCount(id, date, HabitMath.nextCount(s, HabitMath.countOn(logs, date))) }
                        }
                        .padding(.top, Space.s)
                        Txt(quit ? "Tap a day to add or remove a slip." : "Forgot to log a day? Tap it to fill it in.", Ty.caption, c.inkMuted).padding(.top, Space.xs)
                    }
                    .padding(.horizontal, GUTTER)
                    .padding(.top, Space.xxl)
                    Color.clear.frame(height: 140)
                }
            }
            .scrollIndicators(.never)
        }
        .task(id: "\(id)-\(streak)") { withAnimation(.easeInOut(duration: 0.6)) { shownStreak = Double(streak) } }
        .onChange(of: id) { _, _ in shownStreak = 0 }
    }
}

private struct HabitGrid: View {
    let today: DateStr
    let weekStartsOn: Int
    let stateOf: (DateStr) -> DayState
    let onPressDay: (DateStr) -> Void
    @St private var width: CGFloat = 0

    private func pitchFor(_ w: CGFloat) -> (Int, CGFloat) {
        let gridWidth = max(1, w - 16)
        let weeks = min(26, max(1, Int(gridWidth / 20)))
        return (weeks, gridWidth / CGFloat(weeks))
    }

    var body: some View {
        let height = width > 0 ? pitchFor(width).1 * 7 : 0
        Color.clear
            .frame(maxWidth: .infinity)
            .frame(height: height)
            .onGeometryChange(for: CGFloat.self, of: { $0.size.width }) { width = $0 }
            .overlay(alignment: .topLeading) { if width > 0 { grid(width) } }
    }

    private func grid(_ w: CGFloat) -> some View {
        Group {
            let label: CGFloat = 16
            let gridWidth = w - label
            let weeks = min(26, max(1, Int(gridWidth / 20)))
            let pitch = gridWidth / CGFloat(weeks)
            let first = Dates.addDays(Dates.startOfWeek(today, weekStartsOn), -(weeks - 1) * 7)
            let states = (0..<(weeks * 7)).map { stateOf(Dates.addDays(first, $0)) }
            HStack(spacing: 0) {
                ZStack(alignment: .topLeading) {
                    ForEach([0, 3, 6], id: \.self) { row in
                        Txt(Dates.format(Dates.addDays(first, row), "EEEEE"), Ty.micro, c.inkMuted).offset(y: pitch * CGFloat(row) + pitch / 2 - 7)
                    }
                }
                .frame(width: label, height: pitch * 7, alignment: .topLeading)
                Canvas { ctx, _ in
                    let side = pitch * 0.78
                    let inset = (pitch - side) / 2
                    for (i, state) in states.enumerated() {
                        let r = CGRect(x: CGFloat(i / 7) * pitch + inset, y: CGFloat(i % 7) * pitch + inset, width: side, height: side)
                        switch state {
                        case .done, .clean: ctx.fill(Path(r), with: .color(c.accent))
                        case .partial: ctx.fill(Path(r), with: .color(c.accent.opacity(0.45)))
                        case .missed: ctx.fill(Path(r), with: .color(c.inkMuted.opacity(0.28)))
                        case .slip: ctx.stroke(Path(r.insetBy(dx: 0.75, dy: 0.75)), with: .color(c.inkMuted), lineWidth: 1.5)
                        case .open: ctx.stroke(Path(r.insetBy(dx: 0.75, dy: 0.75)), with: .color(c.accent), lineWidth: 1.5)
                        case .off: ctx.fill(Path(r), with: .color(c.inkMuted.opacity(0.1)))
                        case .none: ctx.fill(Path(r), with: .color(c.hairline))
                        }
                    }
                }
                .frame(width: gridWidth, height: pitch * 7)
                .contentShape(Rectangle())
                .onTapGesture { pos in
                    let week = Int(pos.x / pitch), row = Int(pos.y / pitch)
                    guard (0..<weeks).contains(week), (0...6).contains(row) else { return }
                    let date = Dates.addDays(first, week * 7 + row)
                    if date <= today {
                        NSHapticFeedbackManager.defaultPerformer.perform(.generic, performanceTime: .now)
                        onPressDay(date)
                    }
                }
            }
        }
    }
}
