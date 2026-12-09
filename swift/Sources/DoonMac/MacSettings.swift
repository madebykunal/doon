import DoonCore
import SwiftUI

struct DesktopSettings: View {
    @St private var page = "general"

    var body: some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                Txt("SETTINGS", Ty.display.size(34, 38)).padding(.horizontal, GUTTER).padding(.bottom, Space.xl)
                ForEach(SETTINGS_PAGES, id: \.0) { id, label in
                    let on = page == id
                    HStack {
                        Txt(label.uppercased(), Ty.listName.size(24, 28), on ? c.ink : c.inkMuted, maxLines: 1).frame(maxWidth: .infinity, alignment: .leading)
                        if on { Icon(.chevronRight, c.accentText, 18) }
                    }
                    .padding(.horizontal, GUTTER)
                    .frame(minHeight: 52)
                    .tap(pressedColor: c.hairline, label: label) { page = id }
                }
                Spacer()
            }
            .padding(.top, 44)
            .frame(width: 300)
            .frame(maxHeight: .infinity, alignment: .top)
            .overlay(alignment: .trailing) { Rectangle().fill(c.hairline).frame(width: 1) }
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Txt((SETTINGS_PAGES.first { $0.0 == page }?.1 ?? "").uppercased(), Ty.display).padding(.horizontal, GUTTER).padding(.bottom, Space.s)
                    SettingsPage(id: page)
                }
                .padding(.top, 44)
                .padding(.bottom, 120)
                .frame(maxWidth: 640, alignment: .leading)
                .frame(maxWidth: .infinity)
                .id(page)
                .transition(.opacity)
            }
            .scrollIndicators(.never)
            .animation(.easeOut(duration: 0.16), value: page)
        }
    }
}
