//
//  PasteboardModel+Styling.swift
//  Clipboard
//
//  Created by crown on 2026/3/11
//
//  颜色计算、搜索高亮、AttributedString 相关逻辑
//

import AppKit

extension PasteboardModel {
    var colorDisplayText: String {
        let raw = attributeString.string.trimmingCharacters(in: .whitespacesAndNewlines)
        return !raw.isEmpty && raw.allSatisfy(\.isHexDigit) ? "#\(raw)" : raw
    }

    // MARK: - 颜色

    /// 富文本背景色，alpha ≤ 0.01 的视为透明返回 nil
    var safeBgColor: NSColor? {
        guard let color = cachedBackgroundColor else { return nil }
        let srgb = color.usingColorSpace(.sRGB) ?? color
        return srgb.alphaComponent > 0.01 ? srgb : nil
    }

    private var translucentBgColor: NSColor? {
        safeBgColor.flatMap { $0.alphaComponent < 1 ? $0 : nil }
    }

    var needsContrastCheck: Bool {
        (safeBgColor?.alphaComponent ?? 0) < 1
    }

    func displayRichText(_ content: NSAttributedString) -> NSAttributedString {
        let fullRange = NSRange(location: 0, length: content.length)
        let mutable = NSMutableAttributedString(attributedString: content)
        if safeBgColor == nil, Self.usesSystemTextColor(content) {
            mutable.addAttribute(.foregroundColor, value: NSColor.labelColor, range: fullRange)
            return mutable
        }
        // NSTextField 会让缺省前景色跟随外观，统一为 TextKit 默认的黑色，与对比度计算一致。
        content.enumerateAttribute(.foregroundColor, in: fullRange) { value, range, _ in
            if value == nil {
                mutable.addAttribute(.foregroundColor, value: NSColor.black, range: range)
            }
        }
        // 移除已混入整块底色的同色文字背景，避免重复叠加。
        if let base = cachedBackgroundColor, translucentBgColor != nil {
            content.enumerateAttribute(.backgroundColor, in: fullRange) { value, range, _ in
                if let color = value as? NSColor, color == base {
                    mutable.removeAttribute(.backgroundColor, range: range)
                }
            }
        }
        return mutable
    }

    private static func usesSystemTextColor(_ content: NSAttributedString) -> Bool {
        let source = content.string as NSString
        let visible = CharacterSet.whitespacesAndNewlines.inverted
        var monochrome: NSColor?
        content.enumerateAttributes(in: NSRange(location: 0, length: content.length)) { attributes, range, stop in
            if let background = attributes[.backgroundColor] as? NSColor, background.alphaComponent > 0.01 {
                monochrome = nil
                stop.pointee = true
                return
            }
            guard attributes[.attachment] == nil,
                source.rangeOfCharacter(from: visible, options: [], range: range).location != NSNotFound
            else { return }
            let foreground = attributes[.foregroundColor] as? NSColor ?? .black
            guard let color = foreground.usingColorSpace(.sRGB), color.alphaComponent > 0,
                monochrome == nil || monochrome == color
            else {
                monochrome = nil
                stop.pointee = true
                return
            }
            monochrome = color
        }
        guard let color = monochrome else { return false }
        // 色彩空间转换后，纯白的分量可能略小于 1。
        let components = [color.redComponent, color.greenComponent, color.blueComponent]
        return components.allSatisfy { abs($0) < 0.000001 } || components.allSatisfy { abs($0 - 1) < 0.000001 }
    }

    /// 统一显示底色，并为没有有效背景的文字补底色，不修改富文本本身
    func richBackground(on background: NSColor, forPreview: Bool = false) -> NSColor? {
        if let safeBgColor, safeBgColor.alphaComponent >= 1 { return safeBgColor }

        let foregrounds = (forPreview ? cachedPreviewForegrounds ?? [] : cachedRichForegrounds)
            .compactMap { $0.usingColorSpace(.sRGB) }
        let background = background.usingColorSpace(.sRGB)

        func minimumContrast(on color: NSColor) -> CGFloat {
            foregrounds.reduce(CGFloat(21)) { min($0, textContrast($1, on: color)) }
        }

        let light = NSColor(srgbRed: 1, green: 1, blue: 1, alpha: 1)
        let dark = NSColor(srgbRed: 0, green: 0, blue: 0, alpha: 1)

        if let tint = translucentBgColor {
            let blended = composite(tint, on: background ?? light)
            guard minimumContrast(on: blended) < 4.5 else { return blended }
            let candidates = [blended, composite(tint, on: light), composite(tint, on: dark)]
            return candidates.max { minimumContrast(on: $0) < minimumContrast(on: $1) }
        }

        guard !foregrounds.isEmpty, let background, minimumContrast(on: background) < 4.5 else { return nil }
        let lightContrast = minimumContrast(on: light)
        let darkContrast = minimumContrast(on: dark)
        let candidate = lightContrast >= darkContrast ? light : dark
        // 深浅文字混排时，只有所有无背景片段都清晰才切换整块底色
        return max(lightContrast, darkContrast) >= 4.5 ? candidate : nil
    }

    /// 完整预览首次加载后分析；空数组也缓存，避免反复扫描无适配需求的文本
    func cachePreviewColors(_ content: NSAttributedString) {
        guard cachedPreviewForegrounds == nil else { return }
        cachedPreviewForegrounds = needsContrastCheck ? Self.richForegrounds(in: content) : []
    }

    static func richForegrounds(in content: NSAttributedString) -> [NSColor] {
        var colors = Set<NSColor>()
        let source = content.string as NSString
        let visibleCharacters = CharacterSet.whitespacesAndNewlines.inverted
        content.enumerateAttributes(in: NSRange(location: 0, length: content.length)) { attributes, range, _ in
            if let background = attributes[.backgroundColor] as? NSColor,
                background.alphaComponent > 0.01
            {
                return
            }
            guard attributes[.attachment] == nil else { return }
            // TextKit 对未指定前景色的文字默认绘制黑色。
            let foreground = attributes[.foregroundColor] as? NSColor ?? .black
            guard !colors.contains(foreground),
                source.rangeOfCharacter(from: visibleCharacters, options: [], range: range).location != NSNotFound
            else { return }
            // 保留动态颜色，使用时再按视图主题解析；相同颜色只参与一次对比度计算
            colors.insert(foreground)
        }
        return Array(colors)
    }

    func colors() -> (NSColor, NSColor) {
        if type == .rich {
            if let background = richBackground(on: .textBackgroundColor) {
                return (background, contrastingNSColor(for: background))
            }
            return (.textBackgroundColor, .secondaryLabelColor)
        }
        return (
            cachedBackgroundColor ?? .textBackgroundColor,
            cachedForegroundColor ?? .secondaryLabelColor
        )
    }

    struct Colors {
        var background: NSColor?
        var foreground: NSColor?
    }

    func computeColors() -> Colors {
        guard pasteboardType.isText() else {
            return Colors()
        }

        if type == .color {
            let text = attributeString.string
            let background = NSColor(css: text) ?? NSColor(hex: text)
            return Colors(background: background, foreground: contrastingNSColor(for: background))
        }

        if pasteboardType == .string || type == .link {
            return Colors()
        }

        if attributeString.length > 0,
            let background = attributeString.attribute(.backgroundColor, at: 0, effectiveRange: nil) as? NSColor
        {
            return Colors(background: background, foreground: contrastingNSColor(for: background))
        }
        return Colors()
    }

    // MARK: - 高亮

    func highlightedNSAttributedString(keyword: String) -> NSAttributedString {
        let trimmed = keyword.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return plainTextAttributedString }

        let source = attributeString.string
        let mutable = NSMutableAttributedString(string: source)
        attributeString.enumerateAttributes(
            in: NSRange(location: 0, length: attributeString.length)
        ) { attrs, range, _ in
            mutable.addAttributes(attrs, range: range)
        }

        let fullRange = NSRange(location: 0, length: mutable.length)
        mutable.addAttribute(.foregroundColor, value: NSColor.labelColor, range: fullRange)

        applyHighlight(to: mutable, source: source as NSString, keyword: trimmed)
        return mutable
    }

    var plainTextAttributedString: NSAttributedString {
        let source = attributeString.string
        let mutable = NSMutableAttributedString(string: source)
        attributeString.enumerateAttributes(
            in: NSRange(location: 0, length: attributeString.length)
        ) { attrs, range, _ in
            mutable.addAttributes(attrs, range: range)
        }
        let fullRange = NSRange(location: 0, length: mutable.length)
        mutable.addAttribute(.foregroundColor, value: NSColor.labelColor, range: fullRange)
        return mutable
    }

    func highlightedRichText(keyword: String) -> NSAttributedString {
        let trimmed = keyword.trimmingCharacters(in: .whitespacesAndNewlines)
        let content = displayRichText(attributeString)
        guard !trimmed.isEmpty else { return content }

        let mutable = NSMutableAttributedString(attributedString: content)
        applyHighlight(to: mutable, source: mutable.string as NSString, keyword: trimmed)
        return mutable
    }

    func highlightedPlainText(keyword: String) -> NSAttributedString {
        let trimmed = keyword.trimmingCharacters(in: .whitespacesAndNewlines)
        let source = attributeString.string
        let mutable = NSMutableAttributedString(string: source)
        guard !trimmed.isEmpty else { return mutable }
        applyHighlight(to: mutable, source: source as NSString, keyword: trimmed)
        return mutable
    }

    // MARK: - Bottom mask

    func needsBottomMask(compute: () -> Bool) -> Bool {
        if let cachedNeedsBottomMask {
            return cachedNeedsBottomMask
        }
        let value = compute()
        cachedNeedsBottomMask = value
        return value
    }

    // MARK: - Private helpers

    private func applyHighlight(
        to mutable: NSMutableAttributedString,
        source: NSString,
        keyword: String
    ) {
        let options: NSString.CompareOptions = [
            .caseInsensitive, .diacriticInsensitive, .widthInsensitive
        ]
        var searchRange = NSRange(location: 0, length: source.length)
        while searchRange.length > 0 {
            let found = source.range(of: keyword, options: options, range: searchRange, locale: .current)
            guard found.location != NSNotFound else { break }
            mutable.addAttribute(
                .backgroundColor,
                value: NSColor.systemYellow.withAlphaComponent(0.65),
                range: found
            )
            let next = found.location + found.length
            guard next < source.length else { break }
            searchRange = NSRange(location: next, length: source.length - next)
        }
    }
}

// MARK: - NSColor helpers

private func composite(_ color: NSColor, on base: NSColor) -> NSColor {
    let alpha = color.alphaComponent
    func mix(_ top: CGFloat, _ bottom: CGFloat) -> CGFloat {
        top * alpha + bottom * (1 - alpha)
    }
    return NSColor(
        srgbRed: mix(color.redComponent, base.redComponent),
        green: mix(color.greenComponent, base.greenComponent),
        blue: mix(color.blueComponent, base.blueComponent),
        alpha: 1
    )
}

private func textContrast(_ foreground: NSColor, on background: NSColor) -> CGFloat {
    func luminance(_ red: CGFloat, _ green: CGFloat, _ blue: CGFloat) -> CGFloat {
        func linear(_ value: CGFloat) -> CGFloat {
            value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue)
    }

    let alpha = foreground.alphaComponent
    let back = luminance(background.redComponent, background.greenComponent, background.blueComponent)
    let front = luminance(
        foreground.redComponent * alpha + background.redComponent * (1 - alpha),
        foreground.greenComponent * alpha + background.greenComponent * (1 - alpha),
        foreground.blueComponent * alpha + background.blueComponent * (1 - alpha)
    )
    return (max(front, back) + 0.05) / (min(front, back) + 0.05)
}

func contrastingNSColor(for color: NSColor) -> NSColor {
    let color = color.usingColorSpace(.sRGB) ?? color
    var red: CGFloat = 0
    var green: CGFloat = 0
    var blue: CGFloat = 0
    var alpha: CGFloat = 0
    color.getRed(&red, green: &green, blue: &blue, alpha: &alpha)
    let brightness = 0.299 * red + 0.587 * green + 0.114 * blue
    return brightness > 0.5
        ? NSColor.black.withAlphaComponent(0.8)
        : NSColor.white.withAlphaComponent(0.8)
}
