//
//  NSColor+CSS.swift
//  Clipboard
//
//  Created by crown on 2026/12/25
//
//  CSS 颜色文本解析与色彩空间数值描述
//

import AppKit

extension NSColor {
    private static let namedHex: [String: String] = [
        "black": "000000", "white": "ffffff", "red": "ff0000", "green": "008000",
        "blue": "0000ff", "yellow": "ffff00", "cyan": "00ffff", "magenta": "ff00ff",
        "gray": "808080", "grey": "808080", "silver": "c0c0c0", "maroon": "800000",
        "olive": "808000", "lime": "00ff00", "aqua": "00ffff", "teal": "008080",
        "navy": "000080", "fuchsia": "ff00ff", "purple": "800080", "orange": "ffa500",
        "pink": "ffc0cb", "brown": "a52a2a", "gold": "ffd700", "indigo": "4b0082",
        "violet": "ee82ee", "tan": "d2b48c", "beige": "f5f5dc", "coral": "ff7f50",
        "crimson": "dc143c", "khaki": "f0e68c", "lavender": "e6e6fa", "salmon": "fa8072",
        "turquoise": "40e0d0", "ivory": "fffff0", "azure": "f0ffff", "snow": "fffafa",
        "mint": "3eb489"
    ]

    /// 支持 #RGB(A)、#RRGGBB(AA)、rgb(a)、hsl(a) 与颜色名，无法解析时返回 nil
    convenience init?(css: String) {
        let text = css.trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacing(" ", with: "")

        if text.hasPrefix("rgb") || text.hasPrefix("hsl") {
            guard let open = text.firstIndex(of: "("), text.hasSuffix(")") else { return nil }
            let parts = text[text.index(after: open)...].dropLast()
                .split(separator: ",")
                .compactMap { Double($0.replacing("%", with: "")) }
            guard parts.count == 3 || parts.count == 4 else { return nil }
            let alpha = parts.count == 4 ? parts[3] : 1

            if text.hasPrefix("rgb") {
                self.init(srgbRed: parts[0] / 255, green: parts[1] / 255, blue: parts[2] / 255, alpha: alpha)
            } else {
                let saturation = parts[1] / 100
                let lightness = parts[2] / 100
                let brightness = lightness + saturation * min(lightness, 1 - lightness)
                self.init(
                    colorSpace: .sRGB,
                    hue: parts[0].truncatingRemainder(dividingBy: 360) / 360,
                    saturation: brightness > 0 ? 2 * (1 - lightness / brightness) : 0,
                    brightness: brightness,
                    alpha: alpha
                )
            }
            return
        }

        var hex = Self.namedHex[text] ?? String(text.trimmingPrefix("#"))
        if hex.count == 3 || hex.count == 4 {
            hex = String(hex.flatMap { [$0, $0] })
        }
        if hex.count == 6 {
            hex += "ff"
        }
        guard hex.count == 8, let value = UInt64(hex, radix: 16) else { return nil }
        self.init(
            srgbRed: Double((value >> 24) & 0xFF) / 255,
            green: Double((value >> 16) & 0xFF) / 255,
            blue: Double((value >> 8) & 0xFF) / 255,
            alpha: Double(value & 0xFF) / 255
        )
    }

    /// RGB、HSL、HSB 数值，半透明时附加透明度
    var components: [(name: String, value: String)] {
        guard let color = usingColorSpace(.sRGB) else { return [] }

        func number(_ value: CGFloat) -> Int { Int(value.rounded()) }
        func list(_ values: CGFloat...) -> String {
            values.map { "\(number($0))" }.joined(separator: ", ")
        }

        let hue = color.hueComponent * 360
        let saturation = color.saturationComponent
        let brightness = color.brightnessComponent
        let lightness = brightness * (1 - saturation / 2)
        let range = min(lightness, 1 - lightness)
        let hslSaturation = range > 0 ? (brightness - lightness) / range : 0
        // 接近 360° 的色相归零
        let wrappedHue = CGFloat(number(hue) % 360)

        var result = [
            ("RGB", list(color.redComponent * 255, color.greenComponent * 255, color.blueComponent * 255)),
            ("HSL", list(wrappedHue, hslSaturation * 100, lightness * 100)),
            ("HSB", list(wrappedHue, saturation * 100, brightness * 100))
        ]
        if color.alphaComponent < 1 {
            result.append(("A", "\(number(color.alphaComponent * 100))%"))
        }
        return result
    }
}
