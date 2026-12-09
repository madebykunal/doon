import SwiftUI
#if os(macOS)
typealias PlatformFont = NSFont
#else
import UIKit
typealias PlatformFont = UIFont
#endif

enum Haptic {
    case alignment
    case levelChange
    case generic
}

@MainActor
enum Platform {
    static func italic(_ font: PlatformFont) -> PlatformFont {
        #if os(macOS)
        NSFontManager.shared.convert(font, toHaveTrait: .italicFontMask)
        #else
        font.fontDescriptor.withSymbolicTraits(.traitItalic).map { UIFont(descriptor: $0, size: font.pointSize) } ?? font
        #endif
    }

    static func open(_ url: URL) {
        #if os(macOS)
        Platform.open(url)
        #else
        UIApplication.shared.open(url)
        #endif
    }

    static func feedback(_ kind: Haptic) {
        #if os(macOS)
        let pattern: NSHapticFeedbackManager.FeedbackPattern = switch kind {
        case .alignment: .alignment
        case .levelChange: .levelChange
        case .generic: .generic
        }
        NSHapticFeedbackManager.defaultPerformer.perform(pattern, performanceTime: .now)
        #else
        switch kind {
        case .alignment: UISelectionFeedbackGenerator().selectionChanged()
        case .levelChange: UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        case .generic: UIImpactFeedbackGenerator(style: .light).impactOccurred()
        }
        #endif
    }

    static var isPhone: Bool {
        #if os(iOS)
        true
        #else
        false
        #endif
    }
}

extension View {
    @ViewBuilder
    func onEscape(_ action: @escaping () -> Void) -> some View {
        #if os(macOS)
        onExitCommand(perform: action)
        #else
        self
        #endif
    }
}
