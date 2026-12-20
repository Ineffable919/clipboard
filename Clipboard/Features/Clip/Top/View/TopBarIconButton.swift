//
//  TopBarIconButton.swift
//  Clipboard
//
//  Created by crown on 2026/4/9
//

import AppKit
import SnapKit
import SwiftUI

final class TopBarIconButton: NSView {
    // MARK: - Properties

    private let backgroundLayer = CALayer()
    private let imageView = NSImageView()
    private let badgeDot = NSView()
    private let compact: Bool
    private let style: HeaderStyle
    private var isMainToolbarButton: Bool { style == .mainPanel && !compact }
    private var isPressed = false
    private var isHovering = false

    var isActive: Bool = false {
        didSet { updateAppearance(animated: false) }
    }

    var showBadge: Bool = false {
        didSet {
            guard showBadge != oldValue else { return }
            badgeDot.isHidden = !showBadge
        }
    }

    var action: (() -> Void)?

    // MARK: - Init

    init(symbolName: String, pointSize: CGFloat = 15, compact: Bool = false, style: HeaderStyle = .floating) {
        self.compact = compact
        self.style = style
        super.init(frame: .zero)
        setup(symbolName: symbolName, pointSize: pointSize)
    }

    @available(*, unavailable)
    required init?(coder _: NSCoder) {
        fatalError()
    }

    // MARK: - Setup

    private func setup(symbolName: String, pointSize: CGFloat) {
        wantsLayer = true

        backgroundLayer.masksToBounds = true
        layer?.addSublayer(backgroundLayer)

        let symConfig: NSImage.SymbolConfiguration = isMainToolbarButton
            ? .init(textStyle: .title2)
            : .init(pointSize: pointSize, weight: .regular)
        imageView.image = NSImage(
            systemSymbolName: symbolName,
            accessibilityDescription: nil
        )?.withSymbolConfiguration(symConfig)
        imageView.imageScaling = .scaleProportionallyDown
        addSubview(imageView)

        imageView.snp.makeConstraints { make in
            make.center.equalToSuperview()
        }
        snp.makeConstraints { make in
            let defaultDiameter = isMainToolbarButton ? 32 : 30
            make.width.height.equalTo(compact ? 24 : defaultDiameter)
        }

        badgeDot.wantsLayer = true
        badgeDot.layer?.cornerRadius = 3.5
        badgeDot.layer?.backgroundColor = NSColor.systemRed.cgColor
        badgeDot.isHidden = true
        addSubview(badgeDot)
        badgeDot.snp.makeConstraints { make in
            make.width.height.equalTo(7)
            make.top.equalToSuperview().offset(-2)
            make.trailing.equalToSuperview().offset(2)
        }

        let area = NSTrackingArea(
            rect: .zero,
            options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)

        let click = HeaderClickGestureRecognizer(
            target: self,
            action: #selector(handleClick)
        )
        if style == .mainPanel {
            click.onPressChange = { [weak self] pressed in
                self?.isPressed = pressed
                self?.updateAppearance(animated: false)
            }
        }
        addGestureRecognizer(click)

        updateAppearance(animated: false)
    }

    // MARK: - Appearance

    private func updateAppearance(animated: Bool) {
        imageView.contentTintColor = .labelColor

        var resolvedBackgroundColor: CGColor = .clear
        effectiveAppearance.performAsCurrentDrawingAppearance {
            resolvedBackgroundColor = backgroundColor().cgColor
        }

        if animated {
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.1
                ctx.allowsImplicitAnimation = true
                backgroundLayer.backgroundColor = resolvedBackgroundColor
            }
        } else {
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            backgroundLayer.backgroundColor = resolvedBackgroundColor
            CATransaction.commit()
        }
    }

    private func backgroundColor() -> NSColor {
        if style == .mainPanel {
            let isDark = effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            let state: HeaderHighlight = isPressed || isActive ? .pressed : (isHovering ? .hover : .none)
            return state.color(isDark: isDark)
        }
        guard isHovering || isActive else { return .clear }

        let isDark =
            effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        guard isDark else {
            return .labelColor.withAlphaComponent(isActive ? 0.16 : 0.06)
        }

        let isFrostedGlass: Bool = {
            if #available(macOS 26, *) {
                return false
            }
            return true
        }()

        return isFrostedGlass
            ? NSColor(white: 1.0, alpha: isActive ? 0.22 : 0.10)
            : .quaternaryLabelColor.withAlphaComponent(isActive ? 0.16 : 0.06)
    }

    // MARK: - Layout

    override func layout() {
        super.layout()
        backgroundLayer.frame = bounds
        if #available(macOS 26.0, *) {
            backgroundLayer.cornerRadius = compact || isMainToolbarButton ? bounds.height / 2 : Const.radius
        } else {
            backgroundLayer.cornerRadius = isMainToolbarButton ? 6 : Const.radius
        }
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window == nil, isPressed {
            isPressed = false
            updateAppearance(animated: false)
        }
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        updateAppearance(animated: false)
    }

    // MARK: - Mouse

    override func mouseEntered(with _: NSEvent) {
        isHovering = true
        updateAppearance(animated: true)
    }

    override func mouseExited(with _: NSEvent) {
        isHovering = false
        updateAppearance(animated: true)
    }

    // MARK: - Action

    @objc private func handleClick() {
        action?()
        if let window {
            isHovering = bounds.contains(convert(window.mouseLocationOutsideOfEventStream, from: nil))
            updateAppearance(animated: false)
        }
    }

    override func accessibilityPerformPress() -> Bool {
        handleClick()
        return true
    }
}
