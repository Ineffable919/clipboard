//
//  CardDragView.swift
//  Clipboard
//
//  Created by crown on 2026/12/1
//

import AppKit
import SnapKit

final class CardDragView: NSView, NSDraggingSource {
    private weak var delegate: ClipMainViewController?
    private let scrollView: HorizontalScrollView
    private let collection: ClipCollectionView
    var draggedItems: [PasteboardModel] { delegate?.draggedItems ?? [] }
    private var originFrames: [Int: NSRect] = [:]

    #if DEBUG
        private var activeAtStart = false
        private var lastListHover: Bool?
        private var preparedReorder: Bool?
        private var returnedToSource = false
    #endif

    init(scrollView: HorizontalScrollView, collection: ClipCollectionView, delegate: ClipMainViewController) {
        self.scrollView = scrollView
        self.collection = collection
        self.delegate = delegate
        super.init(frame: .zero)

        addSubview(scrollView)
        scrollView.snp.makeConstraints { $0.edges.equalToSuperview() }
        registerForDraggedTypes(PasteboardType.supportTypes)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError()
    }

    func prepareDrag(_ event: NSEvent) -> ((NSEvent) -> Void)? {
        let point = collection.convert(event.locationInWindow, from: nil)
        guard let delegate, let index = collection.indexPathForItem(at: point)
        else { return nil }
        let selection = collection.selectionIndexPaths
        let indices = selection.contains(index) ? selection.sorted() : [index]
        let cards = indices.compactMap { index in
            delegate.displayedModel(at: index).map { (index: index, model: $0) }
        }
        guard !cards.isEmpty else { return nil }
        let revision = delegate.dataStore.filterRevision
        return { [weak self] event in
            self?.startDrag(event, at: index, cards: cards, revision: revision)
        }
    }

    private func startDrag(
        _ event: NSEvent,
        at sourceIndex: IndexPath,
        cards: [(index: IndexPath, model: PasteboardModel)],
        revision: Int
    ) {
        guard let delegate, window != nil, !delegate.dataStore.isReordering,
            delegate.draggedItems.isEmpty, delegate.dataStore.filterRevision == revision,
            cards.allSatisfy({ delegate.displayedModel(at: $0.index) === $0.model })
        else { return }

        delegate.beginCardDrag(cards)
        collection.onInteractionFocus?()
        scrollView.stopScrolling()
        delegate.scrollTo(indexPath: sourceIndex, animated: true)
        let plain = KeyCode.hasModifier(event, modifierIndex: PasteUserDefaults.plainTextModifier)
        let opacity: Float = 1
        let hiddenFrame = NSRect(
            origin: convert(event.locationInWindow, from: nil),
            size: NSSize(width: 1, height: 1)
        )
        var items: [NSDraggingItem] = []
        for (index, model) in cards {
            let item = NSDraggingItem(pasteboardWriter: model.dragWriter(plain: plain))
            if let card = collection.item(at: index) as? CollectionViewItem,
                collection.visibleRect.intersects(card.view.frame),
                let preview = card.dragPreview(in: self, opacity: opacity), !preview.frame.isEmpty
            {
                item.setDraggingFrame(preview.frame, contents: preview.image)
                // 拖拽条目的序号包含附带文件，起点用列表坐标保存
                originFrames[items.count] = collection.convert(preview.frame, from: self)
            } else {
                item.setDraggingFrame(hiddenFrame, contents: nil)
            }
            items.append(item)
            for url in model.extraDragFileURLs {
                let extra = NSDraggingItem(pasteboardWriter: url)
                extra.setDraggingFrame(hiddenFrame, contents: nil)
                items.append(extra)
            }
        }

        #if DEBUG
            activeAtStart = NSApp.isActive
            lastListHover = nil
            preparedReorder = nil
            returnedToSource = false
        #endif
        let session = beginDraggingSession(with: items, event: event, source: self)
        session.draggingFormation = event.modifierFlags.contains(.control) ? .stack : .pile
    }

    func draggingSession(
        _: NSDraggingSession,
        sourceOperationMaskFor context: NSDraggingContext
    ) -> NSDragOperation {
        context == .withinApplication ? [.move, .copy] : .copy
    }

    func draggingSession(_ session: NSDraggingSession, movedTo point: NSPoint) {
        guard let window, !window.frame.contains(point) else { return }
        session.animatesToStartingPositionsOnCancelOrFail = false
        ClipMainWindowController.shared.dismiss()
    }

    func draggingSession(_ session: NSDraggingSession, endedAt point: NSPoint, operation: NSDragOperation) {
        #if DEBUG
            let inside = window?.frame.contains(point) == true
            let flyback = session.animatesToStartingPositionsOnCancelOrFail
            let active = NSApp.isActive
        #endif
        clearDrop()
        originFrames.removeAll()
        delegate?.endCardDrag(at: point)
        #if DEBUG
            let hover = lastListHover.map { String($0) } ?? "none"
            let prepared = preparedReorder.map { String($0) } ?? "skipped"
            log.debug(
                "Card drag ended op=\(operation.rawValue) inside=\(inside) flyback=\(flyback) "
                    + "lastListHover=\(hover) preparedReorder=\(prepared) returnedToSource=\(returnedToSource) "
                    + "activeAtStart=\(activeAtStart) activeAtEnd=\(active)"
            )
        #endif
    }

    override func draggingEntered(_ sender: any NSDraggingInfo) -> NSDragOperation {
        updateDrop(sender, scroll: false)
    }

    override func draggingUpdated(_ sender: any NSDraggingInfo) -> NSDragOperation {
        updateDrop(sender, scroll: true)
    }

    override func draggingExited(_: (any NSDraggingInfo)?) {
        clearDrop()
    }

    override func draggingEnded(_: any NSDraggingInfo) {
        clearDrop()
    }

    override func prepareForDragOperation(_ sender: any NSDraggingInfo) -> Bool {
        guard let delegate else { return false }
        guard sender.draggingSource as? CardDragView === self else {
            return delegate.canAcceptExternalDrop(sender)
        }
        guard delegate.canReorder else { return false }
        let reorders = reorderIndex(at: sender.draggingLocation, delegate: delegate) != nil
        sender.animatesToDestination = !reorders && !originFrames.isEmpty
        #if DEBUG
            preparedReorder = reorders
        #endif
        return reorders || sender.animatesToDestination
    }

    override func performDragOperation(_ sender: any NSDraggingInfo) -> Bool {
        clearDrop()
        guard let delegate else { return false }
        if sender.draggingSource as? CardDragView === self {
            if sender.animatesToDestination {
                returnToSource(sender)
                return true
            }
            guard let index = dropIndex(at: sender.draggingLocation) else { return false }
            return delegate.acceptReorder(at: index)
        }
        guard delegate.canAcceptExternalDrop(sender) else { return false }
        return delegate.acceptExternalDrop(sender)
    }

    private func returnToSource(_ sender: any NSDraggingInfo) {
        let currentX = scrollView.contentView.bounds.minX
        let remainingX = (scrollView.scrollTarget?.x ?? currentX) - currentX
        sender.enumerateDraggingItems(
            options: [],
            for: self,
            classes: [NSPasteboardItem.self],
            searchOptions: [:]
        ) { item, index, _ in
            guard let frame = self.originFrames[index] else { return }
            let current = self.convert(frame, from: self.collection)
            item.draggingFrame = current.offsetBy(dx: -remainingX, dy: 0)
            #if DEBUG
                self.returnedToSource = true
            #endif
        }
    }

    private func updateDrop(_ sender: any NSDraggingInfo, scroll: Bool) -> NSDragOperation {
        guard let delegate else { return [] }
        if sender.draggingSource as? CardDragView === self {
            #if DEBUG
                lastListHover = false
            #endif
            guard delegate.canReorder else {
                clearDrop()
                return []
            }
            if scroll, scrollView.scrollTarget == nil {
                scrollNearEdge(at: sender.draggingLocation)
            }
            guard let index = reorderIndex(at: sender.draggingLocation, delegate: delegate) else {
                clearDrop()
                // 以 .move 接收原位投放，让 AppKit 播放归位动画
                return originFrames.isEmpty ? [] : .move
            }
            collection.showDropLine(before: index)
            #if DEBUG
                lastListHover = true
            #endif
            return .move
        }
        collection.hideDropLine()
        let accepts = delegate.canAcceptExternalDrop(sender)
        delegate.dropOverlayView.setOverlayVisible(accepts)
        return accepts ? .copy : []
    }

    private func clearDrop() {
        collection.hideDropLine()
        delegate?.dropOverlayView.resetDragState()
    }

    private func reorderIndex(at location: NSPoint, delegate: ClipMainViewController) -> IndexPath? {
        guard let index = dropIndex(at: location), delegate.canAcceptReorder(at: index) else { return nil }
        return index
    }

    private func dropIndex(at location: NSPoint) -> IndexPath? {
        let point = collection.convert(location, from: nil)
        let visible = collection.visibleRect
        guard visible.contains(point), let layout = collection.collectionViewLayout as? CardLayout
        else { return nil }

        for attributes in layout.layoutAttributesForElements(in: visible) {
            guard attributes.representedElementCategory == .item,
                let index = attributes.indexPath
            else { continue }
            let frame = attributes.frame
            let count = collection.numberOfItems(inSection: index.section)
            let spacing = layout.minimumLineSpacing / 2
            let left = frame.minX - (index.item == 0 ? layout.sectionInset.left : spacing)
            let right = frame.maxX + (index.item == count - 1 ? layout.sectionInset.right : spacing)
            guard (left..<right).contains(point.x), (frame.minY..<frame.maxY).contains(point.y)
            else { continue }
            return IndexPath(item: index.item + (point.x < frame.midX ? 0 : 1), section: index.section)
        }
        return nil
    }

    private func scrollNearEdge(at location: NSPoint) {
        let clip = scrollView.contentView
        let bounds = clip.bounds
        let point = clip.convert(location, from: nil)
        guard bounds.contains(point) else { return }
        let left = point.x - bounds.minX
        let right = bounds.maxX - point.x
        let distance = min(left, right)
        guard distance < 30 else { return }

        let step = (30 - distance) / 30 * 15
        var next = bounds
        next.origin.x += left < right ? -step : step
        let origin = clip.constrainBoundsRect(next).origin
        guard origin != bounds.origin else { return }
        scrollView.scroll(to: origin, animated: false)
    }
}
