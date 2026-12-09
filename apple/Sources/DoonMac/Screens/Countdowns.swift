import DoonCore
import SwiftUI

private let BUCKETS = ["Next 7 days", "Within a month", "Next 3 months", "Later", "Counting up"]
private let BEATS_PER_MINUTE = 72.0

private func bucketOf(_ item: Countdown, _ today: DateStr) -> String {
    if item.kind == "since" { return "Counting up" }
    let days = CountdownMath.daysUntil(item.dates, today)
    if days <= 7 { return "Next 7 days" }
    if days <= 31 { return "Within a month" }
    if days <= 92 { return "Next 3 months" }
    return "Later"
}

private func waitProgress(_ item: Countdown, _ today: DateStr) -> Double? {
    if item.kind == "since" || CountdownMath.isPast(item.dates, today) { return nil }
    let grid = CountdownMath.dotGrid(item.dates, createdOn: Dates.dateOfMillis(item.createdAt), today: today)
    let span = grid.elapsedDays + grid.remainingDays
    return span <= 0 ? 1 : Double(grid.elapsedDays) / Double(span)
}

@MainActor
private func confirmDelete(_ item: Countdown, leave: Bool) {
    Dialogs.shared.show("Delete this countdown?", item.title, [
        DialogAction("Delete", "destructive") {
            CountdownRepo.softDelete(item.id)
            Reminders.syncCountdown(item.id)
            if leave { Nav.shared.popScreen() }
            Snack.show("Countdown deleted") {
                CountdownRepo.restore(item.id)
                Reminders.syncCountdown(item.id)
            }
        },
        DialogAction("Cancel", "cancel"),
    ])
}

@MainActor
private func showActions(_ item: Countdown) {
    Dialogs.shared.show(item.title, nil, [
        DialogAction("Edit", "primary") { Nav.shared.openSheet(.countdownEditor(item.id)) },
        DialogAction("Delete", "destructive") { confirmDelete(item, leave: false) },
        DialogAction("Cancel", "cancel"),
    ])
}

private func dateText(_ item: Countdown, _ today: DateStr) -> String {
    CountdownMath.dateLine(item.dates, today) + (item.targetTime != nil && item.kind == "until" ? " · \(item.targetTime!)" : "")
}

private func periodBetween(_ from: DateStr, _ to: DateStr) -> (years: Int, months: Int, days: Int) {
    var cal = Calendar(identifier: .gregorian)
    cal.timeZone = TimeZone(identifier: "UTC")!
    let a = Dates.toDate(from), b = Dates.toDate(to)
    let p = cal.dateComponents([.year, .month, .day], from: a, to: b)
    return (p.year ?? 0, p.month ?? 0, p.day ?? 0)
}

struct CountdownsScreen: View {
    @St private var pastOpen = false

    var body: some View {
        let today = Ui.shared.today
        let _ = Live.shared.version(T.countdowns)
        let data = CountdownRepo.all().filter { $0.archivedAt == nil }
        let upcoming = CountdownMath.sort(data.filter { !CountdownMath.isPast($0.dates, today) }, today) { $0.dates }
        let past = Prefs.shared.soonShowPast ? data.filter { CountdownMath.isPast($0.dates, today) }.sorted { $0.targetDate > $1.targetDate } : []
        let next = upcoming.first { $0.kind != "since" } ?? upcoming.first
        let rest = upcoming.filter { $0.id != next?.id }
        let groups = Dictionary(grouping: rest) { bucketOf($0, today) }
        VStack(spacing: 0) {
            ScreenHeader(title: "Soon")
            if upcoming.isEmpty && past.isEmpty {
                EmptyState(title: "Nothing to look forward to yet?", text: "Add a birthday, a trip, or the day you started something.")
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        if let next {
                            GroupLabel(text: "Next up")
                            CountdownRow(item: next, today: today, highlight: true)
                        }
                        ForEach(BUCKETS, id: \.self) { bucket in
                            if let rows = groups[bucket] {
                                GroupLabel(text: bucket)
                                ForEach(rows) { CountdownRow(item: $0, today: today) }
                            }
                        }
                        if !past.isEmpty {
                            HStack {
                                Txt("PAST", Ty.label, c.inkMuted).frame(maxWidth: .infinity, alignment: .leading)
                                Txt(pastOpen ? "HIDE" : "\(past.count)", Ty.label, c.inkMuted)
                            }
                            .padding(.horizontal, GUTTER)
                            .frame(minHeight: 48)
                            .tap(label: "Past, \(past.count)") { withAnimation { pastOpen.toggle() } }
                            .padding(.top, Space.l)
                            if pastOpen { ForEach(past) { CountdownRow(item: $0, today: today) } }
                        }
                        Color.clear.frame(height: 120)
                    }
                }
                .scrollIndicators(.never)
            }
        }
    }
}

private struct GroupLabel: View {
    let text: String

    var body: some View {
        Txt(text.uppercased(), Ty.label, c.inkMuted)
            .padding(.horizontal, GUTTER)
            .padding(.top, Space.xxl)
            .padding(.bottom, Space.xs)
    }
}

private struct CountdownRow: View {
    let item: Countdown
    let today: DateStr
    var highlight = false

    var body: some View {
        let display = CountdownMath.display(item.dates, today)
        let past = CountdownMath.isPast(item.dates, today)
        let number = highlight ? c.onAccent : past ? c.inkMuted : c.accentText
        let ink = highlight ? c.onAccent : past ? c.inkMuted : c.ink
        let sub = highlight ? c.onAccent.opacity(0.8) : c.inkMuted
        let selected = Nav.shared.stacks[2].last == .countdownDetail(item.id)
        let value = display.numeric ? (display.value.count < 2 ? "0" + display.value : display.value) : display.value.replacingOccurrences(of: " 🎉", with: "").uppercased()
        HStack(spacing: Space.l) {
            Txt(value, Ty.display.size(display.numeric ? 34 : 18, 36), number, maxLines: 1, tabular: true)
                .frame(minWidth: 64, alignment: .leading)
            VStack(alignment: .leading, spacing: 2) {
                Txt(CountdownMath.titleWithAge(item.dates, item.title, today), Ty.bodyStrong, ink, maxLines: 1)
                Txt(dateText(item, today), Ty.caption, sub, maxLines: 1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, GUTTER)
        .padding(.vertical, Space.s)
        .frame(minHeight: 64)
        .background(highlight ? c.accent : selected ? c.hairline : .clear)
        .tap(pressedColor: highlight ? c.accentDeep : c.hairline, label: item.title) { Nav.shared.push(.countdownDetail(item.id)) }
        .contextMenu {
            Button("Edit") { Nav.shared.openSheet(.countdownEditor(item.id)) }
            Button("Delete") { confirmDelete(item, leave: false) }
        }
        .onLongPressGesture { showActions(item) }
    }
}

private func whenLabel(_ target: DateStr, _ today: DateStr, _ weekStartsOn: Int) -> String {
    let weekStart = Dates.startOfWeek(today, weekStartsOn)
    let days = Dates.diffDays(today, target)
    if days < 0 { return "Passed" }
    if days == 0 { return "Today" }
    if days == 1 { return "Tomorrow" }
    if target < Dates.addDays(weekStart, 7) { return "This week" }
    if target < Dates.addDays(weekStart, 14) { return "Next week" }
    if Dates.year(target) == Dates.year(today) && Dates.month(target) == Dates.month(today) { return "This month" }
    let p = periodBetween(today, target)
    let months = p.years * 12 + p.months
    return months <= 1 ? "Next month" : "In \(months) months"
}

private func breakdown(_ from: DateStr, _ to: DateStr) -> [(Int, String)] {
    let p = periodBetween(from, to)
    let weeks = p.days / 7, days = p.days % 7
    var cells: [(Int, String)] = []
    if p.years > 0 { cells.append((p.years, p.years == 1 ? "year" : "years")) }
    if p.years > 0 || p.months > 0 { cells.append((p.months, p.months == 1 ? "month" : "months")) }
    if p.years == 0 { cells.append((weeks, weeks == 1 ? "week" : "weeks")) }
    cells.append((days, days == 1 ? "day" : "days"))
    return Array(cells.prefix(3))
}

private struct Measure {
    let label: String
    let value: Double
    let decimals: Bool
}

private func measures(_ value: Int, _ unit: String) -> [Measure] {
    if !unit.hasPrefix("day") { return [Measure(label: unit, value: Double(value), decimals: false)] }
    let tail = unit.firstIndex(of: " ").map { " " + unit[unit.index(after: $0)...] } ?? ""
    return [
        Measure(label: unit, value: Double(value), decimals: false),
        Measure(label: "weeks\(tail)", value: Double(value) / 7, decimals: value % 7 != 0),
        Measure(label: "hours\(tail)", value: Double(value) * 24, decimals: false),
    ]
}

private func formatMeasure(_ v: Double, _ decimals: Bool) -> String {
    let f = NumberFormatter()
    f.numberStyle = .decimal
    f.minimumFractionDigits = decimals ? 1 : 0
    f.maximumFractionDigits = decimals ? 1 : 0
    let s = f.string(from: NSNumber(value: decimals ? v : v.rounded())) ?? "\(v)"
    return !decimals && s.count < 2 ? "0" + s : s
}

private struct CountingText: View, Animatable {
    var value: Double
    let decimals: Bool
    let color: Color

    var animatableData: Double {
        get { value }
        set { value = newValue }
    }

    var body: some View {
        let text = formatMeasure(value, decimals)
        let size: CGFloat = text.count <= 3 ? 112 : text.count <= 5 ? 90 : text.count <= 7 ? 70 : 54
        Txt(text, Ty.display.size(size, size + 2), color, maxLines: 1, tabular: true)
    }
}

struct CountdownDetailScreen: View {
    let id: String
    @St private var unitIndex = 0
    @St private var secret = false
    @St private var counted: Double = 0
    @St private var beat: CGFloat = 1
    @St private var now = Db.now()

    var body: some View {
        let today = Ui.shared.today
        let _ = Live.shared.version(T.countdowns)
        if let item = CountdownRepo.get(id), item.deletedAt == nil {
            content(item, today)
        } else {
            ScreenHeader(title: "", back: true)
            Spacer()
        }
    }

    @ViewBuilder
    private func content(_ item: Countdown, _ today: DateStr) -> some View {
        let since = item.kind == "since"
        let target = since ? item.targetDate : CountdownMath.nextOccurrence(item.dates, today)
        let isToday = !since && target == today
        let display = CountdownMath.display(item.dates, today)
        let cells: [(Int, String)] = {
            if isToday, let time = item.targetTime {
                let (h, m) = parseTime(time)
                let left = max(0, Dates.toMillis(today, hour: h, minute: m) - now)
                let minutes = Int((Double(left) / 60_000).rounded(.up))
                return [(minutes / 60, "hours"), (minutes % 60, "minutes")]
            }
            if since { return item.targetDate <= today ? breakdown(item.targetDate, today) : breakdown(today, item.targetDate) }
            if CountdownMath.isPast(item.dates, today) { return breakdown(target, today) }
            return breakdown(today, target)
        }()
        let options = display.numeric ? measures(Int(display.value) ?? 0, display.unit) : []
        let heartbeats: Measure? = options.count > 1 ? {
            let m = options[0]
            let tail = m.label.firstIndex(of: " ").map { " " + m.label[m.label.index(after: $0)...] } ?? ""
            return Measure(label: "heartbeats\(tail)", value: m.value * 24 * 60 * BEATS_PER_MINUTE, decimals: false)
        }() : nil
        let measure: Measure? = secret && heartbeats != nil ? heartbeats : options.isEmpty ? nil : options[unitIndex % options.count]
        let progress = waitProgress(item, today)
        let edit = { Nav.shared.openSheet(.countdownEditor(id)) }

        VStack(spacing: 0) {
            ScreenHeader(title: "", back: true) {
                HeaderButton(ic: .pencil, label: "Edit countdown", action: edit)
                HeaderButton(ic: .trash, label: "Delete countdown") { confirmDelete(item, leave: true) }
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    VStack(alignment: .leading, spacing: 0) {
                        Txt((since ? "Counting up" : whenLabel(target, today, Prefs.shared.weekStart)).uppercased(), Ty.label, c.accentText)
                        Txt(CountdownMath.titleWithAge(item.dates, item.title, today).uppercased(), Ty.display.size(34, 38))
                            .padding(.top, Space.s)
                            .tap(label: "Edit countdown", action: edit)
                        Txt(dateText(item, today), Ty.secondary, c.inkMuted).padding(.top, Space.xs)

                        if let measure {
                            HStack(alignment: .lastTextBaseline, spacing: Space.m) {
                                CountingText(value: counted, decimals: measure.decimals, color: c.accentText)
                                Txt(measure.label.uppercased(), Ty.nav, c.ink).padding(.bottom, Space.l)
                            }
                            .scaleEffect(beat, anchor: .bottomLeading)
                            .padding(.top, Space.xxl)
                            .contentShape(Rectangle())
                            .onLongPressGesture {
                                NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
                                secret.toggle()
                            }
                            if options.count > 1 {
                                HStack(spacing: Space.xl) {
                                    ForEach(Array(options.enumerated()), id: \.offset) { i, m in
                                        let on = !secret && i == unitIndex % options.count
                                        VStack(alignment: .leading, spacing: 0) {
                                            Txt(String(m.label.split(separator: " ").first ?? "").uppercased(), Ty.nav.size(17, 20), on ? c.ink : c.inkMuted)
                                            Rectangle().fill(c.accentText).frame(width: on ? 18 : 0, height: 2).padding(.top, 3)
                                        }
                                        .padding(.vertical, Space.xs)
                                        .tap(label: m.label) {
                                            unitIndex = i
                                            secret = false
                                        }
                                    }
                                }
                                .padding(.top, Space.m)
                            }
                            if secret {
                                Txt("About \(Int(BEATS_PER_MINUTE)) beats a minute. Hold the number to go back.", Ty.caption, c.inkMuted).padding(.top, Space.s)
                            }
                        } else {
                            Txt(display.value.replacingOccurrences(of: " 🎉", with: "").uppercased(), Ty.display.size(88, 92), c.accentText).padding(.top, Space.xxl)
                        }
                        if cells.filter({ $0.0 > 0 }).count > 1 || (isToday && item.targetTime != nil) {
                            Breakdown(cells: cells).padding(.top, Space.xl)
                        }
                    }
                    .padding(.horizontal, GUTTER)

                    if let progress, case let grid = CountdownMath.dotGrid(item.dates, createdOn: Dates.dateOfMillis(item.createdAt), today: today), grid.total > 1 {
                        VStack(alignment: .leading, spacing: 0) {
                            HStack {
                                Txt("THE WAIT", Ty.label, c.inkMuted).frame(maxWidth: .infinity, alignment: .leading)
                                Txt("\(Int(progress * 100))%", Ty.label, c.inkMuted)
                            }
                            DayGrid(total: grid.total, filled: grid.filled).padding(.top, Space.m)
                            Txt("Each square is a \(grid.unit). \(grid.elapsedDays) \(grid.elapsedDays == 1 ? "day" : "days") waited, \(grid.remainingDays) to go.", Ty.caption, c.inkMuted)
                                .padding(.top, Space.s)
                        }
                        .padding(.horizontal, GUTTER)
                        .padding(.top, Space.xxxl)
                    } else if since && item.targetDate <= today {
                        let day = Int(display.value) ?? 0
                        let step = day < 1000 ? 100 : 1000
                        let milestone = (day / step + 1) * step
                        VStack(alignment: .leading, spacing: 0) {
                            HStack {
                                Txt("NEXT MILESTONE", Ty.label, c.inkMuted).frame(maxWidth: .infinity, alignment: .leading)
                                Txt("DAY \(milestone)", Ty.label, c.inkMuted)
                            }
                            GeometryReader { g in
                                ZStack(alignment: .leading) {
                                    Rectangle().fill(c.accentText.opacity(0.25))
                                    Rectangle().fill(c.accentText).frame(width: g.size.width * CGFloat(day % step) / CGFloat(step))
                                }
                            }
                            .frame(height: 3)
                            .padding(.top, Space.s)
                            Txt("\(milestone - day) days to go", Ty.caption, c.inkMuted).padding(.top, Space.s)
                        }
                        .padding(.horizontal, GUTTER)
                        .padding(.top, Space.xxxl)
                    }

                    VStack(spacing: 0) {
                        InfoRow(label: "Repeats", onClick: edit) {
                            Txt(item.kind == "yearly" ? "Every year" : item.kind == "monthly" ? "Every month" : since ? "Counting up" : "Once", Ty.secondary, c.ink, maxLines: 1)
                        }
                        if !since {
                            InfoRow(label: "Alerts", onClick: edit) {
                                let chosen = CountdownMath.alerts.filter { item.notify.contains($0.0) }
                                if chosen.isEmpty {
                                    Txt("Off", Ty.secondary, c.inkMuted)
                                } else {
                                    Txt(chosen.map(\.1).joined(separator: ", "), Ty.secondary, c.ink, align: .trailing)
                                }
                            }
                        }
                        InfoRow(label: "On the widget", onClick: { CountdownRepo.update(id, ("show_in_widget", !item.showInWidget)) }) {
                            Toggle(value: item.showInWidget)
                        }
                    }
                    .hairlineTop(c.hairline)
                    .padding(.top, Space.xxl)
                    Color.clear.frame(height: 120)
                }
                .padding(.top, 0)
            }
            .scrollIndicators(.never)
        }
        .task(id: "\(measure?.label ?? "")\(measure?.value ?? 0)") {
            guard let measure else { return }
            withAnimation(.easeInOut(duration: 0.7)) { counted = measure.value }
        }
        .task(id: secret) {
            guard secret else { return }
            for _ in 0..<3 {
                withAnimation(.easeOut(duration: 0.11)) { beat = 1.07 }
                try? await Task.sleep(for: .milliseconds(110))
                withAnimation(.easeOut(duration: 0.26)) { beat = 1 }
                try? await Task.sleep(for: .milliseconds(260))
            }
        }
        .task(id: isToday && item.targetTime != nil) {
            guard isToday, item.targetTime != nil else { return }
            while !Task.isCancelled {
                let wait = 60_000 - Db.now() % 60_000
                try? await Task.sleep(for: .milliseconds(Int(wait)))
                now = Db.now()
            }
        }
        .onChange(of: id) { _, _ in
            unitIndex = 0
            secret = false
            counted = 0
        }
    }
}

private struct Breakdown: View {
    let cells: [(Int, String)]
    @St private var shown = false

    var body: some View {
        HStack(spacing: 0) {
            ForEach(Array(cells.enumerated()), id: \.offset) { i, cell in
                if i > 0 { Rectangle().fill(c.hairline).frame(width: 1) }
                VStack(alignment: .leading, spacing: 2) {
                    Txt("\(cell.0)", Ty.display.size(32, 34), cell.0 > 0 ? c.ink : c.inkMuted, maxLines: 1, tabular: true)
                    Txt(cell.1.uppercased(), Ty.label.size(10, 16), c.inkMuted, maxLines: 1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(Space.m)
                .opacity(shown ? 1 : 0)
                .offset(y: shown ? 0 : 10)
                .animation(.easeOut(duration: 0.38).delay(0.09 * Double(i)), value: shown)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .border(c.hairline)
        .onAppear { shown = true }
    }
}

private struct DayGrid: View {
    let total: Int
    let filled: Int
    @St private var done: Double = 0
    @St private var width: CGFloat = 0

    var body: some View {
        let columns = total <= 14 ? 7 : total <= 120 ? 10 : 20
        let rows = (total + columns - 1) / columns
        let gap: CGFloat = columns > 10 ? 3 : 5
        let cell = max(0, (width - gap * CGFloat(columns - 1)) / CGFloat(columns))
        DayGridCanvas(total: total, filled: filled, columns: columns, cell: cell, gap: gap, done: done)
            .frame(maxWidth: .infinity)
            .frame(height: width > 0 ? cell * CGFloat(rows) + gap * CGFloat(rows - 1) : 0)
            .onGeometryChange(for: CGFloat.self, of: { $0.size.width }) { width = $0 }
            .onAppear {
                withAnimation(.easeInOut(duration: min(1.2, 0.3 + Double(filled) * 0.012))) { done = Double(filled) }
            }
    }
}

private struct DayGridCanvas: View, Animatable {
    let total, filled, columns: Int
    let cell, gap: CGFloat
    var done: Double

    var animatableData: Double {
        get { done }
        set { done = newValue }
    }

    var body: some View {
        Canvas { ctx, _ in
            for i in 0..<total {
                let r = CGRect(x: CGFloat(i % columns) * (cell + gap), y: CGFloat(i / columns) * (cell + gap), width: cell, height: cell)
                if i < Int(done) {
                    ctx.fill(Path(r), with: .color(c.accentText))
                } else if i == filled {
                    ctx.stroke(Path(r.insetBy(dx: 0.75, dy: 0.75)), with: .color(c.accentText), lineWidth: 1.5)
                } else {
                    ctx.fill(Path(r), with: .color(c.hairline))
                }
            }
        }
    }
}

private struct InfoRow<Value: View>: View {
    let label: String
    let onClick: () -> Void
    @ViewBuilder let value: () -> Value

    var body: some View {
        HStack(spacing: Space.l) {
            Txt(label.uppercased(), Ty.label, c.inkMuted, maxLines: 1)
            value().frame(maxWidth: .infinity, alignment: .trailing)
        }
        .padding(.horizontal, GUTTER)
        .padding(.vertical, Space.m)
        .frame(minHeight: 60)
        .hairlineBottom(c.hairline)
        .tap(pressedColor: c.hairline, label: label, action: onClick)
    }
}
