//
//  PreviewIconButton.swift
//  Clipboard
//
//  Created by crown on 2026/4/25
//
//  预览区域通用图标按钮（带 hover 背景效果）
//

import AppKit
import SnapKit

enum PreviewButtonStyle {
    case standard
    case toolbar

    var tint: NSColor {
        if self == .standard { return .controlTextColor }
        if #available(macOS 26, *) { return .labelColor }
        return .secondaryLabelColor
    }

    func background(isDark: Bool, pressed: Bool = false) -> NSColor {
        let color: NSColor = isDark ? .white : .black
        switch self {
        case .toolbar:
            return color.withAlphaComponent(pressed ? 0.15 : 0.05)
        case .standard:
            let alpha: CGFloat = pressed ? (isDark ? 0.14 : 0.10) : (isDark ? 0.08 : 0.06)
            return color.withAlphaComponent(alpha)
        }
    }
}

final class PreviewIconButton: NSView {
    var onAction: (() -> Void)?

    var isEnabled = true {
        didSet {
            guard isEnabled != oldValue else { return }
            imageView.contentTintColor = isEnabled ? style.tint : .secondaryLabelColor.withSystemEffect(.disabled)
            isHovering = isEnabled && pointerIsInside
            updateAppearance(animated: false)
            window?.invalidateCursorRects(for: self)
        }
    }

    private let style: PreviewButtonStyle
    private let imageView = NSImageView()
    private let backgroundLayer = CALayer()
    private var isHovering = false

    init(systemSymbol: String, accessibilityDescription: String? = nil, style: PreviewButtonStyle = .standard) {
        self.style = style
        super.init(frame: .zero)
        imageView.image = NSImage(
            systemSymbolName: systemSymbol,
            accessibilityDescription: accessibilityDescription
        )?.withSymbolConfiguration(.init(pointSize: 14, weight: .regular))
        imageView.contentTintColor = style.tint
        setup()
    }

    @available(*, unavailable)
    required init?(coder _: NSCoder) {
        fatalError()
    }

    func updateSymbol(_ name: String, accessibilityDescription: String? = nil) {
        imageView.image = NSImage(
            systemSymbolName: name,
            accessibilityDescription: accessibilityDescription
        )?.withSymbolConfiguration(.init(pointSize: 14, weight: .regular))
    }

    private func setup() {
        wantsLayer = true
        // Keep visibleRect-based tracking and cursor updates within the button.
        clipsToBounds = true
        backgroundLayer.cornerRadius = Const.btnRadius
        backgroundLayer.cornerCurve = .continuous
        layer?.insertSublayer(backgroundLayer, at: 0)

        addSubview(imageView)
        imageView.snp.makeConstraints { make in
            make.center.equalToSuperview()
            make.width.height.equalTo(16)
        }
        snp.makeConstraints { make in
            make.width.height.equalTo(24)
        }
        addTrackingArea(NSTrackingArea(
            rect: .zero,
            options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
            owner: self,
            userInfo: nil
        ))
        updateAppearance(animated: false)
    }

    override var acceptsFirstResponder: Bool {
        false
    }

    override func layout() {
        super.layout()
        backgroundLayer.frame = bounds
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        updateAppearance(animated: false)
    }

    private func updateAppearance(animated: Bool) {
        let isDark = effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        let bgColor: NSColor = isHovering ? style.background(isDark: isDark) : .clear

        if animated {
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.12
                ctx.allowsImplicitAnimation = true
                backgroundLayer.backgroundColor = bgColor.cgColor
            }
        } else {
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            backgroundLayer.backgroundColor = bgColor.cgColor
            CATransaction.commit()
        }
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        let hovering = isEnabled && pointerIsInside
        guard isHovering != hovering else { return }
        isHovering = hovering
        updateAppearance(animated: false)
    }

    override func resetCursorRects() {
        super.resetCursorRects()
        guard isEnabled else { return }
        addCursorRect(visibleRect, cursor: .pointingHand)
    }

    private var pointerIsInside: Bool {
        guard let window, window.isVisible, !isHiddenOrHasHiddenAncestor else { return false }
        return visibleRect.contains(convert(window.mouseLocationOutsideOfEventStream, from: nil))
    }

    override func mouseEntered(with _: NSEvent) {
        guard isEnabled else { return }
        isHovering = pointerIsInside
        updateAppearance(animated: true)
    }

    override func mouseExited(with _: NSEvent) {
        isHovering = false
        updateAppearance(animated: true)
    }

    override var mouseDownCanMoveWindow: Bool { false }

    override func mouseDown(with event: NSEvent) {
        guard isEnabled else { return super.mouseDown(with: event) }
        let isDark = effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        let pressedColor = style.background(isDark: isDark, pressed: true)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        backgroundLayer.backgroundColor = pressedColor.cgColor
        CATransaction.commit()
        super.mouseDown(with: event)
    }

    override func mouseUp(with event: NSEvent) {
        let loc = convert(event.locationInWindow, from: nil)
        if isEnabled, bounds.contains(loc) {
            onAction?()
        }
        isHovering = isEnabled && pointerIsInside
        updateAppearance(animated: false)
        super.mouseUp(with: event)
    }
}
