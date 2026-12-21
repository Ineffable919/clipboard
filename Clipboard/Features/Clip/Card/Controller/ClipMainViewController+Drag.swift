//
//  ClipMainViewController+Drag.swift
//  Clipboard
//
//  Created by crown on 2026/11/28
//

import AppKit

// MARK: - Drag Source

extension ClipMainViewController {
    func beginCardDrag(_ cards: [(index: IndexPath, model: PasteboardModel)]) {
        let selection = Set(cards.map(\.index))
        if !selection.contains(selectIndexPath), let first = cards.first {
            selectIndexPath = first.index
        }
        setSelection(to: selection)

        draggedItems = cards.map(\.model)
        draggedIDs = draggedItems.compactMap(\.id)
        dragFilterRevision = dataStore.filterRevision
        dropOverlayView.resetDragState()
    }

    func endCardDrag(at point: NSPoint) {
        reorderHover = nil
        draggedIDs = []
        draggedItems = []

        guard #unavailable(macOS 26.0),
            ClipMainWindowController.shared.isVisible, let window = view.window,
            window.isVisible, window.frame.contains(point)
        else { return }

        func restoreFocus() {
            window.makeKey()
            window.makeFirstResponder(collectionView)
        }

        if #available(macOS 15.0, *) {
            let wasSuppressed = env.suppressResignKey
            env.suppressResignKey = true
            defer { env.suppressResignKey = wasSuppressed }

            window.resignKey()
            restoreFocus()
        } else {
            restoreFocus()
        }
    }
}

// MARK: - External Drop

extension ClipMainViewController {
    private static let dropSupportedTypes = PasteboardType.supportTypes.map(\.rawValue)

    func canAcceptExternalDrop(_ draggingInfo: any NSDraggingInfo) -> Bool {
        guard !(draggingInfo.draggingSource is NSCollectionView),
            !(draggingInfo.draggingSource is CardDragView)
        else { return false }
        let pasteboard = draggingInfo.draggingPasteboard
        return pasteboard.canReadItem(withDataConformingToTypes: Self.dropSupportedTypes)
    }

    func acceptExternalDrop(_ draggingInfo: any NSDraggingInfo) -> Bool {
        let frontmost = NSWorkspace.shared.frontmostApplication
        let sourceApp =
            frontmost?.bundleIdentifier == Bundle.main.bundleIdentifier
            ? env.previousApp
            : frontmost
        let accepted = dataStore.addNewItem(
            draggingInfo.draggingPasteboard,
            sourceApp: sourceApp,
            chipId: store.selectedChipId
        )
        dropOverlayView.resetDragState()
        return accepted
    }
}

// MARK: - Reorder

extension ClipMainViewController {
    var canReorder: Bool {
        guard !draggedIDs.isEmpty, !dataStore.isReordering,
            dragFilterRevision == dataStore.filterRevision
        else { return false }
        // 拖动中会被高频调用，只查询被拖条目，避免每次复制整份快照
        return draggedItems.allSatisfy { diffableDataSource.indexPath(for: $0) != nil }
    }

    /// 返回会改变顺序的落点及其相邻卡片 ID。
    private func reorderPlan(at indexPath: IndexPath) -> (before: Int64?, after: Int64?)? {
        guard indexPath.section == 0 else { return nil }
        let items = diffableDataSource.snapshot().itemIdentifiers
        let ids = items.compactMap(\.id)
        guard ids.count == items.count, (0...ids.count).contains(indexPath.item) else { return nil }
        let moved = Set(draggedIDs)
        let before = ids.dropFirst(indexPath.item).first { !moved.contains($0) }
        let after = ids.prefix(indexPath.item).last { !moved.contains($0) }
        guard before != nil || after != nil else { return nil }
        var expected = ids.filter { !moved.contains($0) }
        let destination = before.flatMap { expected.firstIndex(of: $0) } ?? expected.count
        expected.insert(contentsOf: draggedIDs, at: destination)
        return expected == ids ? nil : (before, after)
    }

    func canAcceptReorder(at indexPath: IndexPath) -> Bool {
        // 入口已校验可排序状态，快照更新或拖拽结束时清空缓存。
        if let reorderHover, reorderHover.index == indexPath {
            return reorderHover.accepted
        }
        let accepted = reorderPlan(at: indexPath) != nil
        reorderHover = (indexPath, accepted)
        return accepted
    }

    func acceptReorder(at indexPath: IndexPath) -> Bool {
        guard canReorder, let plan = reorderPlan(at: indexPath) else { return false }
        let movedIDs = draggedIDs
        Task { [weak self] in
            guard let self else { return }
            let succeeded = await dataStore.reorderItems(movedIDs, before: plan.before, after: plan.after)
            if !succeeded {
                NSSound.beep()
            }
        }
        return true
    }

    func applyReorder(_ items: [PasteboardModel]) {
        let selected = Set(selectedModels.compactMap(\.id))
        let primary = displayedModel(at: selectIndexPath)?.id
        applySnapshot(items: items, animating: true) { [weak self] in
            guard let self else { return }
            let current = diffableDataSource.snapshot().itemIdentifiers
            let paths = Set(
                current.enumerated().compactMap { index, model -> IndexPath? in
                    guard let id = model.id, selected.contains(id) else { return nil }
                    return IndexPath(item: index, section: 0)
                })
            if let index = current.firstIndex(where: { $0.id == primary }) {
                selectIndexPath = IndexPath(item: index, section: 0)
            } else if let first = paths.min() {
                selectIndexPath = first
            }
            restoringSelection = true
            collectionView.selectionIndexPaths = paths
            restoringSelection = false
            updateSelectedItemBorder()
            updateQuickPasteDisplay()
            if let popover = previewPopover, popover.isShown,
                displayedModel(at: selectIndexPath) != nil
            {
                popover.refreshHeader()
            }
        }
    }
}
