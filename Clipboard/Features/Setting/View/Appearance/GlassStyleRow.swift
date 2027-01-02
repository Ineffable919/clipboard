#if compiler(>=6.2)
//
//  GlassStyleRow.swift
//  Clipboard
//
//  Created by crown on 2026/12/24
//

import AppKit
import SnapKit
import SwiftUI

/// Liquid Glass 设置：大预览加分档滑块，档位从系统默认到增强逐级加深背景
@available(macOS 26.0, *)
struct GlassStyleRow: NSViewRepresentable {
    let displayMode: DisplayMode

    func makeNSView(context: Context) -> Row {
        Row()
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView: Row, context: Context) -> CGSize? {
        CGSize(width: proposal.width ?? nsView.fittingSize.width, height: Row.height)
    }

    func updateNSView(_ row: Row, context: Context) {
        row.preview.displayMode = displayMode
    }

    final class Row: NSView {
        /// 与外观缩略图对齐：顶部 12，右侧留出卡片内边距 4，宽度等于三张卡片内容区
        static let height = 12 + Preview.size.height + 8 + 24 + 8

        private static let styles = ClipGlassStyle.allCases

        let preview = Preview()
        private let slider = NSSlider()

        override init(frame frameRect: NSRect) {
            super.init(frame: frameRect)
            let title = NSTextField(labelWithString: String(localized: "glassLabel"))
            let low = Self.icon(filled: false)
            let high = Self.icon(filled: true)
            [title, preview, low, slider, high].forEach(addSubview)

            slider.minValue = 0
            slider.maxValue = Double(Self.styles.count - 1)
            slider.numberOfTickMarks = Self.styles.count
            slider.allowsTickMarkValuesOnly = true
            slider.tickMarkPosition = .below
            slider.doubleValue = Double(Self.styles.firstIndex(of: preview.style) ?? 0)
            slider.target = self
            slider.action = #selector(change)
            slider.setAccessibilityLabel(String(localized: "glassLabel"))
            slider.setAccessibilityValueDescription(String(localized: preview.style.title))

            title.snp.makeConstraints { make in
                make.leading.equalToSuperview()
                make.top.equalToSuperview().inset(12)
                make.trailing.lessThanOrEqualTo(preview.snp.leading).offset(-8)
            }
            preview.snp.makeConstraints { make in
                make.top.equalToSuperview().inset(12)
                make.trailing.equalToSuperview().inset(4)
                make.size.equalTo(Preview.size)
            }
            low.snp.makeConstraints { make in
                make.leading.equalTo(preview)
                make.centerY.equalTo(slider)
            }
            high.snp.makeConstraints { make in
                make.trailing.equalTo(preview)
                make.centerY.equalTo(slider)
            }
            slider.snp.makeConstraints { make in
                make.top.equalTo(preview.snp.bottom).offset(8)
                make.leading.equalTo(low.snp.trailing).offset(8)
                make.trailing.equalTo(high.snp.leading).offset(-8)
            }
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) {
            nil
        }

        @objc private func change() {
            let index = Int(slider.doubleValue.rounded())
            guard Self.styles.indices.contains(index) else { return }
            let style = Self.styles[index]
            guard style != preview.style else { return }
            preview.style = style
            slider.setAccessibilityValueDescription(String(localized: style.title))
            UserDefaults.standard.set(style.rawValue, forKey: PrefKey.clipGlassStyle.rawValue)
            NotificationCenter.default.post(name: ClipGlassStyle.changed, object: nil)
        }

        private static func icon(filled: Bool) -> NSImageView {
            let image = NSImage(size: NSSize(width: 16, height: 13), flipped: false) { _ in
                let back = NSRect(x: 0.5, y: 3.5, width: 11.5, height: 9)
                let front = NSRect(x: 3.5, y: 0.5, width: 12, height: 9)
                NSColor.black.set()
                if filled {
                    NSBezierPath(roundedRect: back.insetBy(dx: -0.5, dy: -0.5), xRadius: 2, yRadius: 2).fill()
                    let gap = front.insetBy(dx: -1.25, dy: -1.25)
                    NSGraphicsContext.saveGraphicsState()
                    NSBezierPath(roundedRect: gap, xRadius: 5.75, yRadius: 5.75).addClip()
                    gap.fill(using: .clear)
                    NSGraphicsContext.restoreGraphicsState()
                    NSBezierPath(roundedRect: front.insetBy(dx: -0.5, dy: -0.5), xRadius: 5, yRadius: 5).fill()
                } else {
                    for (rect, radius) in [(back, CGFloat(1.5)), (front, CGFloat(4.5))] {
                        let path = NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius)
                        path.lineWidth = 0.8
                        path.stroke()
                    }
                }
                return true
            }
            image.isTemplate = true
            let view = NSImageView()
            view.image = image
            view.contentTintColor = .secondaryLabelColor
            return view
        }
    }

    /// 玻璃盖在壁纸与色块上，位置跟随显示模式，背景跟随深浅色
    final class Preview: NSView {
        /// 宽度与上方三张外观缩略图的内容区对齐
        static let size = NSSize(
            width: AppearanceOptionsRow.Row.cardWidth * 3 + AppearanceOptionsRow.Row.spacing * 2 - 8,
            height: 136
        )

        var displayMode = DisplayMode.drawer {
            didSet {
                guard displayMode != oldValue else { return }
                layoutGlass()
            }
        }

        var style = ClipGlassStyle.current {
            didSet { tint.style = style }
        }

        private let glass = NSGlassEffectView()
        private let tint = GlassTintView()
        private let panel = MiniPanel()

        init() {
            super.init(frame: .zero)
            glass.cornerRadius = 12
            tint.style = style
            tint.cornerRadius = glass.cornerRadius
            let content = NSView()
            [tint, panel].forEach(content.addSubview)
            tint.snp.makeConstraints { $0.edges.equalToSuperview() }
            panel.snp.makeConstraints { $0.edges.equalToSuperview() }
            glass.contentView = content
            addSubview(glass)
            layoutGlass()
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) {
            nil
        }

        override func hitTest(_ point: NSPoint) -> NSView? { nil }

        override func viewDidChangeEffectiveAppearance() {
            super.viewDidChangeEffectiveAppearance()
            needsDisplay = true
        }

        private func layoutGlass() {
            panel.displayMode = displayMode
            glass.snp.remakeConstraints { make in
                switch displayMode {
                case .drawer:
                    make.leading.trailing.bottom.equalToSuperview().inset(8)
                    make.height.equalTo(68)
                case .floating:
                    make.center.equalToSuperview()
                    make.width.equalTo(96)
                    make.height.equalTo(112)
                }
            }
            needsDisplay = true
        }

        override func draw(_ dirtyRect: NSRect) {
            NSBezierPath(roundedRect: bounds, xRadius: 10, yRadius: 10).addClip()
            let dark = effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            PreviewWallpaper.draw(in: bounds, dark: dark)
            // 色块跨越玻璃边缘，便于对比不同档位的模糊与透光
            NSColor.systemOrange.setFill()
            NSBezierPath(ovalIn: NSRect(x: 150, y: 44, width: 76, height: 76)).fill()
            NSColor.systemPink.setFill()
            NSBezierPath(ovalIn: NSRect(x: 50, y: 58, width: 42, height: 42)).fill()
            if displayMode == .floating { drawShadow() }
        }

        private func drawShadow() {
            let path = NSBezierPath(roundedRect: glass.frame, xRadius: 12, yRadius: 12)
            NSGraphicsContext.saveGraphicsState()
            // 只在玻璃外侧投影，避免阴影色透进玻璃影响对比
            let outside = NSBezierPath(rect: bounds)
            outside.append(path)
            outside.windingRule = .evenOdd
            outside.addClip()
            let shadow = NSShadow()
            shadow.shadowColor = .black.withAlphaComponent(0.3)
            shadow.shadowBlurRadius = 10
            shadow.shadowOffset = NSSize(width: 0, height: -3)
            shadow.set()
            NSColor.black.setFill()
            path.fill()
            NSGraphicsContext.restoreGraphicsState()
        }
    }

    /// 玻璃内的迷你主面板：抽屉为横排卡片，悬浮为竖排列表
    private final class MiniPanel: NSView {
        var displayMode = DisplayMode.drawer {
            didSet { needsDisplay = true }
        }

        private static let tints: [NSColor] = [.systemBlue, .systemPurple, .systemGreen, .systemTeal]

        override func draw(_ dirtyRect: NSRect) {
            let barWidth = min(100, bounds.width - 20)
            NSColor.labelColor.withAlphaComponent(0.12).setFill()
            let bar = NSRect(x: bounds.midX - barWidth / 2, y: bounds.maxY - 20, width: barWidth, height: 12)
            NSBezierPath(roundedRect: bar, xRadius: 6, yRadius: 6).fill()
            switch displayMode {
            case .drawer: drawCards()
            case .floating: drawRows()
            }
        }

        private func drawCards() {
            let inset: CGFloat = 10
            let gap: CGFloat = 8
            let count = CGFloat(Self.tints.count)
            let width = (bounds.width - inset * 2 - gap * (count - 1)) / count
            let height = bounds.height - 38
            for (index, tint) in Self.tints.enumerated() {
                let rect = NSRect(x: inset + CGFloat(index) * (width + gap), y: 10, width: width, height: height)
                NSGraphicsContext.saveGraphicsState()
                NSBezierPath(roundedRect: rect, xRadius: 5, yRadius: 5).addClip()
                NSColor.textBackgroundColor.withAlphaComponent(0.9).setFill()
                rect.fill()
                tint.setFill()
                NSRect(x: rect.minX, y: rect.maxY - 9, width: rect.width, height: 9).fill()
                NSColor.tertiaryLabelColor.setFill()
                NSRect(x: rect.minX + 6, y: rect.minY + 17, width: rect.width - 12, height: 3).fill()
                NSRect(x: rect.minX + 6, y: rect.minY + 10, width: rect.width - 22, height: 3).fill()
                NSGraphicsContext.restoreGraphicsState()
            }
        }

        private func drawRows() {
            let inset: CGFloat = 8
            let height: CGFloat = 20
            let gap: CGFloat = 6
            for (index, tint) in Self.tints.prefix(3).enumerated() {
                let top = bounds.maxY - 28 - CGFloat(index + 1) * height - CGFloat(index) * gap
                let rect = NSRect(x: inset, y: top, width: bounds.width - inset * 2, height: height)
                NSColor.textBackgroundColor.withAlphaComponent(0.9).setFill()
                NSBezierPath(roundedRect: rect, xRadius: 5, yRadius: 5).fill()
                tint.setFill()
                let icon = NSRect(x: rect.minX + 4, y: rect.midY - 6, width: 12, height: 12)
                NSBezierPath(roundedRect: icon, xRadius: 4, yRadius: 4).fill()
                NSColor.tertiaryLabelColor.setFill()
                NSRect(x: icon.maxX + 6, y: rect.midY - 1.5, width: rect.maxX - icon.maxX - 12, height: 3).fill()
            }
        }
    }
}

#endif
