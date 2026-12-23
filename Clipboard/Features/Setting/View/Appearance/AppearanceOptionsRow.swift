//
//  AppearanceOptionsRow.swift
//  Clipboard
//
//  Created by crown on 2026/12/23
//

import AppKit
import SnapKit
import SwiftUI

/// 外观与窗口背景共用的缩略图单选行
struct AppearanceOptionsRow: NSViewRepresentable {
    private let label: LocalizedStringResource
    private let makeCards: () -> [Card]
    private let selection: Binding<Int>

    static func theme(selection: Binding<Int>) -> Self {
        Self(label: .appearanceModeLabel, makeCards: {
            [AppearanceMode.light, .dark, .system].map { mode in
                let preview = Preview()
                preview.mode = mode
                return Card(value: mode.rawValue, name: mode.title, preview: preview)
            }
        }, selection: selection)
    }

    @available(macOS 26.0, *)
    static func glass() -> Self {
        Self(label: .glassLabel, makeCards: {
            ClipGlassStyle.available.map { style in
                let preview = Preview()
                preview.installGlass(style)
                return Card(value: style.rawValue, name: style.title, preview: preview)
            }
        }, selection: Binding(
            get: { ClipGlassStyle.current.rawValue },
            set: { value in
                UserDefaults.standard.set(value, forKey: PrefKey.clipGlassStyle.rawValue)
                NotificationCenter.default.post(name: ClipGlassStyle.changed, object: nil)
            }
        ))
    }

    func makeNSView(context: Context) -> Row {
        let row = Row()
        let title = NSTextField(labelWithString: String(localized: label))
        row.addSubview(title)
        title.snp.makeConstraints { make in
            make.leading.equalToSuperview()
            make.top.equalToSuperview().inset(12)
            make.trailing.lessThanOrEqualTo(row.cards.snp.leading).offset(-8)
        }
        for card in makeCards() {
            card.target = row
            card.action = #selector(Row.choose(_:))
            row.cards.addArrangedSubview(card)
            card.snp.makeConstraints { make in
                make.height.equalToSuperview()
                make.width.equalTo(88).priority(.high)
            }
        }
        return row
    }

    func updateNSView(_ row: Row, context: Context) {
        row.selection = selection
        row.select(selection.wrappedValue)
    }

    final class Row: NSView {
        let cards = NSStackView()
        var selection: Binding<Int>?

        override init(frame frameRect: NSRect) {
            super.init(frame: frameRect)
            addSubview(cards)
            cards.distribution = .fillEqually
            cards.alignment = .height
            cards.spacing = 8
            cards.snp.makeConstraints { make in
                make.trailing.centerY.equalToSuperview()
                make.height.equalTo(76)
            }
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) {
            nil
        }

        func select(_ value: Int) {
            for case let button as NSButton in cards.arrangedSubviews {
                button.state = button.tag == value ? .on : .off
            }
        }

        @objc func choose(_ sender: NSButton) {
            select(sender.tag)
            selection?.wrappedValue = sender.tag
        }
    }

    private final class Card: NSButton {
        init(value: Int, name: LocalizedStringResource, preview: Preview) {
            super.init(frame: .zero)
            cell = FullWidthRadioCell()
            setButtonType(.radio)
            isBordered = false
            tag = value
            title = String(localized: name)
            setAccessibilityLabel(title)
            addSubview(preview)
            preview.snp.makeConstraints { make in
                make.top.leading.trailing.equalToSuperview().inset(4)
                make.bottom.equalToSuperview().inset(22)
            }
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) {
            nil
        }

        override func draw(_ dirtyRect: NSRect) {
            let selected = state == .on
            if selected || isHighlighted {
                let rect = NSRect(x: 1.5, y: 1.5, width: bounds.width - 3, height: bounds.height - 21)
                let ring = NSBezierPath(roundedRect: rect, xRadius: 9, yRadius: 9)
                NSColor.controlAccentColor.withAlphaComponent(selected ? 1 : 0.45).setStroke()
                ring.lineWidth = 2.5
                ring.stroke()
            }
            let caption = NSAttributedString(string: title, attributes: [
                .font: NSFont.systemFont(ofSize: 11, weight: selected ? .medium : .regular),
                .foregroundColor: selected ? NSColor.labelColor : NSColor.secondaryLabelColor
            ])
            caption.draw(at: NSPoint(x: (bounds.width - caption.size().width) / 2, y: bounds.height - 15))
        }
    }

    private final class Preview: NSView {
        var mode: AppearanceMode?

        override func hitTest(_ point: NSPoint) -> NSView? { nil }

        @available(macOS 26.0, *)
        func installGlass(_ style: ClipGlassStyle) {
            let glass = NSGlassEffectView()
            glass.cornerRadius = 6
            if style != .system { style.apply(to: glass) }
            let content = NSView()
            let sample = NSTextField(labelWithString: String(localized: .glassSample))
            sample.font = .systemFont(ofSize: 16, weight: .semibold)
            content.addSubview(sample)
            sample.snp.makeConstraints { $0.center.equalToSuperview() }
            glass.contentView = content
            addSubview(glass)
            glass.snp.makeConstraints { make in
                make.leading.trailing.equalToSuperview().inset(10)
                make.top.equalToSuperview().inset(13)
                make.bottom.equalToSuperview().inset(5)
            }
        }

        override func draw(_ dirtyRect: NSRect) {
            NSBezierPath(roundedRect: bounds, xRadius: 6, yRadius: 6).addClip()
            guard let mode else {
                drawApplePark()
                return
            }
            drawWallpaper()
            if mode == .system {
                NSGraphicsContext.saveGraphicsState()
                bounds.offsetBy(dx: -bounds.midX, dy: 0).clip()
                drawDesktop(dark: false)
                NSGraphicsContext.restoreGraphicsState()
                bounds.offsetBy(dx: bounds.midX, dy: 0).clip()
            }
            drawDesktop(dark: mode != .light)
        }

        private static let applePark = NSImage(resource: .applePark)

        private func drawApplePark() {
            let image = Self.applePark
            let scale = max(bounds.width / image.size.width, bounds.height / image.size.height)
            let width = image.size.width * scale
            let height = image.size.height * scale
            let frame = NSRect(x: bounds.midX - width / 2, y: bounds.midY - height / 2, width: width, height: height)
            image.draw(in: frame, from: .zero, operation: .sourceOver, fraction: 1,
                       respectFlipped: true, hints: [.interpolation: NSImageInterpolation.high.rawValue])
        }

        private func drawWallpaper() {
            let ink = NSColor(srgbRed: 0.06, green: 0.18, blue: 0.43, alpha: 1)
            let blue = NSColor(srgbRed: 0.15, green: 0.45, blue: 0.86, alpha: 1)
            let mist = NSColor(srgbRed: 0.77, green: 0.92, blue: 1, alpha: 1)
            NSGradient(colors: [blue, mist, .white])?.draw(in: bounds, angle: 60)

            let ridge = NSBezierPath()
            ridge.move(to: .zero)
            ridge.line(to: NSPoint(x: 0, y: 31))
            ridge.curve(to: NSPoint(x: 80, y: 45),
                        controlPoint1: NSPoint(x: 31, y: 7),
                        controlPoint2: NSPoint(x: 48, y: 51))
            ridge.line(to: NSPoint(x: 80, y: 0))
            ridge.close()
            NSGradient(colors: [ink, blue, mist])?.draw(in: ridge, angle: 35)

            let wave = NSBezierPath()
            wave.move(to: .zero)
            wave.curve(to: NSPoint(x: 80, y: 26),
                       controlPoint1: NSPoint(x: 36, y: 1),
                       controlPoint2: NSPoint(x: 48, y: 38))
            wave.line(to: NSPoint(x: 80, y: 0))
            wave.close()
            NSGradient(colors: [mist, blue, ink])?.draw(in: wave, angle: -30)
        }

        private func drawDesktop(dark: Bool) {
            if dark {
                NSColor.black.withAlphaComponent(0.5).setFill()
                bounds.fill()
            }
            let surface = NSColor(white: dark ? 0.13 : 1, alpha: 0.94)
            surface.setFill()
            NSBezierPath(roundedRect: NSRect(x: -6, y: 26, width: 49, height: 19), xRadius: 4, yRadius: 4).fill()
            NSColor.systemBlue.setFill()
            NSRect(x: 0, y: 32, width: 40, height: 6).fill()
            surface.setFill()
            NSBezierPath(roundedRect: NSRect(x: 17, y: -5, width: 80, height: 25), xRadius: 6, yRadius: 6).fill()
            for (index, color) in [NSColor.systemRed, .systemYellow, .systemGreen].enumerated() {
                color.setFill()
                NSBezierPath(ovalIn: NSRect(x: 24 + index * 8, y: 9, width: 5, height: 5)).fill()
            }
        }
    }
}
