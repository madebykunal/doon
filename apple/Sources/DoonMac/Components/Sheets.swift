import DoonCore
import SwiftUI

private struct SheetCloseKey: EnvironmentKey {
    static let defaultValue: @MainActor () -> Void = {}
}

private struct SheetHeightKey: EnvironmentKey {
    static let defaultValue: CGFloat = 800
}

extension EnvironmentValues {
    var sheetClose: @MainActor () -> Void {
        get { self[SheetCloseKey.self] }
        set { self[SheetCloseKey.self] = newValue }
    }

    var sheetHeight: CGFloat {
        get { self[SheetHeightKey.self] }
        set { self[SheetHeightKey.self] = newValue }
    }
}

/// Shows every open bottom sheet, each over a scrim, sliding up from the bottom.
struct SheetHost<Content: View>: View {
    @ViewBuilder let content: (SheetEntry) -> Content

    var body: some View {
        GeometryReader { geo in
            ZStack {
                ForEach(Nav.shared.sheets) { entry in
                    SheetLayer(entry: entry, height: geo.size.height) { content(entry) }
                }
            }
        }
    }
}

private struct SheetLayer<Content: View>: View {
    let entry: SheetEntry
    let height: CGFloat
    @ViewBuilder let content: () -> Content
    @St private var shown = false

    var body: some View {
        let close: @MainActor () -> Void = {
            let nav = Nav.shared
            if let i = nav.sheets.firstIndex(where: { $0.id == entry.id }) { nav.sheets[i].closing = true }
        }
        ZStack(alignment: .bottom) {
            Color.black.opacity(shown ? 0.32 : 0)
                .contentShape(Rectangle())
                .onTapGesture { close() }
            content()
                .environment(\.sheetClose, close)
                .environment(\.sheetHeight, height)
                .offset(y: shown ? 0 : height)
        }
        .onAppear { withAnimation(.timingCurve(0.4, 0, 0.2, 1, duration: 0.3)) { shown = true } }
        .onChange(of: entry.closing) { _, closing in
            guard closing else { return }
            withAnimation(.timingCurve(0.4, 0, 1, 1, duration: 0.2)) { shown = false }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.21) { Nav.shared.removeSheet(entry.id) }
        }
    }
}

struct SheetAction {
    let label: String
    let enabled: Bool
    let run: () -> Void
}

struct SheetFrame<Content: View>: View {
    let title: String
    var tall = false
    var expandable = false
    var action: SheetAction? = nil
    @ViewBuilder let content: () -> Content
    @Environment(\.sheetClose) private var close
    @Environment(\.sheetHeight) private var screen
    @St private var fraction: CGFloat?
    @St private var drag: CGFloat = 0
    @St private var dragStart: CGFloat?

    var body: some View {
        let half: CGFloat = 0.55
        let f = fraction ?? (expandable ? half : 1)
        VStack(spacing: 0) {
            VStack(spacing: 0) {
                Rectangle().fill(c.inkMuted.opacity(0.35)).frame(width: 36, height: 4).padding(.top, Space.s)
                HStack(spacing: 0) {
                    Txt("Cancel", Ty.secondary, c.inkMuted)
                        .frame(minWidth: 64, minHeight: HIT_TARGET, alignment: .leading)
                        .tap(label: "Cancel", action: close)
                    Txt(title.uppercased(), Ty.nav, maxLines: 1, align: .center).frame(maxWidth: .infinity)
                    Group {
                        if let action {
                            Txt(action.label, Ty.secondaryStrong, action.enabled ? c.accentText : c.inkMuted)
                                .tap(label: action.label, enabled: action.enabled, action: action.run)
                        }
                    }
                    .frame(minWidth: 64, minHeight: HIT_TARGET, alignment: .trailing)
                }
                .frame(minHeight: 52)
                .padding(.horizontal, GUTTER)
            }
            .contentShape(Rectangle())
            .gesture(
                DragGesture()
                    .onChanged { v in
                        let d = v.translation.height
                        let start = dragStart ?? f
                        dragStart = start
                        if expandable && drag == 0 && (d < 0 || start > half) {
                            fraction = min(1, max(half, start - d / screen))
                        } else {
                            drag = max(0, d)
                        }
                    }
                    .onEnded { v in
                        let velocity = v.predictedEndTranslation.height - v.translation.height
                        dragStart = nil
                        if drag > 120 || (velocity > 300 && f <= half + 0.01) {
                            close()
                        } else if expandable && drag == 0 {
                            let full = velocity < -200 || (velocity < 200 && f > (half + 1) / 2)
                            withAnimation(.easeOut(duration: 0.2)) { fraction = full ? 1 : half }
                        }
                        withAnimation(.easeOut(duration: 0.16)) { drag = 0 }
                    }
            )
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    content()
                    Color.clear.frame(height: Space.xxl)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollIndicators(.never)
            .frame(maxHeight: tall || expandable ? .infinity : nil)
            .fixedSize(horizontal: false, vertical: !(tall || expandable))
        }
        .frame(maxWidth: 640)
        .frame(height: expandable ? screen * f : tall ? min(screen * 0.95, 760) : nil)
        .frame(maxHeight: tall || expandable ? nil : min(720, screen * 0.95))
        .background(c.surface)
        .offset(y: drag)
        .contentShape(Rectangle())
        .onTapGesture {}
        .onExitCommand(perform: close)
    }
}

// MARK: Date picker

private let YEARS_PER_PAGE = 12
private let CELL_HEIGHT: CGFloat = 44
private let WEEKDAY_HEIGHT: CGFloat = 24

struct DatePicker: View {
    let value: DateStr?
    var openDates: Set<String> = []
    var showToday = false
    let onChange: (DateStr) -> Void
    @St private var shown: DateStr = ""
    @St private var direction = 0
    @St private var choosingYear = false
    @St private var yearPage = 0

    init(value: DateStr?, openDates: Set<String> = [], showToday: Bool = false, onChange: @escaping (DateStr) -> Void) {
        self.value = value
        self.openDates = openDates
        self.showToday = showToday
        self.onChange = onChange
        let start = value ?? Ui.shared.today
        let first = Dates.makeDate(Dates.year(start), Dates.month(start), 1)
        _shown = State(initialValue: first)
        _yearPage = State(initialValue: Dates.year(first) / YEARS_PER_PAGE)
    }

    private func shift(_ by: Int) {
        direction = by > 0 ? 1 : -1
        withAnimation(.easeOut(duration: 0.13)) { shown = Dates.addMonths(shown, by) }
    }

    var body: some View {
        let today = Ui.shared.today
        VStack(alignment: .leading, spacing: Space.xs) {
            HStack(spacing: 0) {
                let pageStart = yearPage * YEARS_PER_PAGE
                HStack(spacing: Space.xs) {
                    Txt(choosingYear ? "\(pageStart) – \(pageStart + YEARS_PER_PAGE - 1)" : Dates.format(shown, "MMMM yyyy"), Ty.h2)
                    Icon(.chevronDown, c.inkMuted, 16)
                }
                .padding(.horizontal, Space.s)
                .frame(minHeight: HIT_TARGET)
                .tap(label: "Choose a year") {
                    yearPage = Dates.year(shown) / YEARS_PER_PAGE
                    choosingYear.toggle()
                }
                Spacer()
                if showToday && value != today {
                    Txt("Today", Ty.secondaryStrong, c.accentText)
                        .padding(.horizontal, Space.s)
                        .tap(label: "Jump to today") { onChange(today) }
                        .padding(.trailing, Space.xs)
                }
                NavButton(ic: .chevronLeft, label: choosingYear ? "Earlier years" : "Previous month") { if choosingYear { yearPage -= 1 } else { shift(-1) } }
                NavButton(ic: .chevronRight, label: choosingYear ? "Later years" : "Next month") { if choosingYear { yearPage += 1 } else { shift(1) } }
            }
            if choosingYear {
                let pageStart = yearPage * YEARS_PER_PAGE
                VStack(spacing: 0) {
                    ForEach(0..<3, id: \.self) { r in
                        HStack(spacing: 0) {
                            ForEach(0..<4, id: \.self) { col in
                                let year = pageStart + r * 4 + col
                                let selected = year == Dates.year(shown)
                                Txt("\(year)", Ty.secondaryStrong, selected ? c.onAccent : c.ink, tabular: true)
                                    .padding(.horizontal, Space.m)
                                    .padding(.vertical, Space.s)
                                    .background(selected ? c.accent : .clear)
                                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                                    .tap {
                                        choosingYear = false
                                        direction = 0
                                        shown = Dates.makeDate(year, Dates.month(shown), 1)
                                    }
                            }
                        }
                    }
                }
                .frame(height: WEEKDAY_HEIGHT + CELL_HEIGHT * 5)
            } else {
                MonthGrid(year: Dates.year(shown), month: Dates.month(shown), selected: value, today: today, weekStartsOn: Prefs.shared.weekStart, openDates: openDates, onPick: onChange)
                    .id(shown)
                    .transition(.asymmetric(insertion: .offset(x: CGFloat(direction) * 30).combined(with: .opacity), removal: .opacity))
                    .gesture(DragGesture(minimumDistance: 20).onEnded { v in
                        if abs(v.translation.width) > 32 && abs(v.translation.width) > abs(v.translation.height) { shift(v.translation.width < 0 ? 1 : -1) }
                    })
            }
        }
        .padding(.horizontal, GUTTER - Space.s)
    }
}

private struct NavButton: View {
    let ic: Ic
    let label: String
    let action: () -> Void

    var body: some View {
        Icon(ic, c.inkMuted, 20)
            .frame(width: HIT_TARGET - 4, height: HIT_TARGET)
            .tap(pressedAlpha: 0.5, label: label, action: action)
    }
}

struct MonthGrid: View {
    let year: Int
    let month: Int
    let selected: DateStr?
    let today: DateStr
    let weekStartsOn: Int
    let openDates: Set<String>
    let onPick: (DateStr) -> Void

    var body: some View {
        let cells = Dates.monthGrid(year, month, weekStartsOn)
        let rows = (0..<6).map { Array(cells[($0 * 7)..<($0 * 7 + 7)]) }.filter { $0.contains { Dates.month($0) == month } }
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                ForEach(Dates.weekDays(cells[0]), id: \.self) { d in
                    Txt(Dates.format(d, "EEEEE"), Ty.micro, c.inkMuted).frame(maxWidth: .infinity).frame(height: WEEKDAY_HEIGHT)
                }
            }
            ForEach(rows, id: \.self) { row in
                HStack(spacing: 0) {
                    ForEach(row, id: \.self) { date in
                        if Dates.month(date) != month {
                            Color.clear.frame(maxWidth: .infinity).frame(height: CELL_HEIGHT)
                        } else {
                            let isSelected = date == selected
                            let isToday = date == today
                            VStack(spacing: 2) {
                                Txt("\(Dates.day(date))", isSelected || isToday ? Ty.secondaryStrong : Ty.secondary, isSelected ? c.onAccent : isToday ? c.accentText : c.ink, tabular: true)
                                    .frame(width: 36, height: 36)
                                    .background(isSelected ? c.accent : isToday ? c.accentTint : .clear)
                                Rectangle().fill(c.inkMuted).frame(width: 4, height: 4).opacity(openDates.contains(date) ? 0.7 : 0)
                            }
                            .frame(maxWidth: .infinity, alignment: .top)
                            .frame(height: CELL_HEIGHT, alignment: .top)
                            .tap { onPick(date) }
                        }
                    }
                }
            }
        }
    }
}

// MARK: Time picker

private let DIAL: CGFloat = 248
private let KNOB: CGFloat = 40
private let OUTER: CGFloat = 0.82
private let INNER: CGFloat = 0.56

private func hourSlot(_ hour: Int) -> (Int, Bool) {
    switch hour {
    case 0: (0, false)
    case 12: (0, true)
    case 1...11: (hour, true)
    default: (hour - 12, false)
    }
}

private func hourAt(_ slot: Int, _ outer: Bool) -> Int { outer ? (slot == 0 ? 12 : slot) : (slot == 0 ? 0 : slot + 12) }

struct TimePicker: View {
    let value: String
    let onChange: (String) -> Void
    @St private var minutes = false
    @St private var unwrapped: Double = 0

    var body: some View {
        let (hour, minute) = parseTime(value)
        let angle = minutes ? Double(minute) * 6 : Double(hourSlot(hour).0 % 12) * 30
        let radius = minutes ? OUTER : hourSlot(hour).1 ? OUTER : INNER
        let seg = Ty.numeral.size(44, 52)
        VStack(spacing: 0) {
            HStack(spacing: Space.xs) {
                Segment(text: pad2(hour), selected: !minutes, label: "Hour \(pad2(hour))", style: seg) { minutes = false }
                Txt(":", seg, c.inkMuted)
                Segment(text: pad2(minute), selected: minutes, label: "Minute \(pad2(minute))", style: seg) { minutes = true }
            }
            ZStack {
                DialHand(angle: unwrapped, radius: radius, showDot: minutes && minute % 5 != 0)
                if minutes {
                    Ring(labels: (0..<12).map { pad2($0 * 5) }, ratio: OUTER, selected: minute % 5 == 0 ? minute / 5 : -1, style: Ty.secondaryStrong)
                } else {
                    let (slot, outer) = hourSlot(hour)
                    Ring(labels: (0..<12).map { $0 == 0 ? "12" : "\($0)" }, ratio: OUTER, selected: outer ? slot : -1, style: Ty.secondaryStrong)
                    Ring(labels: (0..<12).map { $0 == 0 ? "00" : "\($0 + 12)" }, ratio: INNER, selected: !outer ? slot : -1, style: Ty.caption)
                }
            }
            .frame(width: DIAL, height: DIAL)
            .contentShape(Circle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { v in pick(v.location, hour, minute) }
                    .onEnded { _ in if !minutes { minutes = true } }
            )
            .padding(.top, Space.m)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, Space.s)
        .onAppear { unwrapped = angle }
        .onChange(of: angle) { _, a in
            let delta = ((a - unwrapped).truncatingRemainder(dividingBy: 360) + 540).truncatingRemainder(dividingBy: 360) - 180
            withAnimation(.easeOut(duration: 0.12)) { unwrapped += delta }
        }
    }

    private func pick(_ p: CGPoint, _ h: Int, _ m: Int) {
        let dx = p.x - DIAL / 2, dy = p.y - DIAL / 2
        let deg = (atan2(dx, -dy) * 180 / .pi + 360).truncatingRemainder(dividingBy: 360)
        if minutes {
            let next = Int((deg / 6).rounded()) % 60
            if next != m { onChange("\(pad2(h)):\(pad2(next))") }
        } else {
            let outer = sqrt(dx * dx + dy * dy) > DIAL / 2 * (OUTER + INNER) / 2
            let next = hourAt(Int((deg / 30).rounded()) % 12, outer)
            if next != h { onChange("\(pad2(next)):\(pad2(m))") }
        }
    }
}

private struct DialHand: View, Animatable {
    var angle: Double
    let radius: CGFloat
    let showDot: Bool

    var animatableData: Double {
        get { angle }
        set { angle = newValue }
    }

    var body: some View {
        Canvas { ctx, size in
            let center = CGPoint(x: size.width / 2, y: size.height / 2)
            ctx.fill(Path(ellipseIn: CGRect(origin: .zero, size: size)), with: .color(c.hairline))
            let rad = angle * .pi / 180
            let r = size.width / 2 * radius
            let tip = CGPoint(x: center.x + sin(rad) * r, y: center.y - cos(rad) * r)
            var line = Path()
            line.move(to: center)
            line.addLine(to: tip)
            ctx.stroke(line, with: .color(c.accent), lineWidth: 2)
            ctx.fill(Path(ellipseIn: CGRect(x: center.x - 4, y: center.y - 4, width: 8, height: 8)), with: .color(c.accent))
            ctx.fill(Path(ellipseIn: CGRect(x: tip.x - KNOB / 2, y: tip.y - KNOB / 2, width: KNOB, height: KNOB)), with: .color(c.accent))
            if showDot { ctx.fill(Path(ellipseIn: CGRect(x: tip.x - 3, y: tip.y - 3, width: 6, height: 6)), with: .color(c.onAccent)) }
        }
    }
}

private struct Segment: View {
    let text: String
    let selected: Bool
    let label: String
    let style: TextStyle
    let action: () -> Void

    var body: some View {
        Txt(text, style, selected ? c.accentText : c.ink, tabular: true)
            .padding(.horizontal, Space.m)
            .padding(.vertical, Space.xs)
            .background(selected ? c.accentTint : c.hairline)
            .tap(label: label, action: action)
    }
}

private struct Ring: View {
    let labels: [String]
    let ratio: CGFloat
    let selected: Int
    let style: TextStyle

    var body: some View {
        ZStack {
            ForEach(Array(labels.enumerated()), id: \.offset) { i, label in
                let a = Double(i) * .pi / 6
                let r = DIAL / 2 * ratio
                Txt(label, style, i == selected ? c.onAccent : ratio < OUTER ? c.inkMuted : c.ink, tabular: true)
                    .frame(width: KNOB, height: KNOB)
                    .position(x: DIAL / 2 + sin(a) * r, y: DIAL / 2 - cos(a) * r)
            }
        }
        .frame(width: DIAL, height: DIAL)
        .allowsHitTesting(false)
    }
}
