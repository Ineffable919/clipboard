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

    func isNoteField(at windowPoint: NSPoint) -> Bool {
        let point = convert(windowPoint, from: nil)
        guard let indexPath = indexPathForItem(at: point) else { return false }
        return (item(at: indexPath) as? CollectionViewItem)?.isNoteField(at: windowPoint) == true
    }

    /// 点击已单独选中卡片的标题时进入备注编辑；快速连点时第二下也算，避免落入双击粘贴
    private func beginNoteEditing(_ indexPath: IndexPath) -> Bool {
        guard let event = NSApp.currentEvent, event.type == .leftMouseUp,
            clickGesture.clickModifiers.isDisjoint(with: [.command, .shift, .option, .control]),
            selectionIndexPaths == [indexPath],
            let card = item(at: indexPath) as? CollectionViewItem
        else { return false }
        return card.beginNoteEditing(at: event.locationInWindow)
    }

    @objc private func handleClick(_ gesture: NSClickGestureRecognizer) {
        let indexPath = indexPathForItem(at: gesture.location(in: self))
        // 这两种情况下焦点属于备注输入框，不能交还给列表
        if let indexPath,
            isNoteField(at: gesture.location(in: nil)) || beginNoteEditing(indexPath)
        {
            return
        }
        defer { onInteractionFocus?() }
        guard let indexPath else { return }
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
