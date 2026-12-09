import DoonCore
import SwiftUI

struct PhoneSettings: View {
    var body: some View {
        VStack(spacing: 0) {
            ScreenHeader(title: "Settings", back: true, backIcon: .x)
            ScrollView {
                VStack(spacing: 0) {
                    ForEach(SETTINGS_PAGES, id: \.0) { id, label in
                        HStack {
                            Txt(label.uppercased(), Ty.listName, c.ink, maxLines: 1).frame(maxWidth: .infinity, alignment: .leading)
                            Icon(.chevronRight, c.inkMuted, 20)
                        }
                        .padding(.horizontal, GUTTER)
                        .frame(minHeight: 56)
                        .tap(pressedColor: c.hairline, label: label) { Nav.shared.push(.settingsPage(id)) }
                    }
                }
                .padding(.bottom, 64)
            }
            .scrollIndicators(.never)
        }
        .background(c.bg)
    }
}

struct PhoneSettingsPage: View {
    let id: String

    var body: some View {
        VStack(spacing: 0) {
            ScreenHeader(title: SETTINGS_PAGES.first { $0.0 == id }?.1 ?? "", back: true)
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    SettingsPage(id: id)
                }
                .padding(.bottom, 96)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollIndicators(.never)
        }
        .background(c.bg)
    }
}
