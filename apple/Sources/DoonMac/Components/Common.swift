import AppKit
import DoonCore
import SwiftUI

/// Text in a Doon type style: fixed font, line height and tracking, tail-truncated.
struct Txt: View {
    let text: String
    var style: TextStyle?
    var color: Color? = nil
    var maxLines: Int? = nil
    var align: TextAlignment = .leading
    var tabular = false

    init(_ text: String, _ style: TextStyle? = nil, _ color: Color? = nil, maxLines: Int? = nil, align: TextAlignment = .leading, tabular: Bool = false) {
        self.text = text
        self.style = style
        self.color = color
        self.maxLines = maxLines
        self.align = align
        self.tabular = tabular
    }

    var body: some View {
        let s = (style ?? Ty.body).fitted
        let f = s.nsFont
        let natural = f.ascender - f.descender + f.leading
        Text(text)
            .font(tabular ? Font(f).monospacedDigit() : Font(f))
            .tracking(s.tracking)
            .lineSpacing(max(0, s.lineHeight - natural))
            .padding(.vertical, max(0, (s.lineHeight - natural) / 2))
            .foregroundStyle(color ?? c.ink)
            .lineLimit(maxLines)
            .truncationMode(.tail)
            .multilineTextAlignment(align)
    }
}

// MARK: Icons

enum Ic: CaseIterable {
    case arrowRight, bell, check, chevronDown, chevronUp, chevronLeft, chevronRight, folderPlus, heading, pencil, plus, minus, strip, menu, reorder, grip, calendar, `repeat`, search, settings, trash, x, textLines

    var d: [String] {
        switch self {
        case .arrowRight: ["M5 12h14", "m12 5 7 7-7 7"]
        case .bell: ["M10.268 21a2 2 0 0 0 3.464 0", "M3.262 15.326A1 1 0 0 0 4 17h16a1 1 0 0 0 .74-1.673C19.41 13.956 18 12.499 18 8A6 6 0 0 0 6 8c0 4.499-1.411 5.956-2.738 7.326"]
        case .check: ["M20 6 9 17l-5-5"]
        case .chevronDown: ["m6 9 6 6 6-6"]
        case .chevronUp: ["m18 15-6-6-6 6"]
        case .chevronLeft: ["m15 18-6-6 6-6"]
        case .chevronRight: ["m9 18 6-6-6-6"]
        case .folderPlus: ["M12 10v6", "M9 13h6", "M20 20a2 2 0 0 0 2-2V8a2 2 0 0 0-2-2h-7.9a2 2 0 0 1-1.69-.9L9.6 3.9A2 2 0 0 0 7.93 3H4a2 2 0 0 0-2 2v13a2 2 0 0 0 2 2Z"]
        case .heading: ["M4 12h8", "M4 18V6", "M12 18V6", "m17 12 3-2v8"]
        case .pencil: ["M4 20v-4L15 5l4 4L8 20z", "M12 8l4 4", "M13 20h7"]
        case .plus: ["M5 12h14", "M12 5v14"]
        case .minus: ["M5 12h14"]
        case .strip: ["M3 5h18v9H3z", "M9 5v9", "M15 5v9"]
        case .menu: ["M4 7h16", "M4 12h16", "M4 17h16"]
        case .reorder: ["m3 8 4-4 4 4", "M7 4v16", "m21 16-4 4-4-4", "M17 20V4"]
        case .grip: ["M5 9h14", "M5 15h14"]
        case .calendar: ["M8 2v4", "M16 2v4", "M3 10h18", "M5 4h14a2 2 0 0 1 2 2v14a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2V6a2 2 0 0 1 2-2z"]
        case .repeat: ["m17 2 4 4-4 4", "M3 11v-1a4 4 0 0 1 4-4h14", "m7 22-4-4 4-4", "M21 13v1a4 4 0 0 1-4 4H3"]
        case .search: ["M3 11a8 8 0 1 0 16 0a8 8 0 1 0-16 0", "m21 21-4.34-4.34"]
        case .settings: [
            "M12.22 2h-.44a2 2 0 0 0-2 2v.18a2 2 0 0 1-1 1.73l-.43.25a2 2 0 0 1-2 0l-.15-.08a2 2 0 0 0-2.73.73l-.22.38a2 2 0 0 0 .73 2.73l.15.1a2 2 0 0 1 1 1.72v.51a2 2 0 0 1-1 1.74l-.15.09a2 2 0 0 0-.73 2.73l.22.38a2 2 0 0 0 2.73.73l.15-.08a2 2 0 0 1 2 0l.43.25a2 2 0 0 1 1 1.73V20a2 2 0 0 0 2 2h.44a2 2 0 0 0 2-2v-.18a2 2 0 0 1 1-1.73l.43-.25a2 2 0 0 1 2 0l.15.08a2 2 0 0 0 2.73-.73l.22-.39a2 2 0 0 0-.73-2.73l-.15-.08a2 2 0 0 1-1-1.74v-.5a2 2 0 0 1 1-1.74l.15-.09a2 2 0 0 0 .73-2.73l-.22-.38a2 2 0 0 0-2.73-.73l-.15.08a2 2 0 0 1-2 0l-.43-.25a2 2 0 0 1-1-1.73V4a2 2 0 0 0-2-2z",
            "M9 12a3 3 0 1 0 6 0a3 3 0 1 0-6 0",
        ]
        case .trash: ["M3 6h18", "M19 6v14c0 1-1 2-2 2H7c-1 0-2-1-2-2V6", "M8 6V4c0-1 1-2 2-2h4c1 0 2 1 2 2v2"]
        case .x: ["M18 6 6 18", "m6 6 12 12"]
        case .textLines: ["M21 6H3", "M15 12H3", "M17 18H3"]
        }
    }

    @MainActor private static var cache: [Ic: Path] = [:]

    @MainActor var path: Path {
        if let p = Ic.cache[self] { return p }
        var p = Path()
        for s in d { p.addPath(SvgPath.parse(s)) }
        Ic.cache[self] = p
        return p
    }
}

struct Icon: View {
    let ic: Ic
    var color: Color
    var size: CGFloat = 20
    var stroke: CGFloat = 2

    init(_ ic: Ic, _ color: Color, _ size: CGFloat = 20, stroke: CGFloat = 2) {
        self.ic = ic
        self.color = color
        self.size = size
        self.stroke = stroke
    }

    var body: some View {
        let sharp = ic == .pencil || ic == .strip
        let scale = size / 24
        ic.path
            .applying(CGAffineTransform(scaleX: scale, y: scale))
            .stroke(color, style: StrokeStyle(lineWidth: stroke * scale, lineCap: sharp ? .butt : .round, lineJoin: sharp ? .miter : .round))
            .frame(width: size, height: size)
    }
}

/// A small SVG path-data parser (M, L, H, V, C, S, A, Z and their relative forms).
enum SvgPath {
    static func parse(_ d: String) -> Path {
        var tokens: [String] = []
        var cur = ""
        let chars = Array(d)
        var i = 0
        func flush() { if !cur.isEmpty { tokens.append(cur); cur = "" } }
        while i < chars.count {
            let ch = chars[i]
            if ch.isLetter && ch != "e" {
                flush()
                tokens.append(String(ch))
            } else if ch == "," || ch == " " {
                flush()
            } else if ch == "-" && !cur.isEmpty && cur.last != "e" {
                flush()
                cur.append(ch)
            } else if ch == "." && cur.contains(".") {
                flush()
                cur = "."
            } else {
                cur.append(ch)
            }
            i += 1
        }
        flush()

        var p = Path()
        var pos = CGPoint.zero
        var start = CGPoint.zero
        var lastCtrl: CGPoint?
        var cmd: Character = "M"
        var k = 0
        func num() -> CGFloat {
            defer { k += 1 }
            return k < tokens.count ? CGFloat(Double(tokens[k]) ?? 0) : 0
        }
        func flag() -> Bool {
            let t = k < tokens.count ? tokens[k] : "0"
            if t.count > 1, t.first == "0" || t.first == "1" {
                tokens[k] = String(t.dropFirst())
                return t.first == "1"
            }
            k += 1
            return t == "1"
        }
        while k < tokens.count {
            if let ch = tokens[k].first, tokens[k].count == 1, ch.isLetter {
                cmd = ch
                k += 1
                if ch == "Z" || ch == "z" {
                    p.closeSubpath()
                    pos = start
                    lastCtrl = nil
                    continue
                }
            }
            let rel = cmd.isLowercase
            let base = rel ? pos : .zero
            switch cmd.uppercased() {
            case "M":
                pos = CGPoint(x: base.x + num(), y: base.y + num())
                p.move(to: pos)
                start = pos
                cmd = rel ? "l" : "L"
                lastCtrl = nil
            case "L":
                pos = CGPoint(x: base.x + num(), y: base.y + num())
                p.addLine(to: pos)
                lastCtrl = nil
            case "H":
                pos = CGPoint(x: (rel ? pos.x : 0) + num(), y: pos.y)
                p.addLine(to: pos)
                lastCtrl = nil
            case "V":
                pos = CGPoint(x: pos.x, y: (rel ? pos.y : 0) + num())
                p.addLine(to: pos)
                lastCtrl = nil
            case "C":
                let c1 = CGPoint(x: base.x + num(), y: base.y + num())
                let c2 = CGPoint(x: base.x + num(), y: base.y + num())
                let e = CGPoint(x: base.x + num(), y: base.y + num())
                p.addCurve(to: e, control1: c1, control2: c2)
                lastCtrl = c2
                pos = e
            case "S":
                let c1 = lastCtrl.map { CGPoint(x: 2 * pos.x - $0.x, y: 2 * pos.y - $0.y) } ?? pos
                let c2 = CGPoint(x: base.x + num(), y: base.y + num())
                let e = CGPoint(x: base.x + num(), y: base.y + num())
                p.addCurve(to: e, control1: c1, control2: c2)
                lastCtrl = c2
                pos = e
            case "A":
                let rx = num(), ry = num(), rot = num()
                let large = flag(), sweep = flag()
                let e = CGPoint(x: base.x + num(), y: base.y + num())
                arc(&p, from: pos, to: e, rx: rx, ry: ry, rotation: rot, large: large, sweep: sweep)
                pos = e
                lastCtrl = nil
            default:
                k += 1
            }
        }
        return p
    }

    private static func arc(_ p: inout Path, from: CGPoint, to: CGPoint, rx rx0: CGFloat, ry ry0: CGFloat, rotation: CGFloat, large: Bool, sweep: Bool) {
        if from == to { return }
        var rx = abs(rx0), ry = abs(ry0)
        if rx == 0 || ry == 0 { p.addLine(to: to); return }
        let phi = rotation * .pi / 180
        let cosPhi = cos(phi), sinPhi = sin(phi)
        let dx = (from.x - to.x) / 2, dy = (from.y - to.y) / 2
        let x1 = cosPhi * dx + sinPhi * dy
        let y1 = -sinPhi * dx + cosPhi * dy
        let lambda = (x1 * x1) / (rx * rx) + (y1 * y1) / (ry * ry)
        if lambda > 1 { rx *= sqrt(lambda); ry *= sqrt(lambda) }
        let num = rx * rx * ry * ry - rx * rx * y1 * y1 - ry * ry * x1 * x1
        let den = rx * rx * y1 * y1 + ry * ry * x1 * x1
        var coef = sqrt(max(0, num / den))
        if large == sweep { coef = -coef }
        let cx1 = coef * rx * y1 / ry
        let cy1 = -coef * ry * x1 / rx
        let cx = cosPhi * cx1 - sinPhi * cy1 + (from.x + to.x) / 2
        let cy = sinPhi * cx1 + cosPhi * cy1 + (from.y + to.y) / 2
        func angle(_ ux: CGFloat, _ uy: CGFloat, _ vx: CGFloat, _ vy: CGFloat) -> CGFloat {
            let a = atan2(ux * vy - uy * vx, ux * vx + uy * vy)
            return a
        }
        let theta1 = angle(1, 0, (x1 - cx1) / rx, (y1 - cy1) / ry)
        var delta = angle((x1 - cx1) / rx, (y1 - cy1) / ry, (-x1 - cx1) / rx, (-y1 - cy1) / ry)
        if !sweep && delta > 0 { delta -= 2 * .pi } else if sweep && delta < 0 { delta += 2 * .pi }
        let segments = max(1, Int(ceil(abs(delta) / (.pi / 2))))
        let step = delta / CGFloat(segments)
        var t = theta1
        for _ in 0..<segments {
            let t2 = t + step
            let alpha = 4.0 / 3.0 * tan(step / 4)
            func point(_ a: CGFloat) -> CGPoint {
                CGPoint(x: cx + rx * cos(a) * cosPhi - ry * sin(a) * sinPhi, y: cy + rx * cos(a) * sinPhi + ry * sin(a) * cosPhi)
            }
            func deriv(_ a: CGFloat) -> CGPoint {
                CGPoint(x: -rx * sin(a) * cosPhi - ry * cos(a) * sinPhi, y: -rx * sin(a) * sinPhi + ry * cos(a) * cosPhi)
            }
            let p1 = point(t), p2 = point(t2), d1 = deriv(t), d2 = deriv(t2)
            p.addCurve(to: p2, control1: CGPoint(x: p1.x + alpha * d1.x, y: p1.y + alpha * d1.y), control2: CGPoint(x: p2.x - alpha * d2.x, y: p2.y - alpha * d2.y))
            t = t2
        }
    }
}

// MARK: Interaction

/// Press feedback like the Compose `tap` modifier: optional alpha, colour and scale while pressed.
struct TapStyle: ButtonStyle {
    var pressedAlpha: Double? = nil
    var pressedColor: Color? = nil
    var pressedScale: CGFloat? = nil

    func makeBody(configuration: Configuration) -> some View {
        let pressed = configuration.isPressed
        configuration.label
            .contentShape(Rectangle())
            .background(pressed ? (pressedColor ?? .clear) : .clear)
            .opacity(pressed ? (pressedAlpha ?? 1) : 1)
            .scaleEffect(pressed ? (pressedScale ?? 1) : 1)
            .animation(.spring(response: 0.18, dampingFraction: 0.5), value: pressed)
    }
}

extension View {
    func tap(pressedAlpha: Double? = nil, pressedColor: Color? = nil, pressedScale: CGFloat? = nil, label: String? = nil, enabled: Bool = true, action: @escaping () -> Void) -> some View {
        Button(action: action) { self }
            .buttonStyle(TapStyle(pressedAlpha: pressedAlpha, pressedColor: pressedColor, pressedScale: pressedScale))
            .disabled(!enabled)
            .accessibilityLabel(label.map { Text($0) } ?? Text(""))
            .focusable(false)
    }

    func hairlineBottom(_ color: Color, start: CGFloat = 0) -> some View {
        overlay(alignment: .bottom) { Rectangle().fill(color).frame(height: 1).padding(.leading, start) }
    }

    func hairlineTop(_ color: Color) -> some View {
        overlay(alignment: .top) { Rectangle().fill(color).frame(height: 1) }
    }

    func border(_ color: Color, _ width: CGFloat = 1) -> some View {
        overlay(Rectangle().strokeBorder(color, lineWidth: width))
    }

    @ViewBuilder func `if`<V: View>(_ condition: Bool, _ transform: (Self) -> V) -> some View {
        if condition { transform(self) } else { self }
    }
}

struct HeaderButton: View {
    let ic: Ic
    let label: String
    var size: CGFloat = 20
    let action: () -> Void

    var body: some View {
        Icon(ic, c.inkMuted, size)
            .frame(width: HIT_TARGET, height: HIT_TARGET)
            .tap(pressedAlpha: 0.6, pressedScale: 0.82, label: label, action: action)
    }
}

struct ScreenHeader<Right: View>: View {
    let title: String
    var back = false
    var onTitle: (() -> Void)? = nil
    var backIcon: Ic = .chevronLeft
    var onBar: (() -> Void)? = nil
    @ViewBuilder var right: () -> Right

    var body: some View {
        HStack(spacing: 0) {
            if back {
                Icon(backIcon, c.ink, 26)
                    .frame(width: 34, height: HIT_TARGET, alignment: .leading)
                    .offset(x: -10)
                    .tap(label: "Back") { Nav.shared.popScreen() }
            }
            Group {
                if let onTitle {
                    Txt(title.uppercased(), Ty.display, maxLines: 1).tap(label: "Edit", action: onTitle)
                } else {
                    Txt(title.uppercased(), Ty.display, maxLines: 1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: 0) { right() }
        }
        .frame(height: 72)
        .padding(.leading, GUTTER)
        .padding(.trailing, GUTTER - 10)
        .contentShape(Rectangle())
        .onTapGesture { onBar?() }
    }
}

extension ScreenHeader where Right == EmptyView {
    init(title: String, back: Bool = false, onTitle: (() -> Void)? = nil, backIcon: Ic = .chevronLeft, onBar: (() -> Void)? = nil) {
        self.init(title: title, back: back, onTitle: onTitle, backIcon: backIcon, onBar: onBar) { EmptyView() }
    }
}

struct Toggle: View {
    let value: Bool

    var body: some View {
        let p: CGFloat = value ? 1 : 0
        let word = Ty.nav.size(15, 16).tracking(0.6)
        ZStack(alignment: .leading) {
            Rectangle().fill(c.accent.opacity(p))
            Rectangle().strokeBorder(value ? c.accent : c.inkMuted.opacity(0.55), lineWidth: 1.5)
            Txt("ON", word, c.onAccent).opacity(p).padding(.leading, 7)
            Txt("OFF", word, c.inkMuted).opacity(1 - p).frame(maxWidth: .infinity, alignment: .trailing).padding(.trailing, 6)
            Rectangle().fill(value ? c.onAccent : c.inkMuted).frame(width: 9, height: 20).offset(x: 4 + 39 * p)
        }
        .frame(width: 56, height: 28)
        .animation(.spring(response: 0.3, dampingFraction: 0.6), value: value)
    }
}

struct Checkbox: View {
    let checked: Bool
    let onToggle: () -> Void
    @St private var pop: CGFloat = 1

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 2).fill(c.accent.opacity(c.dark ? 0.28 : 0.18))
            RoundedRectangle(cornerRadius: 2).fill(c.accent).scaleEffect(checked ? 1 : 0.001)
            CheckMark().trim(from: 0, to: checked ? 1 : 0)
                .stroke(c.onAccent, style: StrokeStyle(lineWidth: 2 * CHECKBOX_SIZE / 22, lineCap: .round, lineJoin: .round))
        }
        .frame(width: CHECKBOX_SIZE, height: CHECKBOX_SIZE)
        .scaleEffect(pop)
        .animation(.easeOut(duration: 0.22), value: checked)
        .frame(width: HIT_TARGET, height: HIT_TARGET)
        .tap(pressedScale: 0.86, label: checked ? "Mark not done" : "Mark done") {
            if !checked {
                pop = 0.78
                withAnimation(.spring(response: 0.3, dampingFraction: 0.38)) { pop = 1 }
            }
            onToggle()
        }
    }
}

private struct CheckMark: Shape {
    func path(in rect: CGRect) -> Path {
        let u = rect.width / 22
        var p = Path()
        p.move(to: CGPoint(x: 6.2 * u, y: 11.4 * u))
        p.addLine(to: CGPoint(x: 9.7 * u, y: 14.8 * u))
        p.addLine(to: CGPoint(x: 15.9 * u, y: 7.9 * u))
        return p
    }
}

struct Chip<Content: View>: View {
    @ViewBuilder let content: () -> Content

    var body: some View {
        HStack(spacing: 6) { content() }
            .padding(.horizontal, Space.m)
            .padding(.vertical, 5)
            .background(c.accentTint)
    }
}

/// A bordered text field in a Doon type style.
struct Field: View {
    @Binding var value: String
    let placeholder: String
    var style: TextStyle = Ty.body
    var singleLine = true
    var minHeight: CGFloat = 0
    var autoFocus = false
    var secret = false
    var maxLength = Int.max
    var onSubmit: (() -> Void)? = nil
    @FocusState private var focused: Bool

    var body: some View {
        let s = style.fitted
        ZStack(alignment: .topLeading) {
            if value.isEmpty { Txt(placeholder, s, c.inkMuted).allowsHitTesting(false) }
            Group {
                if secret {
                    SecureField("", text: $value)
                } else if singleLine {
                    TextField("", text: $value)
                } else {
                    TextField("", text: $value, axis: .vertical)
                }
            }
            .textFieldStyle(.plain)
            .font(Font(s.nsFont))
            .foregroundStyle(c.ink)
            .tint(c.accent)
            .focused($focused)
            .onSubmit { onSubmit?() }
            .onChange(of: value) { _, v in if v.count > maxLength { value = String(v.prefix(maxLength)) } }
        }
        .frame(minHeight: minHeight, alignment: .topLeading)
        .padding(.horizontal, Space.m)
        .padding(.vertical, 10)
        .border(c.hairline)
        .onAppear { if autoFocus { DispatchQueue.main.async { focused = true } } }
    }
}

struct SectionLabel: View {
    let text: String

    var body: some View {
        Txt(text, Ty.captionStrong, c.inkMuted)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, GUTTER)
            .padding(.top, Space.xl)
            .padding(.bottom, Space.s)
    }
}

struct OptionRow<Leading: View, Trailing: View>: View {
    let label: String
    var detail: String? = nil
    var destructive = false
    var selected: Bool? = nil
    var onClick: (() -> Void)? = nil
    @ViewBuilder var icon: () -> Leading
    @ViewBuilder var right: () -> Trailing

    var body: some View {
        let row = HStack(spacing: Space.m) {
            icon()
            VStack(alignment: .leading, spacing: 2) {
                Txt(label, Ty.body, destructive ? c.dangerText : selected == true ? c.accentText : c.ink, maxLines: 2)
                if let detail { Txt(detail, Ty.caption, c.inkMuted, maxLines: 2) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            right()
        }
        .padding(.horizontal, GUTTER)
        .padding(.vertical, Space.s)
        .frame(minHeight: ROW_MIN_HEIGHT)
        .hairlineBottom(c.hairline)
        if let onClick {
            row.tap(pressedColor: c.hairline, action: onClick)
        } else {
            row
        }
    }
}

extension OptionRow where Leading == EmptyView, Trailing == EmptyView {
    init(_ label: String, detail: String? = nil, destructive: Bool = false, selected: Bool? = nil, onClick: (() -> Void)? = nil) {
        self.init(label: label, detail: detail, destructive: destructive, selected: selected, onClick: onClick, icon: { EmptyView() }, right: { EmptyView() })
    }
}

extension OptionRow where Leading == EmptyView {
    init(_ label: String, detail: String? = nil, destructive: Bool = false, selected: Bool? = nil, onClick: (() -> Void)? = nil, @ViewBuilder right: @escaping () -> Trailing) {
        self.init(label: label, detail: detail, destructive: destructive, selected: selected, onClick: onClick, icon: { EmptyView() }, right: right)
    }
}

struct SwitchOptionRow: View {
    let label: String
    let value: Bool
    var detail: String? = nil
    let onChange: (Bool) -> Void

    var body: some View {
        OptionRow(label, detail: detail, onClick: { onChange(!value) }) { Toggle(value: value) }
    }
}

struct Odometer: View {
    let value: String
    let style: TextStyle
    var color: Color? = nil

    var body: some View {
        Txt(value, style, color ?? c.ink, tabular: true)
            .contentTransition(.numericText())
            .animation(.easeOut(duration: 0.13), value: value)
    }
}

struct DialogButton: View {
    let action: DialogAction
    let onClick: () -> Void

    var body: some View {
        let (fill, ink): (Color, Color) = switch action.tone {
        case "primary": (c.accent, c.onAccent)
        case "destructive": (c.danger, c.onDanger)
        case "cancel": (.clear, c.inkMuted)
        default: (c.hairline, c.ink)
        }
        Txt(action.label.uppercased(), Ty.nav.size(18, 22), ink, maxLines: 1)
            .padding(.horizontal, Space.l)
            .frame(maxWidth: .infinity, minHeight: 48)
            .background(fill)
            .tap(pressedAlpha: 0.85, pressedScale: 0.96, label: action.label, action: onClick)
    }
}

struct DialogShell<Content: View>: View {
    let onDismiss: () -> Void
    @ViewBuilder let content: () -> Content

    var body: some View {
        ZStack {
            Color.black.opacity(0.5).ignoresSafeArea().onTapGesture(perform: onDismiss)
            VStack(alignment: .leading, spacing: 0) { content() }
                .padding(Space.xxl)
                .frame(maxWidth: 360)
                .background(c.surface)
                .border(c.hairline)
                .onTapGesture {}
                .padding(Space.xxl)
        }
    }
}

struct DialogHost: View {
    var body: some View {
        let dialogs = Dialogs.shared
        ZStack {
            if let d = dialogs.current {
                DialogShell(onDismiss: { dialogs.dismiss() }) {
                    Txt(d.title.uppercased(), Ty.display.size(22, 26))
                    if let m = d.message { Txt(m, Ty.secondary, c.inkMuted).padding(.top, Space.s) }
                    Spacer().frame(height: Space.xl)
                    let buttons = ForEach(d.actions) { a in
                        DialogButton(action: a) {
                            dialogs.dismiss()
                            a.onPress?()
                        }
                    }
                    if d.actions.count > 2 {
                        VStack(spacing: Space.s) { buttons }
                    } else {
                        HStack(spacing: Space.s) { buttons }
                    }
                }
                .transition(.opacity.combined(with: .scale(scale: 0.95)))
            }
        }
        .animation(.spring(response: 0.25, dampingFraction: 0.75), value: dialogs.current?.id)
    }
}

struct SnackbarHost: View {
    let bottom: CGFloat

    var body: some View {
        let snack = Snack.shared
        VStack {
            Spacer()
            if let s = snack.current {
                HStack(spacing: Space.l) {
                    Txt(s.message, Ty.secondary, c.bg, maxLines: 2).frame(maxWidth: .infinity, alignment: .leading)
                    if let undo = s.onUndo {
                        Txt("UNDO", Ty.nav.size(18, 20), c.bg).tap(pressedScale: 0.9, label: "Undo") {
                            if Db.now() < s.undoUntil { undo() }
                            snack.dismiss(s.id)
                        }
                    }
                }
                .padding(.horizontal, Space.l)
                .padding(.vertical, Space.m)
                .background(c.ink)
                .transition(.move(edge: .bottom).combined(with: .opacity))
                .task(id: s.id) {
                    try? await Task.sleep(for: .milliseconds(Int(Snack.undoWindowMs)))
                    snack.dismiss(s.id)
                }
            }
        }
        .padding(.horizontal, GUTTER)
        .padding(.bottom, bottom)
        .animation(.spring(response: 0.3, dampingFraction: 0.75), value: snack.current?.id)
    }
}

struct EmojiTile: View {
    let emoji: String
    let size: CGFloat
    var style: TextStyle = Ty.h2

    var body: some View {
        Txt(emoji, style).frame(width: size, height: size).background(c.accentTint)
    }
}

struct EmptyState: View {
    let title: String
    let text: String

    var body: some View {
        VStack(spacing: Space.s) {
            Txt(title, Ty.h2, align: .center)
            Txt(text, Ty.secondary, c.inkMuted, align: .center)
        }
        .padding(.horizontal, GUTTER * 2)
        .padding(.bottom, 160)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct Choice: View {
    let label: String
    let selected: Bool
    var style: TextStyle? = nil
    let onClick: () -> Void

    var body: some View {
        Txt(label.uppercased(), style ?? Ty.nav.size(17, 20), selected ? c.onAccent : c.ink, maxLines: 2, align: .center)
            .padding(Space.s)
            .frame(maxWidth: .infinity, minHeight: 44)
            .background(selected ? c.accent : .clear)
            .border(selected ? c.accent : c.hairline)
            .animation(.easeOut(duration: 0.18), value: selected)
            .tap(pressedScale: 0.95, label: label, action: onClick)
    }
}
