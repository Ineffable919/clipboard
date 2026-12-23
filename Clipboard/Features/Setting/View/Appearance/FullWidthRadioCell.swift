//
//  FullWidthRadioCell.swift
//  Clipboard
//
//  Created by crown on 2026/12/23
//

import AppKit

// 原生单选按钮仅跟踪圆点与标题，自绘按钮需要覆盖整个区域
final class FullWidthRadioCell: NSButtonCell {
    override func hitTest(for event: NSEvent, in cellFrame: NSRect, of controlView: NSView) -> NSCell.HitResult {
        let point = controlView.convert(event.locationInWindow, from: nil)
        guard isEnabled, cellFrame.contains(point) else { return [] }
        return [.contentArea, .trackableArea]
    }
}
