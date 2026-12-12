//
//  CollectionClickGestureRecognizer.swift
//  Clipboard
//
//  Created by crown on 2026/10/2
//

import AppKit

final class CollectionClickGestureRecognizer: NSClickGestureRecognizer {
    private(set) var clickModifiers: NSEvent.ModifierFlags = []
    var prepareDrag: ((NSEvent) -> ((NSEvent) -> Void)?)?
    private var drag: ((NSEvent) -> Void)?
    private var dragOrigin = NSPoint.zero

    override func mouseDown(with event: NSEvent) {
        clickModifiers = event.modifierFlags
        if event.clickCount == 1, !clickModifiers.contains(.control) {
            drag = prepareDrag?(event)
            dragOrigin = event.locationInWindow
        }
        super.mouseDown(with: event)
    }

    override func mouseDragged(with event: NSEvent) {
        guard let drag else {
            super.mouseDragged(with: event)
            return
        }
        let point = event.locationInWindow
        guard hypot(point.x - dragOrigin.x, point.y - dragOrigin.y) > 3
        else { return }
        state = .failed
        drag(event)
    }

    override func reset() {
        super.reset()
        drag = nil
    }

    // 与列表原生的选择和拖动手势同时识别
    override func canPrevent(_: NSGestureRecognizer) -> Bool {
        false
    }

    override func canBePrevented(by _: NSGestureRecognizer) -> Bool {
        false
    }
}
