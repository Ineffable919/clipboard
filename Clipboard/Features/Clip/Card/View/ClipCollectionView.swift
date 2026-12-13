//
//  ClipCollectionView.swift
//  Clipboard
//
//  Created by crown on 2026/4/11
//

import AppKit

final class ClipCollectionView: NSCollectionView {
    var onBecomeFirstResponder: (() -> Void)?
    var draggedItems: [PasteboardModel] = []
    var onDragMoved: ((_ screenPoint: NSPoint) -> Void)?
    var onDragEnded: ((_ screenPoint: NSPoint) -> Void)?
    var onShiftClick: ((_ indexPath: IndexPath) -> Void)?
    var onClick: ((_ indexPath: IndexPath) -> Void)?
    var onInteractionFocus: (() -> Void)?
    private(set) lazy var clickGesture = CollectionClickGestureRecognizer(
        target: self,
        action: #selector(handleClick(_:))
    )
    /// 拖拽插入线，由 +Drag 扩展使用
    let dropLine = CALayer()

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        clickGesture.delaysPrimaryMouseButtonEvents = false
        addGestureRecognizer(clickGesture)
    }

    @available(*, unavailable)
    required init?(coder _: NSCoder) {
        fatalError()
    }

    var handlesShiftSelection: Bool {
        guard onShiftClick != nil, let event = NSApp.currentEvent,
            [.leftMouseDown, .leftMouseDragged, .leftMouseUp].contains(
                event.type
            )
        else { return false }
        let modifiers = clickGesture.clickModifiers
        return modifiers.contains(.shift) && !modifiers.contains(.command)
    }

    var handlesClickSelection: Bool {
        guard let event = NSApp.currentEvent else { return false }
        switch event.type {
        case .leftMouseDown:
            return !event.modifierFlags.contains(.command)
        case .leftMouseDragged, .leftMouseUp:
            return !clickGesture.clickModifiers.contains(.command)
        default:
            return false
        }
    }

    @objc private func handleClick(_ gesture: NSClickGestureRecognizer) {
        defer { onInteractionFocus?() }
        guard let indexPath = indexPathForItem(at: gesture.location(in: self))
        else { return }
        let modifiers = clickGesture.clickModifiers
        if modifiers.contains(.shift), !modifiers.contains(.command) {
            onShiftClick?(indexPath)
        } else if !modifiers.contains(.command) {
            onClick?(indexPath)
        }
    }

    override func becomeFirstResponder() -> Bool {
        let result = super.becomeFirstResponder()
        if result {
            onBecomeFirstResponder?()
            if NSApp.currentEvent?.type == .keyDown {
                onInteractionFocus?()
            }
        }
        return result
    }

    override var acceptsFirstResponder: Bool {
        true
    }
}
