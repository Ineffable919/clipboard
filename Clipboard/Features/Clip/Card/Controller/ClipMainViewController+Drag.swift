//
//  ClipMainViewController+Drag.swift
//  Clipboard
//
//  Created by crown on 2026/11/28
//

import AppKit

// MARK: - Drag Source

extension ClipMainViewController {
    func collectionView(
        _: NSCollectionView,
        canDragItemsAt _: Set<IndexPath>,
        with _: NSEvent
    ) -> Bool {
        !dataStore.isReordering && draggedItems.isEmpty
    }

    func collectionView(
        _: NSCollectionView,
        pasteboardWriterForItemAt indexPath: IndexPath
    ) -> (any NSPasteboardWriting)? {
        displayedModel(at: indexPath)?.writeItem
    }

    func collectionView(
        _: NSCollectionView,
        draggingSession session: NSDraggingSession,
        willBeginAt _: NSPoint,
        forItemsAt indexPaths: Set<IndexPath>
    ) {
        draggedItems = indexPaths.sorted().compactMap { displayedModel(at: $0) }
        draggedIDs = draggedItems.compactMap(\.id)
        let extraURLs = draggedItems.flatMap(\.extraDragFileURLs)
        if !extraURLs.isEmpty {
            session.draggingPasteboard.writeObjects(extraURLs)
        }
        dragFilterRevision = dataStore.filterRevision
        CardItemView.isDragSession = true
        dropOverlayView.resetDragState()
    }

    func collectionView(
        _: NSCollectionView,
        draggingSession _: NSDraggingSession,
        endedAt _: NSPoint,
        dragOperation operation: NSDragOperation
    ) {
        let items = draggedItems
        CardItemView.isDragSession = false
        draggedIDs = []
        draggedItems = []
        collectionView.hideDropLine()
        dropOverlayView.resetDragState()
        ClipActionService.shared.handleDragDelivered(items, operation: operation)
    }
}

// MARK: - Drop Destination

extension ClipMainViewController {
    func collectionView(
        _: NSCollectionView,
        validateDrop draggingInfo: any NSDraggingInfo,
        proposedIndexPath: AutoreleasingUnsafeMutablePointer<NSIndexPath>,
        dropOperation: UnsafeMutablePointer<NSCollectionView.DropOperation>
    ) -> NSDragOperation {
        if let source = draggingInfo.draggingSource as? NSCollectionView, source === collectionView {
            dropOverlayView.resetDragState()
            guard canReorder else {
                collectionView.hideDropLine()
                return []
            }
            // 落在卡片中央时，根据左右半区选择相邻间隙
            let point = collectionView.convert(draggingInfo.draggingLocation, from: nil)
            var index = min(max(0, proposedIndexPath.pointee.item), displayedItemCount)
            if dropOperation.pointee == .on,
                let frame = collectionView.layoutAttributesForItem(at: IndexPath(item: index, section: 0))?.frame,
                point.x >= frame.midX
            {
                index += 1
            }
            let dropPath = IndexPath(item: min(index, displayedItemCount), section: 0)
            proposedIndexPath.pointee = dropPath as NSIndexPath
            dropOperation.pointee = .before
            if isNoopReorder(at: dropPath) {
                collectionView.hideDropLine()
            } else {
                collectionView.showDropLine(before: dropPath)
            }
            return .move
        }
        collectionView.hideDropLine()
        guard canAcceptExternalDrop(draggingInfo) else {
            dropOverlayView.resetDragState()
            return []
        }
        dropOverlayView.setOverlayVisible(true)
        return .copy
    }

    func collectionView(
        _: NSCollectionView,
        acceptDrop draggingInfo: any NSDraggingInfo,
        indexPath: IndexPath,
        dropOperation _: NSCollectionView.DropOperation
    ) -> Bool {
        collectionView.hideDropLine()
        if let source = draggingInfo.draggingSource as? NSCollectionView, source === collectionView {
            return acceptReorder(at: indexPath)
        }
        return acceptExternalDrop(draggingInfo)
    }
}

// MARK: - External Drop

extension ClipMainViewController {
    private static let dropSupportedTypes = PasteboardType.supportTypes.map(\.rawValue)

    func canAcceptExternalDrop(_ draggingInfo: any NSDraggingInfo) -> Bool {
        guard !(draggingInfo.draggingSource is NSCollectionView) else { return false }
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

    /// 落点对应的相邻 ID；`isNoop` 表示移动后顺序不变
    private func reorderPlan(at indexPath: IndexPath)
        -> (before: Int64?, after: Int64?, isNoop: Bool)?
    {
        guard canReorder, indexPath.section == 0 else { return nil }
        let items = diffableDataSource.snapshot().itemIdentifiers
        let ids = items.compactMap(\.id)
        guard ids.count == items.count, (0...ids.count).contains(indexPath.item) else { return nil }
        let moved = Set(draggedIDs)
        let before = ids.dropFirst(indexPath.item).first { !moved.contains($0) }
        let after = ids.prefix(indexPath.item).last { !moved.contains($0) }
        guard before != nil || after != nil else { return (nil, nil, true) }
        var expected = ids.filter { !moved.contains($0) }
        let destination = before.flatMap { expected.firstIndex(of: $0) } ?? expected.count
        expected.insert(contentsOf: draggedIDs, at: destination)
        return (before, after, expected == ids)
    }

    func isNoopReorder(at indexPath: IndexPath) -> Bool {
        reorderPlan(at: indexPath)?.isNoop ?? false
    }

    func acceptReorder(at indexPath: IndexPath) -> Bool {
        guard let plan = reorderPlan(at: indexPath) else { return false }
        guard !plan.isNoop else { return true }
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
