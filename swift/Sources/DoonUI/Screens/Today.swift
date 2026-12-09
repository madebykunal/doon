import DoonCore
import SwiftUI

private let STRIP_CELLS: CGFloat = 5
private let STRIP_RANGE = 4000

@MainActor
private func markerShape() -> AnyShape { Prefs.shared.stripShape == "square" ? AnyShape(Rectangle()) : AnyShape(Circle()) }

struct TodayScreen: View {
    @St private var direction = 0
    @St private var shown = Ui.shared.selectedDate

    var body: some View {
        let ui = Ui.shared
        let prefs = Prefs.shared
        ZStack(alignment: .bottom) {
            VStack(spacing: 0) {
                DayHeader(date: ui.selectedDate)
                if prefs.weekStripHidden {
                    if ui.stripOpen { WeekStripBar().transition(.move(edge: .top).combined(with: .opacity)) }
                } else if prefs.weekStripTop {
                    WeekStripBar()
                }
                ZStack {
                    ItemList(home: .day(shown), rightLabel: "Tomorrow", onSwipeRight: TodoActions.moveToTomorrow)
                        .id(shown)
                        .transition(.asymmetric(
                            insertion: .offset(x: CGFloat(direction) * 60).combined(with: .opacity),
                            removal: .offset(x: CGFloat(-direction) * 60).combined(with: .opacity)
                        ))
                }
                .clipped()
            }
            .animation(.easeOut(duration: 0.26), value: ui.stripOpen)
            TodayPill()
        }
        .onAppear { SeriesRepo.materialize(shown, shown) }
        .onChange(of: ui.selectedDate) { old, new in
            SeriesRepo.materialize(new, new)
            direction = new > old ? 1 : -1
            withAnimation(.easeOut(duration: 0.22)) { shown = new }
        }
    }
}

private struct DayHeader: View {
    let date: DateStr

    private func openMenu() {
        Dialogs.shared.show(Dates.format(date, "EEEE, d MMMM"), nil, [
            DialogAction("Complete all") { TodoActions.completeAll(date) },
            DialogAction("Move unfinished to…") { Nav.shared.openSheet(.moveTo(id: nil, fromDate: date)) },
            DialogAction("Cancel", "cancel"),
        ])
    }

    var body: some View {
        let prefs = Prefs.shared
        let mode = prefs.dayLine % 3
        let year = Dates.year(date)
        let yearDays = Dates.isLeapYear(year) ? 366 : 365
        let dayOfYear = Dates.diffDays(Dates.makeDate(year, 1, 1), date) + 1
        let line: String = switch mode {
        case 1: "Day \(dayOfYear) of \(yearDays)"
        case 2: { let left = yearDays - dayOfYear; return "\(left) \(left == 1 ? "day" : "days") left in \(year)" }()
        default: Dates.format(date, "EEEE, d MMMM")
        }
        HStack(spacing: 0) {
            if prefs.weekStripHidden { StripToggle() }
            ZStack(alignment: .leading) {
                Txt(line.uppercased(), Ty.display, maxLines: 1)
                    .id(line)
                    .transition(.asymmetric(insertion: .move(edge: .bottom).combined(with: .opacity), removal: .move(edge: .top).combined(with: .opacity)))
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .clipped()
            .contentShape(Rectangle())
            .onTapGesture { withAnimation(.easeOut(duration: 0.24)) { prefs.setDayLine((mode + 1) % 3) } }
            .onLongPressGesture(perform: openMenu)
            .contextMenu {
                Button("Complete all") { TodoActions.completeAll(date) }
                Button("Move unfinished to…") { Nav.shared.openSheet(.moveTo(id: nil, fromDate: date)) }
            }
            if Platform.isPhone { HeaderButton(ic: .settings, label: "Settings", size: 22) { openSettings() } }
        }
        .frame(height: 72)
        .padding(.leading, GUTTER)
        .padding(.trailing, GUTTER - 10)
        .overlay { ClearedBanner() }
    }
}

private struct DayFrameKey: PreferenceKey {
    static let defaultValue: [DateStr: CGRect] = [:]
    static func reduce(value: inout [DateStr: CGRect], nextValue: () -> [DateStr: CGRect]) { value.merge(nextValue()) { $1 } }
}

struct WeekStripBar: View {
    @St private var base = Dates.dayNumber(Ui.shared.today)
    @St private var position: Int?
    @St private var dragged: CGFloat = 0

    private func dateOf(_ i: Int) -> DateStr { Dates.fromDayNumber(base + i) }
    private func indexOf(_ d: DateStr) -> Int { Dates.dayNumber(d) - base }

    var body: some View {
        let ui = Ui.shared
        let drag = RowDrag.shared
        VStack(spacing: 0) {
            GeometryReader { geo in
                let cell = geo.size.width / STRIP_CELLS
                ScrollView(.horizontal) {
                    LazyHStack(spacing: 0) {
                        ForEach(-STRIP_RANGE..<STRIP_RANGE, id: \.self) { i in
                            let date = dateOf(i)
                            DayCell(date: date, isSelected: date == ui.selectedDate, isToday: date == ui.today, isDrop: date == drag.dropDay)
                                .frame(width: cell, height: 80)
                                .background(GeometryReader { g in Color.clear.preference(key: DayFrameKey.self, value: [date: g.frame(in: .global)]) })
                        }
                    }
                    .scrollTargetLayout()
                }
                .scrollIndicators(.never)
                .scrollTargetBehavior(.viewAligned)
                .scrollPosition(id: $position, anchor: .leading)
                .onPreferenceChange(DayFrameKey.self) { RowDrag.shared.dayFrames = $0 }
            }
            .frame(height: 80)
            if ui.calendarOpen {
                StripCalendar(selected: ui.selectedDate, today: ui.today)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .background(c.accent)
        .clipped()
        .animation(.easeOut(duration: 0.2), value: ui.calendarOpen)
        .gesture(
            DragGesture(minimumDistance: 16).onEnded { v in
                guard abs(v.translation.height) > abs(v.translation.width) else { return }
                let d = v.translation.height
                let topish = Prefs.shared.weekStripTop || Prefs.shared.weekStripHidden
                let opening = topish ? d > 24 : d < -24
                let closing = topish ? d < -24 : d > 24
                if opening && !ui.calendarOpen {
                    Editor.shared.commitAll()
                    ui.calendarOpen = true
                } else if closing && ui.calendarOpen {
                    ui.calendarOpen = false
                }
            }
        )
        .onAppear {
            position = indexOf(ui.selectedDate) - 2
            materialize()
        }
        .onChange(of: ui.selectedDate) { _, d in withAnimation(.easeOut(duration: 0.25)) { position = indexOf(d) - 2 } }
        .onChange(of: ui.recenter) { _, _ in withAnimation(.easeOut(duration: 0.25)) { position = indexOf(ui.selectedDate) - 2 } }
        .onChange(of: position) { _, _ in materialize() }
    }

    private func materialize() {
        let first = dateOf(position ?? 0)
        SeriesRepo.materialize(Dates.addDays(first, -2), Dates.addDays(first, 7))
    }
}

private struct DayCell: View {
    let date: DateStr
    let isSelected: Bool
    let isToday: Bool
    let isDrop: Bool

    var body: some View {
        let ink = c.onAccent
        ZStack {
            if isSelected { markerShape().fill(ink.opacity(0.18)).frame(width: 54, height: 54) }
            if isDrop { markerShape().stroke(ink, lineWidth: 2).frame(width: 54, height: 54) }
            VStack(spacing: 0) {
                Txt(Dates.format(date, "dd/MM"), TextStyle(font: Fonts.semibold, size: 10, lineHeight: 14), ink, tabular: true)
                Txt(Dates.format(date, "EEE").uppercased(), Ty.nav.size(20, 23), ink)
            }
            if isToday && !isSelected {
                markerShape().fill(ink).frame(width: 4, height: 4).frame(maxHeight: .infinity, alignment: .bottom).padding(.bottom, 8)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .tap(label: Dates.format(date, "EEEE d MMMM")) { Ui.shared.selectedDate = date }
    }
}

private struct StripCalendar: View {
    let selected: DateStr
    let today: DateStr
    @St private var shown: DateStr

    init(selected: DateStr, today: DateStr) {
        self.selected = selected
        self.today = today
        _shown = State(initialValue: Dates.makeDate(Dates.year(selected), Dates.month(selected), 1))
    }

    var body: some View {
        let ink = c.onAccent
        let cells = Dates.monthGrid(Dates.year(shown), Dates.month(shown), Prefs.shared.weekStart)
        let month = Dates.month(shown)
        let rows = (0..<6).map { Array(cells[($0 * 7)..<($0 * 7 + 7)]) }.filter { $0.contains { Dates.month($0) == month } }
        let strong = TextStyle(font: Fonts.semibold, size: 15, lineHeight: 20)
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Txt(Dates.format(shown, "MMMM yyyy"), strong, ink)
                Spacer()
                Icon(.chevronLeft, ink, 18).frame(width: 36, height: 28).tap(label: "Previous month") { shown = Dates.addMonths(shown, -1) }
                Icon(.chevronRight, ink, 18).frame(width: 36, height: 28).tap(label: "Next month") { shown = Dates.addMonths(shown, 1) }
            }
            .padding(.leading, Space.s)
            .padding(.bottom, Space.l)
            HStack(spacing: 0) {
                ForEach(Dates.weekDays(cells[0]), id: \.self) { d in
                    Txt(Dates.format(d, "EEEEE"), Ty.caption, ink.opacity(0.85)).frame(maxWidth: .infinity).frame(height: 28)
                }
            }
            ForEach(rows, id: \.self) { row in
                HStack(spacing: 0) {
                    ForEach(row, id: \.self) { date in
                        ZStack {
                            if Dates.month(date) == month {
                                let isSelected = date == selected
                                ZStack {
                                    markerShape().fill(isSelected ? ink : .clear)
                                    Txt(pad2(Dates.day(date)), strong, isSelected ? c.accent : ink, tabular: true)
                                    if date == today && !isSelected {
                                        markerShape().fill(ink).frame(width: 4, height: 4).frame(maxHeight: .infinity, alignment: .bottom).padding(.bottom, 3)
                                    }
                                }
                                .frame(width: 38, height: 38)
                                .tap(label: Dates.format(date, "EEEE d MMMM")) {
                                    Ui.shared.selectedDate = date
                                    Ui.shared.calendarOpen = false
                                }
                            }
                        }
                        .frame(maxWidth: .infinity).frame(height: 46)
                    }
                }
            }
        }
        .padding(.horizontal, Space.s)
        .padding(.top, Space.s)
        .padding(.bottom, Space.l)
        .onAppear { SeriesRepo.materialize(shown, Dates.addDays(shown, 41)) }
        .onChange(of: shown) { _, s in SeriesRepo.materialize(s, Dates.addDays(s, 41)) }
        .gesture(DragGesture(minimumDistance: 20).onEnded { v in
            if abs(v.translation.width) > 40 && abs(v.translation.width) > abs(v.translation.height) {
                shown = Dates.addMonths(shown, v.translation.width < 0 ? 1 : -1)
            }
        })
    }
}

private struct TodayPill: View {
    var body: some View {
        let ui = Ui.shared
        let away = ui.selectedDate != ui.today && !ui.calendarOpen && Editor.shared.composer == nil
        ZStack {
            if away {
                Txt("TODAY", Ty.nav.size(17, 20), c.accentText)
                    .padding(.horizontal, Space.l)
                    .padding(.vertical, Space.s)
                    .background(c.surface)
                    .border(c.hairline)
                    .shadow(color: .black.opacity(0.15), radius: 3, y: 1)
                    .tap(pressedAlpha: 0.7, label: "Jump to today") { ui.selectedDate = ui.today }
                    .transition(.opacity)
            }
        }
        .padding(.bottom, Space.xl + 10)
        .animation(.easeOut(duration: 0.11), value: away)
    }
}

private struct StripToggle: View {
    var body: some View {
        let ui = Ui.shared
        let ink = ui.stripOpen ? c.accentText : c.ink
        VStack(spacing: 0) {
            Icon(.strip, ink, 22, stroke: 1.8)
            Icon(.chevronDown, ink, 12, stroke: 2.6).rotationEffect(.degrees(ui.stripOpen ? 180 : 0)).offset(y: -4)
        }
        .frame(width: HIT_TARGET, height: HIT_TARGET)
        .tap(pressedScale: 0.85, label: ui.stripOpen ? "Hide the week strip" : "Show the week strip") {
            ui.stripOpen.toggle()
            if !ui.stripOpen { ui.calendarOpen = false }
        }
        .offset(x: -14)
        .animation(.spring(response: 0.3, dampingFraction: 0.6), value: ui.stripOpen)
    }
}

private struct ClearedBanner: View {
    @St private var seen = Ui.shared.cleared
    @St private var enter: CGFloat = 0
    @St private var leave: CGFloat = 0

    var body: some View {
        let cleared = Ui.shared.cleared
        GeometryReader { geo in
            if enter > 0 {
                HStack {
                    Txt("DAY CLEARED", Ty.display, c.onAccent, maxLines: 1).offset(x: (1 - enter) * -24)
                    Spacer()
                    Txt("NOTHING LEFT", Ty.label, c.onAccent.opacity(0.8), maxLines: 1)
                }
                .padding(.horizontal, GUTTER)
                .frame(width: geo.size.width, height: geo.size.height)
                .background(c.accent)
                .mask(alignment: .leading) {
                    Rectangle().frame(width: geo.size.width * max(0, enter - leave)).offset(x: geo.size.width * leave)
                }
            }
        }
        .allowsHitTesting(false)
        .onChange(of: cleared) { _, v in
            guard v != seen else { return }
            seen = v
            leave = 0
            enter = 0.001
            Platform.feedback(.levelChange)
            withAnimation(.easeOut(duration: 0.32)) { enter = 1 }
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.72) {
                withAnimation(.easeInOut(duration: 0.3)) { leave = 1 }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.32) { enter = 0 }
            }
        }
    }
}
