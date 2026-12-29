//
//  GlassTintView.swift
//  Clipboard
//
//  Created by crown on 2026/12/29
//

import AppKit

/// 铺在玻璃内容最底层的窗口底色，透明度由 ClipGlassStyle 决定
final class GlassTintView: NSView {
    /// 为空时跟随用户设置，设置预览传入固定档位
    var style: ClipGlassStyle? {
        didSet { needsDisplay = true }
    }

    var cornerRadius: CGFloat = 0 {
        didSet { needsDisplay = true }
    }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        NotificationCenter.default.addObserver(
            self, selector: #selector(styleChanged), name: ClipGlassStyle.changed, object: nil
        )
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

    @objc private func styleChanged() {
        if style == nil { needsDisplay = true }
    }

    override func draw(_ dirtyRect: NSRect) {
        let opacity = (style ?? .current).opacity
        guard opacity > 0 else { return }
        NSColor.windowBackgroundColor.withAlphaComponent(opacity).setFill()
        NSBezierPath(roundedRect: bounds, xRadius: cornerRadius, yRadius: cornerRadius).fill()
    }
}
