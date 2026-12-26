//
//  PreviewDragView.swift
//  Clipboard
//
//  Created by crown on 2026/12/26
//
//  预览根视图：内容区和按钮以外的位置均可拖动
//

import AppKit

final class PreviewDragView: NSView {
    var onDrag: (() -> Void)?
    /// 内容区留给文字选择和网页交互
    weak var excludedView: NSView?

    private var dragStart: NSPoint?

    override var mouseDownCanMoveWindow: Bool { false }

    override func mouseDown(with event: NSEvent) {
        let hit = hitTest(superview?.convert(event.locationInWindow, from: nil) ?? .zero)
        guard let hit, canDrag(from: hit) else {
            dragStart = nil
            return super.mouseDown(with: event)
        }
        dragStart = event.locationInWindow
    }

    override func mouseDragged(with event: NSEvent) {
        guard let start = dragStart,
            hypot(event.locationInWindow.x - start.x, event.locationInWindow.y - start.y) > 3
        else { return }
        dragStart = nil
        onDrag?()
    }

    private func canDrag(from hit: NSView) -> Bool {
        if let excludedView, hit.isDescendant(of: excludedView) { return false }
        return !sequence(first: hit, next: \.superview).contains {
            $0 is NSButton || $0 is PreviewPillButton || $0 is PreviewIconButton || $0 is PinChipButton
        }
    }
}
