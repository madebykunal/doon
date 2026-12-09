import AppKit
import DoonCore
import SwiftUI

let TEXT_INSET: CGFloat = GUTTER + 35

/// The row being dragged, shared with the week strip so a row can be dropped on a day.
@MainActor @Observable
final class RowDrag {
    static let shared = RowDrag()
    var draggingId: String?
    var ghostText = ""
    var ghostOrigin = CGPoint.zero
    var ghostSize = CGSize.zero
    var dropDay: DateStr?
    @ObservationIgnored var dayFrames: [DateStr: CGRect] = [:]

    func hitDay(_ p: CGPoint) -> DateStr? { dayFrames.first { $0.value.contains(p) }?.key }
}

@MainActor
func openDetails(_ id: String) {
    Editor.shared.commitAll()
    Nav.shared.openSheet(.todoDetails(id))
}

@MainActor
func inlineAttributed(_ source: String, _ style: TextStyle, _ ink: Color) -> AttributedString {
    let s = style.fitted
    func walk(_ nodes: [InlineNode], bold: Bool, italic: Bool, strike: Bool) -> AttributedString {
        var out = AttributedString()
        for node in nodes {
            switch node {
            case .text(let t):
                var a = AttributedString(t)
                var f = NSFont(name: bold ? Fonts.semibold : s.font, size: s.size) ?? .systemFont(ofSize: s.size)
                if italic { f = NSFontManager.shared.convert(f, toHaveTrait: .italicFontMask) }
                a.font = italic ? Font(f).italic() : Font(f)
                if strike { a.strikethroughStyle = .single }
                out += a
            case .code(let t):
                var a = AttributedString(t)
                a.font = .system(size: 15, design: .monospaced)
                a.backgroundColor = c.hairline
                out += a
            case .link(let label, let url):
                var a = AttributedString(label)
                a.font = Font(s.nsFont)
                a.foregroundColor = c.accentText
                a.underlineStyle = .single
                if Markdown.isSafeUrl(url), let u = URL(string: url) { a.link = u }
                out += a
            case .styled(let st, let children):
                out += walk(children, bold: bold || st == .bold, italic: italic || st == .italic, strike: strike || st == .strike)
            }
        }
        return out
    }
    var a = walk(Markdown.parseInline(source), bold: false, italic: false, strike: false)
    a.foregroundColor = a.foregroundColor ?? ink
    return a
}

struct InlineText: View {
    let source: String
    var style: TextStyle = Ty.body
    var color: Color? = nil
    var strike = false

    var body: some View {
        let s = style.fitted
        var text = inlineAttributed(source, s, color ?? c.ink)
        let _ = { if strike { text.strikethroughStyle = Text.LineStyle(pattern: .solid, color: c.inkMuted) } }()
        let natural = s.nsFont.ascender - s.nsFont.descender + s.nsFont.leading
        Text(text)
            .foregroundStyle(color ?? c.ink)
            .tracking(s.tracking)
            .lineSpacing(max(0, s.lineHeight - natural))
            .fixedSize(horizontal: false, vertical: true)
            .environment(\.openURL, OpenURLAction { url in
                guard Markdown.isSafeUrl(url.absoluteString) else { return .discarded }
                NSWorkspace.shared.open(url)
                return .handled
            })
    }
}

struct TodoRow: View {
    let todo: Todo
    let rightLabel: String
    let onSwipeRight: (String) -> Void

    var body: some View {
        let highlight = todo.highlight
        let background = highlight.map { c.highlightTint($0) } ?? c.bg
        SwipeRow(id: todo.id, enabled: RowDrag.shared.draggingId == nil, rightLabel: rightLabel, onSwipeRight: onSwipeRight, asksBeforeDelete: todo.seriesId != nil, background: background) {
            HStack(alignment: .top, spacing: 0) {
                Checkbox(checked: todo.completed) { TodoActions.toggle(todo.id) }
                    .padding(.top, 8)
                let desc = Prefs.shared.todoNote == "text" ? todo.description : nil
                VStack(alignment: .leading, spacing: 0) {
                    InlineText(source: todo.text, style: Ty.body.size(17, 24), color: todo.completed ? c.inkMuted : c.ink, strike: todo.completed)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.leading, 2)
                        .padding(.top, 18)
                        .padding(.bottom, desc != nil ? 2 : 18)
                        .contentShape(Rectangle())
                        .onTapGesture { openDetails(todo.id) }
                        .animation(.easeOut(duration: 0.24), value: todo.completed)
                    if let desc {
                        Txt(desc, Ty.caption, c.inkMuted, maxLines: 2)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.leading, 2)
                            .padding(.bottom, Space.m)
                            .contentShape(Rectangle())
                            .onTapGesture { openDetails(todo.id) }
                    }
                }
                HStack(spacing: 4) {
                    if todo.rolloverCount >= 3 { Txt("↻\(todo.rolloverCount)", Ty.micro, c.inkMuted) }
                    if let remindAt = todo.remindAt {
                        Icon(.bell, c.inkMuted, 13)
                        Txt(Dates.formatMillis(remindAt, "HH:mm"), Ty.micro, c.inkMuted, tabular: true)
                    }
                    if todo.seriesId != nil { Icon(.repeat, c.inkMuted, 13) }
                }
                .padding(.leading, Space.s)
                .padding(.top, 23)
                if Prefs.shared.todoNote == "icon" && todo.description != nil {
                    Icon(.textLines, c.inkMuted, 18)
                        .frame(width: HIT_TARGET, height: HIT_TARGET)
                        .tap(pressedScale: 0.85, label: "Open note") { openDetails(todo.id) }
                        .padding(.top, 8)
                        .offset(x: 10)
                }
            }
            .padding(.leading, GUTTER - 11)
            .padding(.trailing, GUTTER)
            .frame(minHeight: 60, alignment: .top)
            .overlay(alignment: .leading) {
                if let highlight { Rectangle().fill(c.highlightBar(highlight)).frame(width: 3) }
            }
            .hairlineBottom(c.hairline, start: TEXT_INSET)
        }
    }
}

struct SwipeRow<Content: View>: View {
    let id: String
    let enabled: Bool
    let rightLabel: String
    let onSwipeRight: (String) -> Void
    let asksBeforeDelete: Bool
    let background: Color
    @ViewBuilder let content: () -> Content
    @St private var offset: CGFloat = 0
    @St private var collapsed = false
    @St private var armed = false
    private let threshold: CGFloat = 96
    private let band: CGFloat = 80

    private func shaped(_ d: CGFloat) -> CGFloat {
        let distance = abs(d)
        if distance <= threshold { return d }
        let over = distance - threshold
        return (d < 0 ? -1 : 1) * (threshold + band * (1 - 1 / (over / band + 1)))
    }

    var body: some View {
        ZStack {
            if offset != 0 {
                let right = offset > 0
                let ink = right ? c.onAccent : c.onDanger
                let reveal = min(1, abs(offset) / threshold)
                HStack(spacing: 6) {
                    Icon(right ? .arrowRight : .trash, ink, 18)
                    Txt((right ? rightLabel : "Delete").uppercased(), Ty.nav.size(18, 22), ink, maxLines: 1)
                }
                .opacity(reveal)
                .scaleEffect(armed ? 1.08 : 1)
                .offset(x: (right ? -1 : 1) * (1 - reveal) * 24)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: right ? .leading : .trailing)
                .padding(.horizontal, GUTTER)
                .background(right ? c.accent : c.danger)
            }
            content()
                .background(background)
                .offset(x: offset)
        }
        .frame(maxHeight: collapsed ? 0 : nil)
        .clipped()
        .simultaneousGesture(
            DragGesture(minimumDistance: 12)
                .onChanged { v in
                    guard enabled, abs(v.translation.width) > abs(v.translation.height) || offset != 0 else { return }
                    let past = abs(v.translation.width) >= threshold
                    if past != armed {
                        armed = past
                        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                    }
                    offset = shaped(v.translation.width)
                }
                .onEnded { v in
                    guard enabled, offset != 0 else { return }
                    let d = v.translation.width
                    armed = false
                    let right = d > 0
                    let velocity = v.predictedEndTranslation.width - d
                    let flung = abs(velocity) > 200 && (velocity > 0) == right && abs(d) > threshold / 3
                    if abs(d) < threshold && !flung {
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) { offset = 0 }
                    } else if !right && asksBeforeDelete {
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) { offset = 0 }
                        TodoActions.delete(id)
                    } else {
                        withAnimation(.easeIn(duration: 0.2)) { offset = right ? 1600 : -1600 }
                        withAnimation(.easeInOut(duration: 0.22).delay(0.09)) { collapsed = true }
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.32) {
                            if right { onSwipeRight(id) } else { TodoActions.delete(id) }
                            offset = 0
                            collapsed = false
                        }
                    }
                }
        )
    }
}

private struct RowFrameKey: PreferenceKey {
    static let defaultValue: [String: CGRect] = [:]
    static func reduce(value: inout [String: CGRect], nextValue: () -> [String: CGRect]) { value.merge(nextValue()) { $1 } }
}

/// The to-dos of one day or list: tap below to add, long-press and drag to reorder or drop on a day.
struct ItemList: View {
    let home: Home
    let rightLabel: String
    let onSwipeRight: (String) -> Void
    var header: AnyView? = nil
    @St private var dragOrder: [Todo]?
    @St private var frames: [String: CGRect] = [:]
    @St private var dragKey: String?
    @St private var grabOffset: CGFloat = 0

    var body: some View {
        let _ = Live.shared.version(T.todos)
        let display = TodoRepo.items(home)
        let shown = dragOrder ?? display
        GeometryReader { geo in
            ScrollView {
                VStack(spacing: 0) {
                    if let header { header }
                    ForEach(shown) { todo in
                        TodoRow(todo: todo, rightLabel: rightLabel, onSwipeRight: onSwipeRight)
                            .opacity(dragKey == todo.id ? 0 : 1)
                            .background(GeometryReader { g in Color.clear.preference(key: RowFrameKey.self, value: [todo.id: g.frame(in: .global)]) })
                            .gesture(reorderGesture(todo, display))
                            .transition(.opacity)
                    }
                    let fillers = max(0, Int(ceil(geo.size.height / 60)) - shown.count)
                    ForEach(0..<fillers, id: \.self) { _ in
                        Color.clear.frame(height: 60).hairlineBottom(c.hairline, start: TEXT_INSET)
                    }
                    Color.clear.frame(height: fillers > 0 ? 0 : 120)
                }
                .animation(.spring(response: 0.3, dampingFraction: 0.85), value: shown.map(\.id))
                .frame(minHeight: geo.size.height, alignment: .top)
                .background(
                    Color.clear.contentShape(Rectangle()).onTapGesture {
                        if Editor.shared.composer != nil { Editor.shared.commitAll() } else { Editor.shared.openComposer(home, .bottom) }
                    }
                )
            }
            .scrollIndicators(.never)
            .onPreferenceChange(RowFrameKey.self) { frames = $0 }
        }
    }

    private func reorderGesture(_ todo: Todo, _ latest: [Todo]) -> some Gesture {
        LongPressGesture(minimumDuration: 0.35)
            .sequenced(before: DragGesture(minimumDistance: 0, coordinateSpace: .global))
            .onChanged { value in
                guard case .second(true, let drag?) = value, let frame = frames[todo.id] else { return }
                let drag_ = RowDrag.shared
                if dragKey == nil {
                    dragOrder = latest
                    dragKey = todo.id
                    grabOffset = drag.startLocation.y - frame.minY
                    drag_.ghostText = Markdown.plainText(todo.text)
                    drag_.ghostSize = frame.size
                    drag_.draggingId = todo.id
                }
                drag_.ghostOrigin = CGPoint(x: frame.minX + drag.translation.width, y: drag.location.y - grabOffset)
                if case .day = home { drag_.dropDay = drag_.hitDay(drag.location) } else { drag_.dropDay = nil }
                guard drag_.dropDay == nil, var order = dragOrder else { return }
                let middle = drag.location.y - grabOffset + frame.height / 2
                guard let target = order.first(where: { $0.id != todo.id && (frames[$0.id].map { middle >= $0.minY && middle <= $0.maxY } ?? false) }),
                      let from = order.firstIndex(where: { $0.id == todo.id }),
                      let to = order.firstIndex(where: { $0.id == target.id }) else { return }
                order.insert(order.remove(at: from), at: to)
                dragOrder = order
            }
            .onEnded { _ in finishDrag() }
    }

    private func finishDrag() {
        let d = RowDrag.shared
        let key = dragKey
        let order = dragOrder
        let day = d.dropDay
        dragKey = nil
        d.draggingId = nil
        d.dropDay = nil
        dragOrder = nil
        guard let key else { return }
        if let day, case .day(let date) = home, day != date {
            TodoActions.moveTo(key, .day(day))
            return
        }
        let latest = TodoRepo.items(home)
        guard let order, order.map(\.id) != latest.map(\.id), let to = order.firstIndex(where: { $0.id == key }) else { return }
        let others = order.filter { $0.id != key }
        let before = to > 0 ? others[to - 1] : nil
        let stored = latest.filter { $0.id != key }
        let beforeAt = before.flatMap { b in stored.firstIndex { $0.id == b.id } } ?? -1
        let beforeKey = beforeAt >= 0 ? stored[beforeAt].position : nil
        let afterKey = beforeAt + 1 < stored.count ? stored[beforeAt + 1].position : nil
        TodoRepo.reorder(key, beforeKey, afterKey)
    }
}

struct DragGhost: View {
    var body: some View {
        let d = RowDrag.shared
        if d.draggingId != nil {
            GeometryReader { geo in
                let origin = geo.frame(in: .global).origin
                HStack(spacing: 0) {
                    Rectangle().strokeBorder(c.inkMuted, lineWidth: 1.75).frame(width: CHECKBOX_SIZE, height: CHECKBOX_SIZE).padding(.trailing, 13)
                    Txt(d.ghostText, Ty.body, maxLines: 2)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, GUTTER)
                .frame(width: d.ghostSize.width, height: d.ghostSize.height)
                .background(c.surface)
                .shadow(color: .black.opacity(0.25), radius: 10, y: 4)
                .scaleEffect(1.02)
                .offset(x: d.ghostOrigin.x - origin.x, y: d.ghostOrigin.y - origin.y)
            }
            .allowsHitTesting(false)
        }
    }
}

// MARK: Quick add

struct QuickAdd: View {
    var body: some View {
        let open = Editor.shared.composer
        ZStack(alignment: .bottom) {
            if open != nil {
                Color.black.opacity(0.45)
                    .contentShape(Rectangle())
                    .onTapGesture { Editor.shared.closeComposer(save: true) }
                    .transition(.opacity)
            }
            if let open {
                QuickAddPanel(state: open)
                    .id(open.home)
                    .frame(maxWidth: 640)
                    .transition(.move(edge: .bottom))
            }
        }
        .animation(.easeOut(duration: 0.18), value: open)
    }
}

private struct QuickAddPanel: View {
    let state: ComposerState
    @St private var value = ""
    @St private var note = ""
    @St private var ignoreRepeat = false
    @St private var picking = false
    @FocusState private var focused: Bool

    private var smart: SmartResult? {
        if ignoreRepeat || value.trimmed().isEmpty { return nil }
        let r = SmartInput.parse(value, today: Ui.shared.today)
        return r.found ? r : nil
    }

    private func change(_ next: String) {
        Editor.shared.draftText = next
        if next.isEmpty {
            ignoreRepeat = false
            Editor.shared.keepWords = false
        }
    }

    private func submit() {
        let text = value.trimmed()
        if text.isEmpty {
            Editor.shared.closeComposer(save: false)
            return
        }
        let created = TodoActions.addFromInput(text, state.home, state.where_, keepWords: ignoreRepeat, note: note)
        value = ""
        change("")
        note = ""
        Editor.shared.draftDescription = ""
        if state.where_ != .bottom, let created { Editor.shared.composer = ComposerState(home: state.home, where_: .after(created.id)) }
        focused = true
    }

    private var place: String {
        switch state.home {
        case .day(let d): dayLabel(d)
        case .inList(let id): ListRepo.get(id)?.name ?? "List"
        }
    }

    var body: some View {
        let s = Ty.h2.fitted
        VStack(alignment: .leading, spacing: 0) {
            ZStack(alignment: .topLeading) {
                if value.isEmpty { Txt("e.g. Call mum on fri at 6pm", s, c.inkMuted).allowsHitTesting(false) }
                TextField("", text: $value, axis: .vertical)
                    .textFieldStyle(.plain)
                    .font(Font(s.nsFont))
                    .foregroundStyle(c.ink)
                    .tint(c.accent)
                    .focused($focused)
                    .onSubmit(submit)
                    .onChange(of: value) { _, next in
                        if next.contains("\n") {
                            value = next.replacingOccurrences(of: "\n", with: "")
                            submit()
                        } else {
                            change(next)
                        }
                    }
            }
            .padding(.horizontal, GUTTER)
            ZStack(alignment: .topLeading) {
                if note.isEmpty { Txt("Description", Ty.secondary, c.inkMuted).allowsHitTesting(false) }
                TextField("", text: $note, axis: .vertical)
                    .textFieldStyle(.plain)
                    .font(Font(Ty.secondary.nsFont))
                    .foregroundStyle(c.ink)
                    .tint(c.accent)
                    .onChange(of: note) { _, v in
                        if v.count > 2000 { note = String(v.prefix(2000)) }
                        Editor.shared.draftDescription = note
                    }
            }
            .padding(.horizontal, GUTTER)
            .padding(.top, Space.s)
            if picking, case .day(let d) = state.home {
                DatePicker(value: d) { picked in
                    Editor.shared.composer = ComposerState(home: .day(picked), where_: .bottom)
                    picking = false
                }
                .padding(.top, Space.s)
            }
            HStack(spacing: Space.s) {
                ScrollView(.horizontal) {
                    HStack(spacing: Space.s) {
                        let keep = {
                            ignoreRepeat = true
                            Editor.shared.keepWords = true
                        }
                        if let date = smart?.date {
                            ChipButton(ic: .calendar, label: dayLabel(date), detected: true, description: "Keep my words as typed", onClick: keep)
                        } else if case .day = state.home {
                            ChipButton(ic: .calendar, label: place, detected: false, description: "Change day") { picking.toggle() }
                        } else {
                            ChipButton(ic: .calendar, label: place, detected: false, description: "Change day", onClick: nil)
                        }
                        if let time = smart?.time { ChipButton(ic: .bell, label: time, detected: true, description: "Keep my words as typed", onClick: keep) }
                        if let rule = smart?.rule {
                            let text = Recurrence.describe(rule)
                            let short = text.hasPrefix("Repeats ") ? String(text.dropFirst(8)) : text
                            ChipButton(ic: .repeat, label: short.capitalizedFirst(), detected: true, description: "Keep my words as typed", onClick: keep)
                        }
                    }
                }
                .scrollIndicators(.never)
                let blank = value.trimmed().isEmpty
                Icon(.arrowRight, blank ? c.inkMuted : c.onAccent, 18, stroke: 2.25)
                    .frame(width: 40, height: 40)
                    .background(blank ? c.hairline : c.accent)
                    .tap(label: "Add", action: submit)
            }
            .padding(.leading, GUTTER)
            .padding(.trailing, Space.m)
            .padding(.top, Space.m)
        }
        .padding(.top, Space.l)
        .padding(.bottom, Space.m)
        .background(c.surface)
        .contentShape(Rectangle())
        .onTapGesture {}
        .onAppear {
            value = ""
            note = ""
            DispatchQueue.main.async { focused = true }
        }
        .onExitCommand { Editor.shared.closeComposer(save: true) }
    }
}

@MainActor
func dayLabel(_ date: DateStr) -> String {
    let today = Ui.shared.today
    if date == today { return "Today" }
    if date == Dates.addDays(today, 1) { return "Tomorrow" }
    return Dates.format(date, "EEE d MMM")
}

private struct ChipButton: View {
    let ic: Ic
    let label: String
    let detected: Bool
    let description: String
    let onClick: (() -> Void)?

    var body: some View {
        HStack(spacing: 6) {
            Icon(ic, detected ? c.accentText : c.inkMuted, 16)
            Txt(label, Ty.secondaryStrong, detected ? c.accentText : c.ink, maxLines: 1)
        }
        .padding(.horizontal, Space.m)
        .frame(height: 40)
        .background(detected ? c.accentTint : c.hairline)
        .tap(label: description, enabled: onClick != nil) { onClick?() }
    }
}
