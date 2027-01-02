//
//  AppearanceOptionsRow.swift
//  Clipboard
//
//  Created by crown on 2026/12/23
//

import AppKit
import SnapKit
import SwiftUI

/// 外观模式的缩略图单选行
struct AppearanceOptionsRow: NSViewRepresentable {
    private let label: LocalizedStringResource
    private let makeCards: () -> [Card]
    private let selection: Binding<Int>

    static func theme(selection: Binding<Int>) -> Self {
        Self(label: "appearanceModeLabel", makeCards: {
            [AppearanceMode.light, .dark, .system].map { mode in
                Card(value: mode.rawValue, name: mode.title, preview: Preview(mode: mode))
            }
        }, selection: selection)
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
                make.width.equalTo(Row.cardWidth).priority(.high)
            }
        }
        return row
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView: Row, context: Context) -> CGSize? {
        CGSize(width: proposal.width ?? nsView.fittingSize.width, height: Row.height)
    }

    func updateNSView(_ row: Row, context: Context) {
        row.selection = selection
        row.select(selection.wrappedValue)
    }

    final class Row: NSView {
        /// 缩略图 67×44，与系统设置外观缩略图比例一致
        static let cardWidth: CGFloat = 75
        static let cardHeight: CGFloat = 70
        static let spacing: CGFloat = 7
        static let height = cardHeight + 16

        let cards = NSStackView()
        var selection: Binding<Int>?

        override init(frame frameRect: NSRect) {
            super.init(frame: frameRect)
            addSubview(cards)
            cards.distribution = .fillEqually
            cards.alignment = .height
            cards.spacing = Self.spacing
            cards.snp.makeConstraints { make in
                make.trailing.centerY.equalToSuperview()
                make.height.equalTo(Self.cardHeight)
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
        private let preview: Preview

        init(value: Int, name: LocalizedStringResource, preview: Preview) {
            self.preview = preview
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
            let thumbnail = preview.frame
            if selected || isHighlighted {
                let rect = thumbnail.insetBy(dx: -2, dy: -2)
                let ring = NSBezierPath(roundedRect: rect, xRadius: 7, yRadius: 7)
                NSColor.controlAccentColor.withAlphaComponent(selected ? 1 : 0.45).setStroke()
                ring.lineWidth = 3
                ring.stroke()
            } else {
                NSGraphicsContext.saveGraphicsState()
                let shadow = NSShadow()
                shadow.shadowBlurRadius = 3.5
                shadow.shadowColor = .black.withAlphaComponent(0.35)
                shadow.set()
                NSColor.black.setFill()
                NSBezierPath(roundedRect: thumbnail, xRadius: 5, yRadius: 5).fill()
                NSGraphicsContext.restoreGraphicsState()
            }
            let caption = NSAttributedString(string: title, attributes: [
                .font: NSFont.systemFont(ofSize: 11, weight: selected ? .semibold : .regular),
                .foregroundColor: selected ? NSColor.labelColor : NSColor.secondaryLabelColor
            ])
            caption.draw(at: NSPoint(x: (bounds.width - caption.size().width) / 2, y: bounds.height - 17.5))
        }
    }

    private final class Preview: NSView {
        private let mode: AppearanceMode

        init(mode: AppearanceMode) {
            self.mode = mode
            super.init(frame: .zero)
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) {
            nil
        }

        override func hitTest(_ point: NSPoint) -> NSView? { nil }

        override func draw(_ dirtyRect: NSRect) {
            NSBezierPath(roundedRect: bounds, xRadius: 5, yRadius: 5).addClip()
            let transform = NSAffineTransform()
            transform.scaleX(by: bounds.width / 134, yBy: bounds.height / 88)
            transform.concat()
            drawDesktop(dark: mode == .dark)
            if mode == .system {
                NSRect(x: 67, y: 0, width: 67, height: 88).clip()
                let translation = NSAffineTransform()
                translation.translateX(by: 67, yBy: 0)
                translation.concat()
                drawDesktop(dark: true)
            }
        }

        private func drawDesktop(dark: Bool) {
            drawWallpaper(dark: dark)
            NSColor.white.withAlphaComponent(0.25).setFill()
            NSBezierPath(ovalIn: NSRect(x: 3, y: 71, width: 14, height: 14)).fill()
            let logo = NSAttributedString(string: "", attributes: [
                .font: NSFont.systemFont(ofSize: 7), .foregroundColor: NSColor.white
            ])
            logo.draw(at: NSPoint(x: 7, y: 74))

            NSGraphicsContext.saveGraphicsState()
            let shadow = NSShadow()
            shadow.shadowBlurRadius = 8
            shadow.shadowColor = .black.withAlphaComponent(0.7)
            shadow.set()
            let menu = NSRect(x: 3, y: 47, width: 76, height: 26)
            color(dark ? 0x151d69 : 0xa6cdef).setFill()
            NSBezierPath(roundedRect: menu, xRadius: 5, yRadius: 5).fill()
            let window = NSRect(x: mode == .system ? 10 : 32, y: -12, width: 116, height: 53)
            color(dark ? 0x101427 : 0xe3e8ef).setFill()
            NSBezierPath(roundedRect: window, xRadius: 19, yRadius: 19).fill()
            NSGraphicsContext.restoreGraphicsState()

            color(dark ? 0x007aff : 0x0084ff).setFill()
            let highlight = NSRect(x: menu.minX + 4, y: 59, width: 68, height: 10)
            NSBezierPath(roundedRect: highlight, xRadius: 2, yRadius: 2).fill()
            let content = window.insetBy(dx: 5, dy: 5)
            color(dark ? 0x050913 : 0xf6f7f8).setFill()
            NSBezierPath(roundedRect: content, xRadius: 14, yRadius: 14).fill()
            let lights = dark ? [0xec6055, 0xe1ab00, 0x00b327] : [0xff756c, 0xffc600, 0x16ce34]
            for (index, tint) in lights.enumerated() {
                color(tint).setFill()
                let left = window.minX + 18 + CGFloat(index * 20)
                NSBezierPath(ovalIn: NSRect(x: left, y: 11, width: 12, height: 12)).fill()
            }
        }

        private func drawWallpaper(dark: Bool) {
            let colors = dark
                ? [0x39299d, 0x473ab4, 0x6479d6, 0x002890, 0x000639, 0x426ccc, 0x003996, 0x3755bc]
                : [0xd0c9be, 0xc2bfb9, 0x99d3df, 0x0074cd, 0x003e9c, 0x89cce3, 0x318ad9, 0xa3c8db]
            let canvas = NSRect(x: 0, y: 0, width: 134, height: 88)
            NSGradient(colors: colors.map(color))?.draw(in: canvas, angle: -69)
            let wave = NSBezierPath()
            wave.move(to: NSPoint(x: 0, y: 23))
            wave.curve(to: NSPoint(x: 134, y: 74),
                       controlPoint1: NSPoint(x: 54, y: 49),
                       controlPoint2: NSPoint(x: 78, y: 72))
            wave.line(to: NSPoint(x: 134, y: 0))
            wave.line(to: .zero)
            wave.close()
            let tones = dark
                ? [0x000522, 0x436bc4, 0x003c9e, 0x00001e, 0x3b5dbc, 0x5264bb]
                : [0x0357a8, 0x88c4e5, 0x3c84c2, 0x0041a2, 0x9bc0d5, 0x71a3cb]
            NSGradient(colors: tones.map(color))?.draw(in: wave, angle: -70)

            let ridge = NSBezierPath()
            ridge.move(to: NSPoint(x: 0, y: 23))
            ridge.line(to: NSPoint(x: 66, y: 88))
            color(dark ? 0x293bbb : 0x568bd4).setStroke()
            ridge.stroke()
        }

        private func color(_ rgb: Int) -> NSColor {
            NSColor(
                srgbRed: CGFloat(rgb >> 16) / 255,
                green: CGFloat((rgb >> 8) & 255) / 255,
                blue: CGFloat(rgb & 255) / 255,
                alpha: 1
            )
        }
    }
}
