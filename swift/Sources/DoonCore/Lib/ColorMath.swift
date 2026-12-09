import Foundation

public enum ColorMath {
    static func rgb(_ hex: String) -> [Int] {
        let n = Int(hex.hasPrefix("#") ? String(hex.dropFirst()) : hex, radix: 16) ?? 0
        return [(n >> 16) & 255, (n >> 8) & 255, n & 255]
    }

    private static func hex(_ r: Double, _ g: Double, _ b: Double) -> String {
        func part(_ v: Double) -> String { String(format: "%02X", Int(min(255, max(0, v)).rounded())) }
        return "#\(part(r))\(part(g))\(part(b))"
    }

    public static func toArgb(_ hex: String) -> UInt32 {
        0xFF00_0000 | UInt32(Int(hex.hasPrefix("#") ? String(hex.dropFirst()) : hex, radix: 16) ?? 0)
    }

    public static func mix(_ a: String, _ b: String, _ amount: Double) -> String {
        let x = rgb(a), y = rgb(b)
        return hex(
            Double(x[0]) + Double(y[0] - x[0]) * amount,
            Double(x[1]) + Double(y[1] - x[1]) * amount,
            Double(x[2]) + Double(y[2] - x[2]) * amount
        )
    }

    private static func channel(_ v: Int) -> Double {
        let s = Double(v) / 255
        return s <= 0.03928 ? s / 12.92 : pow((s + 0.055) / 1.055, 2.4)
    }

    private static func luminance(_ hex: String) -> Double {
        let c = rgb(hex)
        return 0.2126 * channel(c[0]) + 0.7152 * channel(c[1]) + 0.0722 * channel(c[2])
    }

    public static func contrast(_ a: String, _ b: String) -> Double {
        let x = luminance(a), y = luminance(b)
        return (max(x, y) + 0.05) / (min(x, y) + 0.05)
    }

    public static func ensureContrast(_ color: String, _ bg: String, _ ratio: Double) -> String {
        if contrast(color, bg) >= ratio { return color }
        let target = luminance(bg) < 0.5 ? "#FFFFFF" : "#000000"
        var step = 0.04
        while step <= 1 {
            let candidate = mix(color, target, step)
            if contrast(candidate, bg) >= ratio { return candidate }
            step += 0.04
        }
        return target
    }

    private static func apcaY(_ hex: String) -> Double {
        let c = rgb(hex)
        func ch(_ v: Int) -> Double { pow(Double(v) / 255, 2.4) }
        let y = 0.2126729 * ch(c[0]) + 0.7151522 * ch(c[1]) + 0.0721750 * ch(c[2])
        return y < 0.022 ? y + pow(0.022 - y, 1.414) : y
    }

    public static func apca(_ text: String, _ bg: String) -> Double {
        let t = apcaY(text), b = apcaY(bg)
        if b > t {
            let s = (pow(b, 0.56) - pow(t, 0.57)) * 1.14
            return s < 0.1 ? 0 : (s - 0.027) * 100
        }
        let s = (pow(b, 0.65) - pow(t, 0.62)) * 1.14
        return s > -0.1 ? 0 : (s + 0.027) * 100
    }

    public static func readableOn(_ bg: String) -> String {
        abs(apca("#FFFFFF", bg)) >= abs(apca("#000000", bg)) ? "#FFFFFF" : "#000000"
    }

    public static func hsvToHex(_ h: Double, _ s: Double, _ v: Double) -> String {
        let chroma = v * s
        let x = chroma * (1 - abs((h / 60).truncatingRemainder(dividingBy: 2) - 1))
        let m = v - chroma
        let sectors: [[Double]] = [[chroma, x, 0], [x, chroma, 0], [0, chroma, x], [0, x, chroma], [x, 0, chroma], [chroma, 0, x]]
        let c = sectors[(Int((h / 60).rounded(.down)) % 6 + 6) % 6]
        return hex((c[0] + m) * 255, (c[1] + m) * 255, (c[2] + m) * 255)
    }

    public static func hexToHsv(_ hex: String) -> [Double] {
        let c = rgb(hex)
        let r = Double(c[0]), g = Double(c[1]), b = Double(c[2])
        let mx = max(r, g, b)
        let delta = mx - min(r, g, b)
        var h = 0.0
        if delta > 0 {
            if mx == r { h = ((g - b) / delta + 6).truncatingRemainder(dividingBy: 6) }
            else if mx == g { h = (b - r) / delta + 2 }
            else { h = (r - g) / delta + 4 }
        }
        return [h * 60, mx == 0 ? 0 : delta / mx, mx / 255]
    }
}
