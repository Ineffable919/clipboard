//
//  ClipMainViewController+Preview.swift
//  Clipboard
//
//  Created by crown on 2026/4/27
//

import AppKit
import Combine

extension ClipMainViewController {
    func showPreviewPopover(
        for model: PasteboardModel,
        relativeTo view: NSView
    ) {
        let rect = collectionView.convert(view.bounds, from: view)

        closePreviewPopover()
        if RichTextCache.needsLoad(model) {
            previewLoad = Task { [weak self, weak view] in
                await RichTextCache.load(model)
                guard !Task.isCancelled, let self, let view else { return }
                previewLoad = nil
                showPreviewPopover(for: model, relativeTo: view)
            }
            return
        }
        let popover = previewPool.dequeue()
        popover.onContentInteraction = { [weak self] in
            self?.setFocusRegion(.popover)
        }
        popover.configure(with: model, maxHeight: previewHeight(for: rect))
        popover.onPinToChip = { [weak self] model, chipId in
            _ = self?.topVM.assignModelToChip(model: model, chipId: chipId)
        }
        popover.onUnpin = { [weak self] model in
            _ = self?.topVM.assignModelToChip(model: model, chipId: -1)
        }
        popover.onCreateChip = { [weak self] model in
            self?.closePreviewPopover()
            self?.topBarView.startCreatingChip(pinModel: model)
        }
        popover.delegate = self
        previewPopover = popover
        popover.show(relativeTo: rect, of: collectionView, preferredEdge: .maxY)
    }

    func retargetPreviewToSelection() {
        guard let popover = previewPopover, popover.isShown,
            let model = displayedModel(at: selectIndexPath),
            let rect = collectionView.layoutAttributesForItem(at: selectIndexPath)?.frame
        else { return }
        previewLoad?.cancel()
        if RichTextCache.needsLoad(model) {
            // 解析期间保留当前预览，完成后按最新选中项重新定位
            previewLoad = Task { [weak self] in
                await RichTextCache.load(model)
                guard !Task.isCancelled, let self else { return }
                previewLoad = nil
                retargetPreviewToSelection()
            }
            return
        }

        popover.retarget(
            to: model, relativeTo: rect, of: collectionView,
            preferredEdge: .maxY, maxHeight: previewHeight(for: rect)
        )
        if focusRegion == .popover {
            setFocusRegion(.collection)
        }
    }

    private func previewHeight(for rect: NSRect) -> CGFloat {
        guard let window = collectionView.window, let screen = window.screen
        else { return Const.maxPreviewHeight }

        let anchorOnScreen = window.convertToScreen(collectionView.convert(rect, to: nil))
        return max(screen.visibleFrame.maxY - anchorOnScreen.maxY - Const.previewMargin, 0)
    }

    func closePreviewPopover() {
        previewLoad?.cancel()
        previewLoad = nil
        guard let popover = previewPopover else { return }
        previewPopover = nil
        popover.close()
        if focusRegion == .popover {
            setFocusRegion(.collection)
        }
    }
}

// MARK: - NSPopoverDelegate

extension ClipMainViewController: NSPopoverDelegate {
    func popoverWillClose(_ notification: Notification) {
        guard let closing = notification.object as? ClipPreviewPopover,
            closing === previewPopover
        else { return }
        previewPopover = nil
        if focusRegion == .popover {
            setFocusRegion(.collection)
        }
    }
}
