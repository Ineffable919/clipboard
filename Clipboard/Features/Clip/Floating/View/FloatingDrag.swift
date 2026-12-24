//
//  FloatingDrag.swift
//  Clipboard
//
//  Created by crown on 2026/12/24
//

import AppKit

@MainActor
final class FloatingDrag {
    let preview = DragPreview()
    let items: [PasteboardModel]
    let revision: Int
    var pending = false
    var insertion: Int?
    private let rows: IndexSet

    init(items: [PasteboardModel], paths: Set<IndexPath>, revision: Int) {
        self.items = items
        self.revision = revision
        rows = IndexSet(paths.map(\.item))
    }

    func arrange(_ view: NSView, row: Int, stride: CGFloat, animated: Bool) {
        let moved = rows.contains(row)
        view.alphaValue = moved && (preview.isVisible || (items.count > 1 && insertion != nil)) ? 0 : 1
        var shift = 0
        if let insertion, !moved {
            // 用原始行号计算位移，避免让位动画改变落点
            shift = (row >= insertion ? rows.count : 0) - rows.count(in: 0..<row)
        }
        Self.shift(view, by: CGFloat(shift) * stride, animated: animated)
    }

    static func shift(_ view: NSView, by offset: CGFloat, animated: Bool) {
        guard let layer = view.layer else { return }
        let key = "transform.translation.y"
        let start = layer.presentation()?.transform.m42 ?? layer.transform.m42
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer.setValue(offset, forKeyPath: key)
        layer.removeAnimation(forKey: key)
        if animated, start != offset, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            let animation = CABasicAnimation(keyPath: key)
            animation.fromValue = start
            animation.toValue = offset
            animation.duration = DragPreview.shiftDuration
            animation.timingFunction = DragPreview.shiftTiming
            layer.add(animation, forKey: key)
        }
        CATransaction.commit()
    }
}
