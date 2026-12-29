//
//  ClipMainViewController+KeyEvent.swift
//  Clipboard
//
//  Created by crown on 2025/9/13
//

import AppKit
import Combine

// MARK: - Keyboard Events

extension ClipMainViewController: NSGestureRecognizerDelegate {
    func gestureRecognizer(
        _: NSGestureRecognizer,
        shouldAttemptToRecognizeWith event: NSEvent
    ) -> Bool {
        guard
            let hitView = view.window?.contentView?
                .hitTest(event.locationInWindow)
        else {
            return true
        }
        if hitView.isDescendant(of: collectionView) {
            return false
        }

        if hitView.isDescendant(of: topBarView) {
            return hitView === topBarView
        }

        if hitView is NSControl {
            return false
        }

        return true
    }
}

extension ClipMainViewController {
    func keyDownEvent(_ event: NSEvent) -> NSEvent? {
        // 按键全部交给备注输入框，回车和 Esc 由其代理处理以兼容输入法
        if focusRegion == .noteEditing { return event }

        if focusRegion == .popover || focusRegion == .chipEditing {
            return handleFocusedKeyEvent(event)
        }

        if focusRegion == .collection, StackKeys.handle(event) { return nil }

        if focusRegion == .collection, let index = handleQuickPasteShortcut(event) {
            performQuickPaste(at: index)
            return nil
        }

        if KeyCode.shouldTriggerSearch(for: event),
            !topBarView.searchField.isFirstResponder,
            focusRegion == .collection
        {
            if let characters = event.characters, !characters.isEmpty {
                topBarView.activateSearch(with: characters)
            }
            setFocusRegion(.search)
            return nil
        }

        if handleChipTab(event) {
            return nil
        }

        if handleUndoShortcut(event) {
            return nil
        }

        if event.modifierFlags.contains(.command) {
            return handleCommandKeyEvent(event)
        }

        return handleActionKeyEvent(event)
    }

    /// 搜索框内的 ⌘Z 交给文本撤销
    private func handleUndoShortcut(_ event: NSEvent) -> Bool {
        let modifiers = event.modifierFlags.intersection([.command, .option, .control, .shift])
        guard focusRegion == .collection, modifiers == .command, event.keyCode == KeyCode.keyZ,
            !event.isARepeat, PasteDataStore.main.canUndoDelete.value
        else { return false }
        PasteDataStore.main.undoDeletion()
        return true
    }

    private func handleFocusedKeyEvent(_ event: NSEvent) -> NSEvent? {
        if focusRegion == .popover {
            if event.keyCode == KeyCode.escape {
                closePreviewPopover()
                return nil
            }
            return event
        }

        switch event.keyCode {
        case KeyCode.escape:
            topBarView.cancelKeyboardEditing()
            setFocusRegion(.collection)
            return nil
        case KeyCode.return:
            topBarView.commitKeyboardEditing()
            setFocusRegion(.collection)
            return nil
        default:
            return event
        }
    }

    private func handleActionKeyEvent(_ event: NSEvent) -> NSEvent? {
        switch event.keyCode {
        case KeyCode.leftArrow, KeyCode.rightArrow:
            return arrowKeyDown(event)
        case KeyCode.escape:
            return escapeKeyDown(event)
        case KeyCode.delete:
            return deleteKeyDown(event)
        case KeyCode.return:
            return returnKeyDown(event)
        case KeyCode.space:
            return spaceKeyDown(event)
        default:
            return event
        }
    }

    private func arrowKeyDown(_ event: NSEvent) -> NSEvent? {
        guard focusRegion == .collection,
            event.modifierFlags.isDisjoint(with: [.command, .option, .control, .shift])
        else { return event }
        guard displayedItemCount > 0 else { return nil }

        scrollView.beginKeyboardScroll(keyCode: event.keyCode)

        let movesRight = event.keyCode == KeyCode.rightArrow
        let selected = collectionView.selectionIndexPaths
        let anchor = (movesRight ? selected.max() : selected.min()) ?? selectIndexPath
        let next = min(max(anchor.item + (movesRight ? 1 : -1), 0), displayedItemCount - 1)
        if next == anchor.item {
            NSSound.beep()
        }
        // 预览跟随时先把目标卡片滚入视野，再移动预览锚点
        resetSelectIndex(
            IndexPath(item: next, section: 0),
            animated: true
        )
        let followsSelection = previewPopover?.isShown == true
        if followsSelection, next != anchor.item {
            retargetPreviewToSelection()
        }
        return nil
    }

    private func escapeKeyDown(_: NSEvent) -> NSEvent? {
        if previewPopover?.isShown == true {
            closePreviewPopover()
            return nil
        }
        let field = topBarView.searchField
        if topBarView.dismissFilterPopover() {
            return nil
        }
        if field.isFirstResponder {
            if field.suggestionWindow.isVisible {
                field.hideSuggestions()
                return nil
            }
            if topVM.hasInput {
                field.clearAllContent()
            } else {
                topBarView.deactivateSearch()
                view.window?.makeFirstResponder(collectionView)
                setFocusRegion(.collection)
            }
        } else {
            WindowManager.shared.toggleWindow()
        }
        return nil
    }

    private func spaceKeyDown(_ event: NSEvent) -> NSEvent? {
        guard focusRegion == .collection else { return event }

        guard let item = displayedModel(at: selectIndexPath) else { return nil }
        preview(item)
        return nil
    }

    private func deleteKeyDown(_ event: NSEvent) -> NSEvent? {
        guard focusRegion == .collection else { return event }

        let items = selectedModels
        if items.count > 1 {
            guard confirmDelete() else { return nil }
            let minIndex =
                collectionView.selectionIndexPaths.map(\.item).min()
                ?? selectIndexPath.item
            let countAfterDelete = displayedItemCount - items.count
            if countAfterDelete > 0 {
                let newItem = min(minIndex, countAfterDelete - 1)
                selectIndexPath = IndexPath(item: newItem, section: 0)
            }
            cardVM.deleteMultiple(items)
            return nil
        }

        guard let item = displayedModel(at: selectIndexPath) else { return nil }
        delete(item, indexPath: selectIndexPath)
        return nil
    }

    private func returnKeyDown(_ event: NSEvent) -> NSEvent? {
        guard focusRegion == .collection else { return event }
        guard !event.isARepeat, WindowManager.shared.isVisible else { return nil }
        let items = selectedModels
        guard !items.isEmpty else { return nil }
        ClipActionService.shared.pasteMultiple(
            items,
            isAttribute: !hasPlainTextModifier(event),
            checkPermissions: PasteUserDefaults.pasteDirect,
            showTip: !PasteUserDefaults.pasteDirect
        )
        return nil
    }

    private func hasPlainTextModifier(_ event: NSEvent) -> Bool {
        KeyCode.hasModifier(
            event,
            modifierIndex: PasteUserDefaults.plainTextModifier
        )
    }

    private func handleCommandKeyEvent(_ event: NSEvent) -> NSEvent? {
        guard
            event.modifierFlags.isDisjoint(with: [
                .option, .control, .shift
            ])
        else {
            return event
        }

        if event.keyCode == KeyCode.keyF,
            let window = event.window,
            window === view.window || window === topBarView.filterPopover?.contentViewController?.view.window
        {
            guard !event.isARepeat else { return nil }
            if !topBarView.isSearching {
                topBarView.activateSearch()
            } else if focusRegion == .collection {
                view.window?.makeFirstResponder(topBarView.searchField.tokenTextView)
            } else {
                topBarView.togglePopover()
            }
            return nil
        }

        guard focusRegion == .collection else { return event }

        switch event.keyCode {
        case KeyCode.keyA:
            collectionView.selectAll(nil)
            updateSelectedItemBorder()
            return nil

        case KeyCode.keyC:
            return handleCopy()

        case KeyCode.keyE:
            return handleEdit()

        default:
            return event
        }
    }

    private func handleCopy() -> NSEvent? {
        let items = selectedModels
        guard !items.isEmpty else { return nil }
        if items.count == 1 {
            copy(items[0])
        } else {
            ClipActionService.shared.copyMultiple(items)
            WindowManager.shared.toggleWindow()
        }
        return nil
    }

    private func handleEdit() -> NSEvent? {
        guard let item = displayedModel(at: selectIndexPath) else { return nil }
        edit(item)
        return nil
    }

    private func handleChipTab(_ event: NSEvent) -> Bool {
        guard focusRegion == .collection else { return false }

        let relevantModifiers: NSEvent.ModifierFlags = [
            .command, .option, .control, .shift
        ]
        let eventModifiers = event.modifierFlags.intersection(relevantModifiers)

        if let previousTabInfo = HotKeyManager.shared.getHotKey(key: "previous_tab"),
            previousTabInfo.isEnabled,
            event.keyCode == previousTabInfo.shortcut.keyCode,
            eventModifiers == previousTabInfo.shortcut.modifiers.intersection(relevantModifiers)
        {
            topVM.selectPreviousChip()
            topBarView.updateChipSelection()
            return true
        }

        if let nextTabInfo = HotKeyManager.shared.getHotKey(key: "next_tab"),
            nextTabInfo.isEnabled,
            event.keyCode == nextTabInfo.shortcut.keyCode,
            eventModifiers == nextTabInfo.shortcut.modifiers.intersection(relevantModifiers)
        {
            topVM.selectNextChip()
            topBarView.updateChipSelection()
            return true
        }

        return false
    }
}
