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
        button.suffix = suffix.map { String(localized: $0) } ?? ""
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

    private let gap: CGFloat = 6
    private let box = NSSize(width: 16, height: 20)

    @objc func choose() {
        onSelect?(indexOfSelectedItem)
    }

    private func text(_ string: String) -> NSAttributedString {
        NSAttributedString(string: string, attributes: [
            .font: NSFont.systemFont(ofSize: NSFont.systemFontSize),
            .foregroundColor: NSColor.labelColor
        ])
    }

    private var caption: NSAttributedString { text(titleOfSelectedItem ?? "") }

    private var tail: NSAttributedString? { suffix.isEmpty ? nil : text(suffix) }

    private var tailWidth: CGFloat { tail.map { gap + ceil($0.size().width) } ?? 0 }

    override var intrinsicContentSize: NSSize {
        NSSize(width: ceil(caption.size().width) + gap + box.width + tailWidth, height: 20)
    }

    // 菜单在当前行下方右对齐弹出并留出间隙，避免遮挡当前内容；行的上下留白按 8pt 计算
    override func mouseDown(with event: NSEvent) {
        guard isEnabled, let menu else { return }
        menu.minimumWidth = bounds.width
        menu.update()
        let offset = Const.space8 + Const.space6
        let rowBottom = isFlipped ? bounds.maxY + offset : bounds.minY - offset
        highlight(true)
        menu.popUp(positioning: nil, at: NSPoint(x: bounds.maxX - menu.size.width, y: rowBottom), in: self)
        highlight(false)
    }

    override func draw(_ dirtyRect: NSRect) {
        let rect = NSRect(
            x: bounds.maxX - tailWidth - box.width, y: bounds.midY - box.height / 2,
            width: box.width, height: box.height
        )
        let title = caption
        title.draw(at: NSPoint(x: rect.minX - gap - title.size().width, y: bounds.midY - title.size().height / 2))
        if let tail {
            tail.draw(at: NSPoint(x: rect.maxX + gap, y: bounds.midY - tail.size().height / 2))
        }
        NSColor.labelColor.withAlphaComponent(isHighlighted ? 0.15 : 0.07).setFill()
        NSBezierPath(roundedRect: rect, xRadius: 5, yRadius: 5).fill()
        let symbol = NSImage(systemSymbolName: "chevron.up.chevron.down", accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: 9, weight: .semibold)
                .applying(.init(paletteColors: [.labelColor])))
        if let symbol {
            let size = symbol.size
            symbol.draw(in: NSRect(x: rect.midX - size.width / 2, y: rect.midY - size.height / 2,
                                   width: size.width, height: size.height),
                        from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
        }
    }
}
