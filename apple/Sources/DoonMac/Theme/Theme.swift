import AppKit
import CoreText
import DoonCore
import SwiftUI

enum Space {
    static let xs: CGFloat = 4
    static let s: CGFloat = 8
    static let m: CGFloat = 12
    static let l: CGFloat = 16
    static let xl: CGFloat = 20
    static let xxl: CGFloat = 24
    static let xxxl: CGFloat = 32
}

let GUTTER: CGFloat = 20
let ROW_MIN_HEIGHT: CGFloat = 52
let HIT_TARGET: CGFloat = 44
let CHECKBOX_SIZE: CGFloat = 20

enum Accents {
    static let presets: [(String, String, String)] = [
        ("lagoon", "Lagoon", "#12A594"), ("cobalt", "Cobalt", "#4C6EF5"), ("sky", "Sky", "#2E9BF0"), ("iris", "Iris", "#7C5CFA"),
        ("rose", "Rose", "#F0487D"), ("coral", "Coral", "#FF6B4A"), ("marigold", "Marigold", "#F5A524"), ("lime", "Lime", "#C5F04A"),
        ("mint", "Mint", "#3CCB8E"), ("ink", "Ink", "#2B2B30"),
    ]
    static let renamed = ["tomato": "coral", "sage": "mint", "plum": "rose", "moss": "lime"]

    @MainActor static func hexValue() -> String {
        let p = Prefs.shared
        if p.accent == "custom" { return p.customColor }
        let id = renamed[p.accent] ?? p.accent
        return presets.first { $0.0 == id }?.2 ?? "#12A594"
    }
}

let highlightIds = ["yellow", "green", "blue", "pink"]
private let highlightBars = ["yellow": "#E3B341", "green": "#6DB585", "blue": "#6C9EE0", "pink": "#E88BB0"]

func hex(_ value: String) -> Color {
    let n = ColorMath.toArgb(value)
    return Color(.sRGB, red: Double((n >> 16) & 255) / 255, green: Double((n >> 8) & 255) / 255, blue: Double(n & 255) / 255)
}

private struct Base {
    let bg, surface, ink, inkMuted: String
    let hairline: Color
}

private let LIGHT = Base(bg: "#FAF8F5", surface: "#FFFFFF", ink: "#17171A", inkMuted: "#6E6C67", hairline: Color(.sRGB, red: 23 / 255, green: 23 / 255, blue: 26 / 255, opacity: 0.11))
private let DARK = Base(bg: "#141416", surface: "#1E1F23", ink: "#F2F1EE", inkMuted: "#9A9894", hairline: Color(.sRGB, white: 1, opacity: 0.11))
private let BLACK = Base(bg: "#000000", surface: "#111113", ink: "#F2F1EE", inkMuted: "#9A9894", hairline: Color(.sRGB, white: 1, opacity: 0.12))

struct DoonColors {
    let kind: String
    let bg, surface, ink, inkMuted, hairline: Color
    let accent, accentTint, accentWash, accentText, onAccent, accentDeep, onAccentDeep: Color
    let danger, dangerText, onDanger: Color
    let bgHex: String
    let accentHex: String
    var dark: Bool { kind != "light" }

    func highlightBar(_ id: String) -> Color { hex(highlightBars[id] ?? "#E3B341") }

    func highlightTint(_ id: String) -> Color {
        hex(ColorMath.mix(bgHex, highlightBars[id] ?? "#E3B341", kind == "light" ? 0.13 : 0.14))
    }

    func accentFor(_ value: String) -> (Color, Color) {
        let base = kind == "dark" ? DARK : kind == "black" ? BLACK : LIGHT
        let a = ColorMath.ensureContrast(ColorMath.ensureContrast(value, base.bg, 3.0), base.surface, 3.0)
        return (hex(a), hex(ColorMath.readableOn(a)))
    }

    static func build(_ kind: String, _ accentHex: String) -> DoonColors {
        let base = kind == "dark" ? DARK : kind == "black" ? BLACK : LIGHT
        let light = kind == "light"
        let accent = ColorMath.ensureContrast(ColorMath.ensureContrast(accentHex, base.bg, 3.0), base.surface, 3.0)
        let danger = "#C62F35"
        let deep = ColorMath.mix(accent, "#000000", 0.3)
        return DoonColors(
            kind: kind, bg: hex(base.bg), surface: hex(base.surface), ink: hex(base.ink), inkMuted: hex(base.inkMuted), hairline: base.hairline,
            accent: hex(accent), accentTint: hex(ColorMath.mix(base.bg, accent, light ? 0.1 : 0.18)), accentWash: hex(ColorMath.mix(base.bg, accent, light ? 0.05 : 0.08)),
            accentText: hex(ColorMath.ensureContrast(ColorMath.ensureContrast(accent, base.bg, 4.5), base.surface, 4.5)),
            onAccent: hex(ColorMath.readableOn(accent)), accentDeep: hex(deep), onAccentDeep: hex(ColorMath.readableOn(deep)),
            danger: hex(danger), dangerText: hex(ColorMath.ensureContrast(ColorMath.ensureContrast(danger, base.bg, 4.5), base.surface, 4.5)),
            onDanger: .white, bgHex: base.bg, accentHex: accent
        )
    }
}

/// The current palette, rebuilt when the theme, accent or system appearance changes.
@MainActor @Observable
final class Theme {
    static let shared = Theme()
    var systemDark = false
    private var cacheKey = ""
    private var cached = DoonColors.build("light", "#12A594")

    var colors: DoonColors {
        let p = Prefs.shared
        let kind = p.themeMode == "system" ? (systemDark ? "dark" : "light") : p.themeMode
        let accent = Accents.hexValue()
        let key = kind + accent
        if key != cacheKey {
            cacheKey = key
            cached = DoonColors.build(kind, accent)
        }
        return cached
    }

    var scheme: ColorScheme { colors.dark ? .dark : .light }
}

@MainActor var c: DoonColors { Theme.shared.colors }

struct TextStyle: Equatable {
    var font: String
    var size: CGFloat
    var lineHeight: CGFloat
    var tracking: CGFloat = 0
    var isHeading = false

    func size(_ s: CGFloat, _ line: CGFloat) -> TextStyle {
        var t = self
        t.size = s
        t.lineHeight = line
        return t
    }

    func tracking(_ v: CGFloat) -> TextStyle {
        var t = self
        t.tracking = v
        return t
    }

    @MainActor var fitted: TextStyle {
        guard isHeading, Prefs.shared.font == "bricolage", font.hasPrefix("Bricolage") else { return self }
        return size(size * 0.92, lineHeight * 0.92)
    }

    var nsFont: NSFont { NSFont(name: font, size: size) ?? .systemFont(ofSize: size) }
}

enum Fonts {
    static let condensed = "BarlowCondensed-Medium"
    static let displaySemi = "BricolageGrotesque-SemiBold"
    static let displayBold = "BricolageGrotesque-Bold"
    static let regular = "Inter-Regular"
    static let medium = "Inter-Medium"
    static let semibold = "Inter-SemiBold"

    /// Registers the bundled fonts for this process.
    static func register() {
        let dir = Bundle.main.resourceURL?.appendingPathComponent("Fonts")
        guard let dir, let files = try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil) else { return }
        for f in files where f.pathExtension == "ttf" {
            CTFontManagerRegisterFontsForURL(f as CFURL, .process, nil)
        }
    }
}

let FONTS = [("condensed", "Doon"), ("bricolage", "Bricolage")]

@MainActor
enum TypeScale {
    static let numeral = TextStyle(font: Fonts.displayBold, size: 56, lineHeight: 60)
    static let title = TextStyle(font: Fonts.displayBold, size: 28, lineHeight: 34)
    static let h2 = TextStyle(font: Fonts.displaySemi, size: 20, lineHeight: 26)
    static let body = TextStyle(font: Fonts.regular, size: 17, lineHeight: 23)
    static let bodyStrong = TextStyle(font: Fonts.semibold, size: 17, lineHeight: 23)
    static let secondary = TextStyle(font: Fonts.regular, size: 15, lineHeight: 20)
    static let secondaryStrong = TextStyle(font: Fonts.medium, size: 15, lineHeight: 20)
    static let caption = TextStyle(font: Fonts.regular, size: 13, lineHeight: 17)
    static let captionStrong = TextStyle(font: Fonts.medium, size: 13, lineHeight: 17)
    static let micro = TextStyle(font: Fonts.medium, size: 11, lineHeight: 14)
    static let heading = TextStyle(font: Fonts.semibold, size: 14, lineHeight: 20, tracking: 0.8)
    static let label = TextStyle(font: Fonts.semibold, size: 12, lineHeight: 16, tracking: 1.2)

    private static func headingFont(_ id: String) -> (String, CGFloat) {
        id == "bricolage" ? (Fonts.displaySemi, -0.2) : (Fonts.condensed, 0.2)
    }

    static func sample(_ id: String) -> TextStyle {
        let (f, t) = headingFont(id)
        return TextStyle(font: f, size: 20, lineHeight: 24, tracking: t, isHeading: true)
    }

    static var display: TextStyle { let (f, t) = headingFont(Prefs.shared.font); return TextStyle(font: f, size: 24, lineHeight: 28, tracking: t, isHeading: true) }
    static var listName: TextStyle { let (f, t) = headingFont(Prefs.shared.font); return TextStyle(font: f, size: 25, lineHeight: 30, tracking: t, isHeading: true) }
    static var nav: TextStyle { sample(Prefs.shared.font) }
}

typealias Ty = TypeScale

/// SwiftUI's `State` property wrapper. Spelled through an alias so the compiler uses the wrapper, not the
/// `State` macro, whose plugin ships only with Xcode.
typealias St<Value> = SwiftUI.State<Value>
