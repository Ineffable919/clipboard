//
//  ClipFloatingViewController+KeyEvent.swift
//  Clipboard
//
//  Created by crown on 2026/5/4
//

import AppKit
import Combine

extension ClipFloatingViewController {
    // MARK: - Event Handlers

    func keyDownEvent(_ event: NSEvent) -> NSEvent? {
        guard event.window == ClipFloatingWindowController.shared.window else {
            return event
        }

        if [.popover, .chipEditing, .search].contains(focusRegion) {
            return focusedKeyDown(event)
        }

        if focusRegion == .collection, StackKeys.handle(event) { return nil }

        if let index = quickPasteIndex(for: event) {
            performQuickPaste(at: index)
            return nil
        }

        if KeyCode.shouldTriggerSearch(for: event),
            !floatingContentView.headerView.isSearchFieldFirstResponder
        {
            floatingContentView.historyView.activateSearchField(with: event.characters)
            return nil
        }

        if handleChipTab(event, viewModel: floatingContentView.topVM) {
            return nil
        }

        if event.modifierFlags.contains(.command) {
            return commandKeyDown(event)
        }

        return actionKeyDown(event)
    }

    private func actionKeyDown(_ event: NSEvent) -> NSEvent? {
        switch event.keyCode {
        case KeyCode.upArrow, KeyCode.downArrow:
            return arrowKeyDown(event)

        case KeyCode.escape:
            return escapeKeyDown()

        case KeyCode.space:
            return spaceKeyDown()

        case KeyCode.return, KeyCode.keypadEnter:
            return returnKeyDown(event)

        case KeyCode.delete, KeyCode.forwardDelete:
            let historyView = floatingContentView.historyView
            historyView.requestDelete(at: historyView.selectedIndex)
            return nil

        default:
            return event
        }
    }

    func flagsChangedEvent(_ event: NSEvent) -> NSEvent? {
        guard event.window == ClipFloatingWindowController.shared.window,
            ClipFloatingWindowController.shared.isVisible,
            floatingContentView.historyView.collectionView.isFirstResponder
        else { return event }

        isQuickPastePressed = KeyCode.isQuickPasteModifierPressed()
        isPlainTextModifierPressed = KeyCode.isModifierPressed(modifierIndex: PasteUserDefaults.plainTextModifier)
        return event
    }

    // MARK: - Key Handlers

    private func focusedKeyDown(_ event: NSEvent) -> NSEvent? {
        switch focusRegion {
        case .popover:
            if event.keyCode == KeyCode.escape {
                closePreview()
                return nil
            }
        case .chipEditing:
            switch event.keyCode {
            case KeyCode.escape:
                floatingContentView.headerView.cancelKeyboardEditing()
                focusCollection()
                return nil
            case KeyCode.return:
                floatingContentView.headerView.commitKeyboardEditing()
                focusCollection()
                return nil
            default:
                return event
            }
        case .search:
            if event.keyCode == KeyCode.escape {
                return searchEscapeKeyDown()
            }
        default:
            break
        }
        return event
    }

    private func arrowKeyDown(_ event: NSEvent) -> NSEvent? {
        guard focusRegion == .collection,
            event.modifierFlags.isDisjoint(with: [.command, .option, .control, .shift])
        else { return event }

        let historyView = floatingContentView.historyView
        let collectionView = historyView.collectionView
        guard collectionView.numberOfSections > 0 else { return nil }
        let count = collectionView.numberOfItems(inSection: 0)
        guard count > 0 else { return nil }

        let movesDown = event.keyCode == KeyCode.downArrow
        let selected = historyView.collectionView.selectionIndexPaths
        let anchor = (movesDown ? selected.max() : selected.min())?.item ?? historyView.selectedIndex
        let next = min(max(anchor + (movesDown ? 1 : -1), 0), count - 1)
        if next == anchor {
            NSSound.beep()
        }

        let followsSelection = previewPopover?.isShown == true
        historyView.selectAndScrollTo(index: next, animated: !followsSelection)
        historyView.updateSelectedItemBorder()
        if followsSelection, next != anchor {
            retargetPreview(at: next)
        }
        return nil
    }

    private func searchEscapeKeyDown() -> NSEvent? {
        let searchField = floatingContentView.headerView.searchField
        if !searchField.stringValue.isEmpty {
            floatingContentView.headerView.clearSearch()
        } else {
            let historyView = floatingContentView.historyView
            view.window?.makeFirstResponder(historyView.collectionView)
            historyView.setFocusRegion(.collection)
        }
        return nil
    }

    private func escapeKeyDown() -> NSEvent? {
        if previewPopover != nil {
            closePreview()
        } else {
            ClipFloatingWindowController.shared.toggleWindow()
        }
        return nil
    }

    private func spaceKeyDown() -> NSEvent? {
        guard focusRegion == .collection else { return nil }
        let index = floatingContentView.historyView.selectedIndex
        togglePreview(at: index)
        return nil
    }

    private func returnKeyDown(_ event: NSEvent) -> NSEvent? {
        guard focusRegion == .collection else { return nil }
        let historyView = floatingContentView.historyView
        let isAttribute = !KeyCode.hasModifier(
            event,
            modifierIndex: PasteUserDefaults.plainTextModifier
        )
        let items = historyView.selectedModels
        guard !items.isEmpty else { return nil }
        ClipActionService.shared.pasteMultiple(
            items,
            isAttribute: isAttribute,
            checkPermissions: PasteUserDefaults.pasteDirect,
            showTip: !PasteUserDefaults.pasteDirect
        )
        return nil
    }

    private func commandKeyDown(_ event: NSEvent) -> NSEvent? {
        guard event.modifierFlags.isDisjoint(with: [.option, .control, .shift]) else { return event }

        let historyView = floatingContentView.historyView
        switch event.keyCode {
        case KeyCode.keyA:
            guard focusRegion == .collection else { return event }
            historyView.collectionView.selectAll(nil)
            historyView.updateSelectedItemBorder()
            return nil
        case KeyCode.keyC:
            let items = historyView.selectedModels
            guard !items.isEmpty else { return nil }
            if items.count == 1 {
                historyView.copyItem(at: historyView.selectedIndex)
            } else {
                ClipActionService.shared.copyMultiple(items)
                ClipFloatingWindowController.shared.toggleWindow()
            }
            return nil
        case KeyCode.keyE:
            historyView.openEditWindow(at: historyView.selectedIndex)
                       return nil
        case KeyCode.keyZ:
            guard focusRegion == .collection, !event.isARepeat,
                PasteDataStore.main.canUndoDelete.value
            else { return event }
            PasteDataStore.main.undoDeletion()
            return nil
        default:
            return event
        }
    }

    private func handleChipTab(_ event: NSEvent, viewModel: TopBarViewModel) -> Bool {
        guard
            let previousTabInfo = HotKeyManager.shared.getHotKey(
                key: "previous_tab"
            ),
            let nextTabInfo = HotKeyManager.shared.getHotKey(key: "next_tab")
        else {
            return false
        }

        let relevantModifiers: NSEvent.ModifierFlags = [
            .command, .option, .control, .shift
        ]
        let eventModifiers = event.modifierFlags.intersection(relevantModifiers)

        if previousTabInfo.isEnabled,
            event.keyCode == previousTabInfo.shortcut.keyCode,
            eventModifiers
                == previousTabInfo.shortcut.modifiers.intersection(
                    relevantModifiers
                )
        {
            viewModel.selectPreviousChip()
            floatingContentView.headerView.updateChipSelection()
            return true
        }

        if nextTabInfo.isEnabled,
            event.keyCode == nextTabInfo.shortcut.keyCode,
            eventModifiers
                == nextTabInfo.shortcut.modifiers.intersection(
                    relevantModifiers
                )
        {
            viewModel.selectNextChip()
            floatingContentView.headerView.updateChipSelection()
            return true
        }

        return false
    }

    // MARK: - Quick Paste

    private func quickPasteIndex(for event: NSEvent) -> Int? {
        guard isQuickPastePressed else { return nil }
        let keyCodes: [UInt16: Int] = [
            KeyCode.one: 0, KeyCode.two: 1, KeyCode.three: 2,
            KeyCode.four: 3, KeyCode.five: 4, KeyCode.six: 5,
            KeyCode.seven: 6, KeyCode.eight: 7, KeyCode.nine: 8
        ]
        return keyCodes[event.keyCode]
    }

    private func performQuickPaste(at index: Int) {
        let historyView = floatingContentView.historyView
        guard index < historyView.dataList.count else { return }
        historyView.selectAndScrollTo(index: index)
        ClipActionService.shared.paste(
            historyView.dataList[index],
            checkPermissions: PasteUserDefaults.pasteDirect,
            showTip: !PasteUserDefaults.pasteDirect
        )
    }
}

// MARK: - NSGestureRecognizerDelegate

extension ClipFloatingViewController: NSGestureRecognizerDelegate {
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

        let historyView = floatingContentView.historyView
        let headerView = floatingContentView.headerView
        let footerView = floatingContentView.footerView

        if hitView.isDescendant(of: historyView.collectionView) {
            return false
        }

        if hitView.isDescendant(of: footerView) {
            return false
        }

        if hitView.isDescendant(of: headerView) {
            return !headerView.isExcludedFromFocusGesture(hitView)
        }

        return true
    }
}
