//
//  SettingMenu.swift
//  Clipboard
//
//  Created by crown on 2026/12/23
//

import AppKit
import SwiftUI

/// 保留系统弹出菜单的交互，仅定制收起时的选项和箭头
struct SettingMenu<Option: Equatable>: NSViewRepresentable {
    let label: LocalizedStringResource
    let options: [Option]
    let title: (Option) -> LocalizedStringResource
    var suffix: LocalizedStringResource?
    @Binding var selection: Option

    func makeNSView(context: Context) -> SettingPopUp {
        let button = SettingPopUp(frame: .zero, pullsDown: false)
        button.isBordered = false
        button.setAccessibilityLabel(String(localized: label))
        button.addItems(withTitles: options.map { String(localized: title($0)) })
        button.suffix = suffix.map { " " + String(localized: $0) } ?? ""
        button.target = button
        button.action = #selector(SettingPopUp.choose)
        return button
    }

    func updateNSView(_ button: SettingPopUp, context: Context) {
        button.onSelect = { index in
            guard options.indices.contains(index) else { return }
            selection = options[index]
        }
        if let index = options.firstIndex(of: selection) {
            button.selectItem(at: index)
            button.invalidateIntrinsicContentSize()
            button.needsDisplay = true
        }
    }
}

final class SettingPopUp: NSPopUpButton {
    var suffix = ""
    var onSelect: ((Int) -> Void)?

    @objc func choose() {
        onSelect?(indexOfSelectedItem)
    }

    private var caption: NSAttributedString {
        NSAttributedString(string: (titleOfSelectedItem ?? "") + suffix, attributes: [
            .font: NSFont.systemFont(ofSize: NSFont.systemFontSize),
            .foregroundColor: NSColor.labelColor
        ])
    }

    override var intrinsicContentSize: NSSize {
        NSSize(width: ceil(caption.size().width) + 32, height: 20)
    }

    override func draw(_ dirtyRect: NSRect) {
        let text = caption
        text.draw(at: NSPoint(x: bounds.maxX - 32 - text.size().width, y: bounds.midY - text.size().height / 2))
        let circle = NSRect(x: bounds.maxX - 20, y: bounds.midY - 10, width: 20, height: 20)
        NSColor.labelColor.withAlphaComponent(isHighlighted ? 0.15 : 0.07).setFill()
        NSBezierPath(ovalIn: circle).fill()
        let symbol = NSImage(systemSymbolName: "chevron.up.chevron.down", accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: 10, weight: .semibold)
                .applying(.init(paletteColors: [.labelColor])))
        if let symbol {
            let size = symbol.size
            symbol.draw(in: NSRect(x: circle.midX - size.width / 2, y: circle.midY - size.height / 2,
                                   width: size.width, height: size.height),
                        from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
        }
    }
}
