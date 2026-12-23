//
//  ClipFloatingViewController+Preview.swift
//  Clipboard
//
//  Created by crown on 2026/5/5
//

import AppKit

extension ClipFloatingViewController {
    func togglePreview(at index: Int) {
        if previewPopover != nil || previewLoad != nil {
            closePreview()
        } else {
            openPreview(at: index)
        }
    }

    func openPreview(at index: Int) {
        let historyView = floatingContentView.historyView
        guard index < historyView.dataList.count else { return }
        let model = historyView.dataList[index]
        let collection = historyView.collectionView
        let anchorView = historyView.anchorViewForItem(at: index)
        let rect = collection.convert(anchorView.bounds, from: anchorView)
        let (edge, size) = previewPlacement(for: rect)

        closePreview()
        if RichTextCache.needsLoad(model) {
            previewLoad = Task { [weak self] in
                await RichTextCache.load(model)
                guard !Task.isCancelled, let self else { return }
                previewLoad = nil
                // 列表在解析期间可能已变化，只打开原条目
                let list = floatingContentView.historyView.dataList
                guard list.indices.contains(index), list[index].uniqueId == model.uniqueId else { return }
                openPreview(at: index)
            }
            return
        }
        let popover = previewPool.dequeue()
        popover.onContentInteraction = { [weak self] in
            self?.focusRegion = .popover
        }
        popover.configure(with: model, maxHeight: size.height, maxWidth: size.width)
        popover.onPinToChip = { [weak self] model, chipId in
            _ = self?.floatingContentView.topVM.assignModelToChip(model: model, chipId: chipId)
        }
        popover.onUnpin = { [weak self] model in
            _ = self?.floatingContentView.topVM.assignModelToChip(model: model, chipId: -1)
        }
        popover.onCreateChip = { [weak self] model in
            self?.closePreview()
            self?.floatingContentView.headerView.startCreatingChip(pinModel: model)
        }
        popover.delegate = self
        previewPopover = popover
        popover.show(relativeTo: rect, of: collection, preferredEdge: edge)
    }

    func retargetPreview(at index: Int) {
        let historyView = floatingContentView.historyView
        let collection = historyView.collectionView
        guard let popover = previewPopover, popover.isShown,
            historyView.dataList.indices.contains(index),
            let rect = collection.layoutAttributesForItem(at: IndexPath(item: index, section: 0))?.frame
        else { return }
        previewLoad?.cancel()
        let model = historyView.dataList[index]
        if RichTextCache.needsLoad(model) {
            // 解析期间保留当前预览，完成后按最新选中项重新定位
            previewLoad = Task { [weak self] in
                await RichTextCache.load(model)
                guard !Task.isCancelled, let self else { return }
                previewLoad = nil
                retargetPreview(at: floatingContentView.historyView.selectedIndex)
            }
            return
        }

        let (edge, size) = previewPlacement(for: rect)
        popover.retarget(
            to: model, relativeTo: rect, of: collection,
            preferredEdge: edge, maxHeight: size.height, maxWidth: size.width
        )
        if focusRegion == .popover {
            focusCollection()
        }
    }

    /// 只放左右两侧：取空间大的一侧，并把预览限制在该侧剩余空间内，避免被翻转遮住窗口
    private func previewPlacement(for rect: NSRect) -> (NSRectEdge, NSSize) {
        let collection = floatingContentView.historyView.collectionView
        guard let window = collection.window, let screen = window.screen
        else { return (.maxX, NSSize(width: Const.maxPreviewWidth, height: Const.maxPreviewHeight)) }

        let anchorOnScreen = window.convertToScreen(collection.convert(rect, to: nil))
        let spaceRight = screen.visibleFrame.maxX - anchorOnScreen.maxX
        let spaceLeft = anchorOnScreen.minX - screen.visibleFrame.minX
        let useRight = spaceRight >= spaceLeft
        let width = max((useRight ? spaceRight : spaceLeft) - Const.previewMargin, Const.previewMinWidth)
        let height = max(screen.visibleFrame.height - Const.previewMargin, 0)
        return (useRight ? .maxX : .minX, NSSize(width: width, height: height))
    }

    func closePreview() {
        previewLoad?.cancel()
        previewLoad = nil
        guard let popover = previewPopover else { return }
        previewPopover = nil
        popover.close()
        if focusRegion == .popover {
            focusRegion = .collection
        }
    }
}

// MARK: - NSPopoverDelegate

extension ClipFloatingViewController: NSPopoverDelegate {
    func popoverWillClose(_ notification: Notification) {
        guard let closing = notification.object as? ClipPreviewPopover,
            closing === previewPopover
        else { return }
        previewPopover = nil
        if focusRegion == .popover {
            focusRegion = .collection
        }
    }

    func popoverDidClose(_: Notification) {}
}
