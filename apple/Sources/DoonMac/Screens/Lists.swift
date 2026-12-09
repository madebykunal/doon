import DoonCore
import SwiftUI

struct ListsScreen: View {
    var body: some View {
        let live = Live.shared
        let _ = (live.version(T.groups), live.version(T.lists), live.version(T.todos))
        let groups = ListRepo.groups()
        let lists = ListRepo.lists()
        let counts = ListRepo.counts()
        VStack(spacing: 0) {
            ScreenHeader(title: "Lists") {
                HeaderButton(ic: .reorder, label: "Reorder folders", size: 22) { Nav.shared.openSheet(.reorderFolders) }
            }
            ScrollView {
                VStack(spacing: 0) {
                    ForEach(Array(groups.enumerated()), id: \.element.id) { i, group in
                        GroupSection(group: group, lists: lists.filter { $0.groupId == group.id }, counts: counts, band: i % 2 == 0)
                    }
                    Color.clear.frame(height: 120)
                }
            }
            .scrollIndicators(.never)
        }
    }
}

private struct GroupSection: View {
    let group: ListGroup
    let lists: [TodoList]
    let counts: [String: Int]
    let band: Bool
    @St private var collapsed: Bool?

    var body: some View {
        let isCollapsed = collapsed ?? group.collapsed
        let bg = band ? c.surface : c.bg
        VStack(spacing: 0) {
            HStack {
                Txt(group.name.uppercased(), Ty.label, c.inkMuted, maxLines: 1).frame(maxWidth: .infinity, alignment: .leading)
                if isCollapsed && !lists.isEmpty && Prefs.shared.listFolderCounts { CountText(n: lists.count) }
            }
            .frame(minHeight: HIT_TARGET)
            .padding(.horizontal, GUTTER)
            .contentShape(Rectangle())
            .onTapGesture {
                let next = !isCollapsed
                withAnimation(.easeOut(duration: 0.2)) { collapsed = next }
                ListRepo.updateGroup(group.id, ("collapsed", next))
            }
            .onLongPressGesture { Nav.shared.openSheet(.listEditor(listId: nil, groupId: group.id, mode: nil)) }
            .contextMenu { Button("Edit folder") { Nav.shared.openSheet(.listEditor(listId: nil, groupId: group.id, mode: nil)) } }
            if !isCollapsed { ReorderColumn(lists: lists, counts: counts, bg: bg) }
        }
        .padding(.top, Space.l)
        .padding(.bottom, Space.m)
        .background(bg)
    }
}

private struct ReorderColumn: View {
    let lists: [TodoList]
    let counts: [String: Int]
    let bg: Color
    @St private var dragging: String?
    @St private var offset: CGFloat = 0
    private let rowHeight: CGFloat = 60

    var body: some View {
        let from = lists.firstIndex { $0.id == dragging } ?? -1
        let to = from < 0 ? -1 : min(max(0, from + Int((offset / rowHeight).rounded())), lists.count - 1)
        VStack(spacing: 0) {
            ForEach(Array(lists.enumerated()), id: \.element.id) { index, list in
                let isDragged = list.id == dragging
                let shift: CGFloat = from < 0 || isDragged ? 0 : (index > from && index <= to) ? -rowHeight : (index >= to && index < from) ? rowHeight : 0
                ListRow(list: list, count: counts[list.id] ?? 0, bg: bg)
                    .shadow(color: .black.opacity(isDragged ? 0.2 : 0), radius: 8)
                    .offset(y: isDragged ? offset : shift)
                    .zIndex(isDragged ? 1 : 0)
                    .animation(isDragged ? nil : .spring(response: 0.3, dampingFraction: 0.85), value: shift)
                    .gesture(
                        LongPressGesture(minimumDuration: 0.35)
                            .sequenced(before: DragGesture(minimumDistance: 0))
                            .onChanged { v in
                                guard case .second(true, let drag?) = v else { return }
                                dragging = list.id
                                offset = drag.translation.height
                            }
                            .onEnded { _ in
                                let f = lists.firstIndex { $0.id == list.id } ?? -1
                                let t = min(max(0, f + Int((offset / rowHeight).rounded())), lists.count - 1)
                                if f >= 0 && t != f {
                                    let rest = lists.filter { $0.id != list.id }
                                    ListRepo.reorderList(list.id, t > 0 ? rest[t - 1].position : nil, t < rest.count ? rest[t].position : nil)
                                }
                                dragging = nil
                                offset = 0
                            }
                    )
            }
        }
    }
}

private struct ListRow: View {
    let list: TodoList
    let count: Int
    let bg: Color

    var body: some View {
        let selected = Nav.shared.stacks[1].last == .listDetail(list.id)
        HStack(spacing: Space.m) {
            Txt(list.name.uppercased(), Ty.listName, selected ? c.accentText : c.ink, maxLines: 1).frame(maxWidth: .infinity, alignment: .leading)
            if count > 0 && Prefs.shared.listCounts { CountText(n: count) }
        }
        .padding(.horizontal, GUTTER)
        .frame(minHeight: 60)
        .background(bg)
        .tap(label: "\(list.name), \(count) open") { Nav.shared.push(.listDetail(list.id)) }
    }
}

struct ListDetailScreen: View {
    let id: String

    var body: some View {
        let _ = Live.shared.version(T.lists)
        let list = ListRepo.get(id)
        VStack(spacing: 0) {
            ScreenHeader(title: list?.name ?? "", back: true, onTitle: { Nav.shared.openSheet(.listEditor(listId: id, groupId: nil, mode: nil)) })
            ItemList(home: .inList(id), rightLabel: "Today", onSwipeRight: TodoActions.moveToToday)
        }
    }
}

private struct CountText: View {
    let n: Int

    var body: some View {
        if Prefs.shared.listBigCounts {
            Txt("\(n)", Ty.display.size(30, 32), c.accentText, maxLines: 1, tabular: true)
        } else {
            Txt("\(n)", Ty.secondaryStrong, c.inkMuted, tabular: true)
        }
    }
}
