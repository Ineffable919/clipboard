//
//  FloatingHistoryView+Drag.swift
//  Clipboard
//
//  Created by crown on 2026/10/2
//

import AppKit

// MARK: - Drag

extension FloatingHistoryView {
    func handleDragMoved(_ screenPoint: NSPoint) {
        drag?.preview.move(to: screenPoint)
        guard let window else { return }
        let visibleRect = convert(bounds, to: nil)
        let screenRect = window.convertToScreen(visibleRect)
        if !screenRect.contains(screenPoint),
            ClipFloatingWindowController.shared.isVisible
        {
            drag?.insertion = nil
            clearOffsets(animated: false)
            ClipFloatingWindowController.shared.toggleWindow()
        }
    }

    func handleDragEnded(_ screenPoint: NSPoint) {
        guard let window else { return }
        let visibleRect = convert(bounds, to: nil)
        let screenRect = window.convertToScreen(visibleRect)
        // 拖离浮窗后窗口已收起，此时不能再让它抢回键盘焦点
        guard ClipFloatingWindowController.shared.isVisible,
            screenRect.contains(screenPoint)
        else { return }

        env.suppressResignKey = true
        window.resignKey()
        window.makeKey()
        window.makeFirstResponder(collectionView)
        env.suppressResignKey = false
    }
}

// MARK: - Drag & Drop Delegate

extension FloatingHistoryView {
    func collectionView(
        _: NSCollectionView,
        canDragItemsAt paths: Set<IndexPath>,
        with _: NSEvent
    ) -> Bool {
        guard drag?.pending != true else { return false }
        cancelDragLayout()
        let items = paths.sorted().compactMap { path in
            dataList.indices.contains(path.item) ? dataList[path.item] : nil
        }
        guard !items.isEmpty, items.count == paths.count else { return false }
        let drag = FloatingDrag(items: items, paths: paths, revision: dataStore.filterRevision)
        if paths.count == 1, let path = paths.first {
            guard let card = collectionView.item(at: path) as? FloatingCollectionItem,
                let image = card.dragImage() else { return false }
            drag.preview.show(image, from: card.view)
            guard drag.preview.isVisible else { return false }
            // 原卡片保持可见，待首次 validateDrop 时由 arrange 隐藏，此时预览已上屏
            card.cardView.holdsDuringDrag = true
        }
        self.drag = drag
        return true
    }

    func collectionView(
        _: NSCollectionView,
        pasteboardWriterForItemAt indexPath: IndexPath
    ) -> (any NSPasteboardWriting)? {
        guard indexPath.item < dataList.count else { return nil }
        return dataList[indexPath.item].writeItem
    }

    func collectionView(
        _: NSCollectionView,
        draggingSession session: NSDraggingSession, willBeginAt point: NSPoint,
        forItemsAt _: Set<IndexPath>
    ) {
        guard let drag else { return }
        collectionView.draggedItems = drag.items
        let extraURLs = collectionView.draggedItems.flatMap(\.extraDragFileURLs)
        if !extraURLs.isEmpty {
            session.draggingPasteboard.writeObjects(extraURLs)
        }
        if drag.preview.isVisible {
            drag.preview.anchor(at: point)
            session.animatesToStartingPositionsOnCancelOrFail = false
        }
    }

    func collectionView(
        _: NSCollectionView, draggingSession _: NSDraggingSession,
        endedAt _: NSPoint, dragOperation: NSDragOperation
    ) {
        guard let drag else { return }
        guard window?.isVisible == true, dragOperation != .copy else {
            cancelDragLayout()
            return
        }
        if !drag.pending { finishDrag() }
    }

    func collectionView(
        _: NSCollectionView, willDisplay item: NSCollectionViewItem, forRepresentedObjectAt path: IndexPath
    ) {
        if let drag, drag.preview.isLanding {
            if dataSource.itemIdentifier(for: path) == drag.items.first { item.view.alphaValue = 0 }
        } else {
            drag?.arrange(item.view, row: path.item, stride: rowStride, animated: false)
        }
    }

    func collectionView(
        _: NSCollectionView, didEndDisplaying item: NSCollectionViewItem, forRepresentedObjectAt _: IndexPath
    ) {
        item.view.alphaValue = 1
        (item as? FloatingCollectionItem)?.cardView.holdsDuringDrag = false
        FloatingDrag.shift(item.view, by: 0, animated: false)
    }

    func collectionView(
        _: NSCollectionView,
        validateDrop draggingInfo: any NSDraggingInfo,
        proposedIndexPath _: AutoreleasingUnsafeMutablePointer<NSIndexPath>,
        dropOperation _: UnsafeMutablePointer<NSCollectionView.DropOperation>
    ) -> NSDragOperation {
        if draggingInfo.draggingSource as? NSCollectionView === collectionView {
            guard let drag, drag.revision == dataStore.filterRevision, !dataStore.isReordering else { return [] }
            let point = collectionView.convert(draggingInfo.draggingLocation, from: nil)
            let position = (point.y - scrollInsets.top - displayMode.cardHeight / 2) / rowStride
            let index = min(dataList.count, max(0, Int(floor(position)) + 1))
            if drag.insertion != index {
                drag.insertion = index
                for item in collectionView.visibleItems() {
                    guard let path = collectionView.indexPath(for: item) else { continue }
                    drag.arrange(item.view, row: path.item, stride: rowStride, animated: true)
                }
            }
            return .move
        }
        guard !(draggingInfo.draggingSource is NSCollectionView) else { return [] }
        let pasteboard = draggingInfo.draggingPasteboard
        guard pasteboard.canReadItem(withDataConformingToTypes: Self.dropSupportedTypes) else { return [] }
        dragSourceApp = NSWorkspace.shared.frontmostApplication
        return .copy
    }

    func collectionView(
        _: NSCollectionView,
        acceptDrop draggingInfo: any NSDraggingInfo,
        indexPath _: IndexPath,
        dropOperation _: NSCollectionView.DropOperation
    ) -> Bool {
        if draggingInfo.draggingSource as? NSCollectionView === collectionView {
            return acceptReorder()
        }
        let accepted = dataStore.addNewItem(
            draggingInfo.draggingPasteboard,
            sourceApp: dragSourceApp,
            chipId: CategoryChipStore.shared.selectedChipId
        )
        dragSourceApp = nil
        return accepted
    }

    private static let dropSupportedTypes = PasteboardType.supportTypes.map(\.rawValue)
}

extension FloatingHistoryView {
    private var rowStride: CGFloat { displayMode.cardHeight + displayMode.cardSpacing }

    private func acceptReorder() -> Bool {
        guard let drag, let index = drag.insertion, drag.revision == dataStore.filterRevision,
            !dataStore.isReordering else { return false }
        let ids = drag.items.compactMap(\.id)
        guard ids.count == drag.items.count,
            let plan = ReorderPlan.neighbors(in: dataList, moving: ids, at: index)
        else { return false }
        drag.pending = true
        Task { [weak self] in
            guard let self, self.drag === drag else { return }
            guard drag.revision == dataStore.filterRevision,
                await dataStore.reorderItems(ids, before: plan.before, after: plan.after)
            else {
                if self.drag === drag { finishDrag() }
                NSSound.beep()
                return
            }
        }
        return true
    }

    func applyReorder(_ items: [PasteboardModel]) {
        let local = drag?.pending == true
        if local { clearOffsets(animated: false) }
        let selectedID = dataList.indices.contains(selectedIndex) ? dataList[selectedIndex].id : nil
        dataList = items
        selectedIndex = items.firstIndex { $0.id == selectedID } ?? 0
        var snapshot = NSDiffableDataSourceSnapshot<Int, PasteboardModel>()
        snapshot.appendSections([0])
        snapshot.appendItems(items)
        let finish = { [weak self] in
            guard let self else { return }
            restoreSelection()
            updateQuickPasteDisplay()
            if local { finishDrag() }
        }
        if local {
            dataSource.applyIncrementally(snapshot, completion: finish)
        } else {
            dataSource.apply(snapshot, animatingDifferences: true, completion: finish)
        }
    }

    private func clearOffsets(animated: Bool) {
        for item in collectionView.visibleItems() {
            FloatingDrag.shift(item.view, by: 0, animated: animated)
            item.view.alphaValue = 1
            (item as? FloatingCollectionItem)?.cardView.holdsDuringDrag = false
        }
    }

    func cancelDragLayout() {
        guard let drag else { return }
        self.drag = nil
        clearOffsets(animated: false)
        drag.preview.reset()
    }

    func finishDrag() {
        guard let drag else { return }
        clearOffsets(animated: !drag.pending)
        drag.pending = false
        drag.insertion = nil
        guard drag.preview.isVisible, let model = drag.items.first,
            let path = dataSource.indexPath(for: model), let view = collectionView.item(at: path)?.view
        else {
            cancelDragLayout()
            return
        }
        view.alphaValue = 0
        drag.preview.land(in: collectionView) { [weak self] in
            guard let self, let path = dataSource.indexPath(for: model) else { return nil }
            return collectionView.item(at: path)?.view
        } completion: { [weak self] in
            self?.collectionView.item(at: path)?.view.alphaValue = 1
            self?.drag = nil
        }
    }
}
