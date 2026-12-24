//
//  StackList.swift
//  Clipboard
//
//  Created by crown on 2026/12/19
//

import AppKit
import Combine

final class StackList: NSView {
    override var isFlipped: Bool { true }
    let dragging = StackDragging()
    private var landing: Int?
    private var externalIndex: Int?
    private var dropCleanup: Task<Void, Never>?
    private let gapHeight: CGFloat = 40
    private var cards: [StackCard] = []

    override init(frame: NSRect) {
        super.init(frame: frame)
        registerForDraggedTypes(PasteboardType.supportTypes + [.itemID])
        wantsLayer = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    func index(of card: StackCard) -> Int? {
        cards.firstIndex(of: card)
    }

    func reset() {
        dropCleanup?.cancel()
        dragging.reset()
        subviews.compactMap { $0 as? StackCard }.forEach { $0.removeFromSuperview() }
        cards.removeAll()
        landing = nil
        externalIndex = nil
        scroll(.zero)
    }

    func update(_ models: [PasteboardModel], animated: Bool) -> CGFloat {
        externalIndex = nil
        // 同一条记录可重复入栈。先取列表中的卡片，快速撤回时还能复用正在淡出的卡片。
        let exiting = subviews.compactMap { $0 as? StackCard }.filter(\.isRemoving)
        var reusable = Dictionary(grouping: exiting + cards.reversed()) { ObjectIdentifier($0.model) }
        cards = models.enumerated().map { index, model in
            let card = reusable[ObjectIdentifier(model)]?.popLast() ?? StackCard(model: model)
            card.layer?.zPosition = CGFloat(models.count - index)
            return card
        }
        for card in reusable.values.joined() where !card.isRemoving {
            card.layer?.zPosition = -1
            if animated, card !== dragging.card {
                card.fadeOut()
            } else {
                card.removeFromSuperview()
            }
        }
        let height = contentHeight
        arrange(cards, animated: animated, height: height)
        return height
    }

    func animateEntrance(visibleHeight: CGFloat) {
        for card in cards {
            guard card.frame.minY < visibleHeight else { break }
            card.animateEntrance()
        }
    }

    private var contentHeight: CGFloat {
        guard !cards.isEmpty else { return 39 }
        let height = cards.reduce(CGFloat(-8)) { $0 + $1.cardHeight + 8 }
        return externalIndex == nil ? height : height + gapHeight + 8
    }

    private func previewExternalDrop(at index: Int?) {
        guard externalIndex != index else { return }
        let resize = externalIndex == nil || index == nil
        externalIndex = index
        let animated = !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        if resize {
            setFrameSize(NSSize(width: 240, height: contentHeight + 22))
            (window as? StackPanel)?.resize(contentHeight: contentHeight, animated: animated)
        }
        arrange(cards, animated: animated)
    }

    static func configureMotion(_ context: NSAnimationContext) {
        context.duration = DragPreview.shiftDuration
        context.timingFunction = DragPreview.shiftTiming
    }

    private func arrange(_ order: [StackCard], animated: Bool, height: CGFloat? = nil) {
        var top: CGFloat = 6
        NSAnimationContext.runAnimationGroup { context in
            Self.configureMotion(context)
            if let height {
                let size = NSSize(width: 240, height: height + 22)
                if frame.size != size {
                    if animated { animator().setFrameSize(size) } else { setFrameSize(size) }
                }
            }
            for (index, card) in order.enumerated() {
                if index == externalIndex { top += gapHeight + 8 }
                let rect = NSRect(x: 16, y: top, width: 208, height: card.cardHeight)
                top = rect.maxY + 8
                if card.superview == nil {
                    card.frame = rect
                    addSubview(card)
                    card.shadow = NSShadow()
                    card.layer?.shadowColor = NSColor.black.cgColor
                    card.layer?.shadowOpacity = 0.055
                    card.layer?.shadowRadius = 2.5
                    card.layer?.shadowOffset = .zero
                    if animated {
                        card.alphaValue = 0
                        card.fadeIn(animated: true)
                    }
                } else {
                    if card.isRemoving { card.fadeIn(animated: animated) }
                    if card.frame != rect {
                        if animated { card.animator().frame = rect } else { card.frame = rect }
                    }
                }
            }
        }
    }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        dropCleanup?.cancel()
        previewExternalDrop(at: nil)
        return draggingUpdated(sender)
    }

    override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation {
        let source = sender.draggingSource
        let incoming = source == nil || source is CardDragView
        if incoming, !sender.draggingSourceOperationMask.contains(.copy) { return [] }
        if !incoming, source as? StackDragging !== dragging { return .copy }
        scrollNearEdge(at: sender.draggingLocation)
        let point = convert(sender.draggingLocation, from: nil)
        if incoming {
            previewExternalDrop(at: insertionIndex(at: point.y, excluding: nil))
            return .copy
        }
        guard let card = dragging.card, index(of: card) != nil else { return [] }
        let target = insertionIndex(at: point.y, excluding: card)
        if target != landing {
            landing = target
            var order = cards.filter { $0 !== card }
            order.insert(card, at: target)
            arrange(order, animated: !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)
        }
        return .move
    }

    /// 拖拽期间 NSApp.currentEvent 不是当前拖拽位置（可能是起拖事件或其他窗口的事件）
    /// 不能用 autoscroll(with:)；只在光标靠近可视区上下边缘时按当前拖拽位置滚动
    private func scrollNearEdge(at location: NSPoint) {
        guard let clip = enclosingScrollView?.contentView else { return }
        let bounds = clip.bounds
        let point = clip.convert(location, from: nil)
        guard (bounds.minX...bounds.maxX).contains(point.x) else { return }
        let edge: CGFloat = 24
        let top = point.y - bounds.minY
        let bottom = bounds.maxY - point.y
        let distance = min(top, bottom)
        guard distance < edge else { return }
        // clip 随 isFlipped 的文档视图翻转，minY 在顶部
        let step = (edge - max(0, distance)) / edge * 12
        var next = bounds
        next.origin.y += top < bottom ? -step : step
        let origin = clip.constrainBoundsRect(next).origin
        guard origin != bounds.origin else { return }
        clip.scroll(to: origin)
        enclosingScrollView?.reflectScrolledClipView(clip)
    }

    private func insertionIndex(at location: CGFloat, excluding card: StackCard?) -> Int {
        var top: CGFloat = 6
        // 用拖动前的卡片中心判断落点，避免让位动画改变命中范围。
        var target = 0
        for (index, row) in cards.enumerated() {
            if index == externalIndex { top += gapHeight + 8 }
            if location < top + row.cardHeight / 2 { break }
            if row !== card { target += 1 }
            top += row.cardHeight + 8
        }
        return target
    }

    override func draggingExited(_ sender: NSDraggingInfo?) {
        previewExternalDrop(at: nil)
        cancelPreview()
    }

    func cancelPreview() {
        guard landing != nil else { return }
        landing = nil
        arrange(cards, animated: !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)
    }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        if sender.draggingSource as? StackDragging === dragging {
            guard let card = dragging.card, let index = index(of: card), let target = landing else { return false }
            landing = nil
            dragging.didDropInPanel = true
            Stack.shared.move(from: index, to: target > index ? target + 1 : target)
            return true
        }
        if let source = sender.draggingSource as? CardDragView {
            let models = source.draggedItems
            guard !models.isEmpty else {
                previewExternalDrop(at: nil)
                return false
            }
            let point = convert(sender.draggingLocation, from: nil)
            let target = externalIndex ?? insertionIndex(at: point.y, excluding: nil)
            Stack.shared.add(models, at: target)
            return true
        }
        let board = sender.draggingPasteboard
        if sender.draggingSource is NSCollectionView {
            let history = PasteDataStore.main.dataList.value
            let models = board.pasteboardItems?.compactMap { item -> PasteboardModel? in
                guard let value = item.string(forType: .itemID), let id = Int64(value) else { return nil }
                return history.first { $0.id == id }
            } ?? []
            if !models.isEmpty {
                Stack.shared.add(models)
                return true
            }
        }
        return insertFromPasteboard(board)
    }

    private func insertFromPasteboard(_ board: NSPasteboard) -> Bool {
        guard let payload = try? PasteboardModel.read(from: board) else {
            previewExternalDrop(at: nil)
            return false
        }
        let store = PasteDataStore.main
        let accepted = store.addNewItem(
            payload, sourceApp: NSWorkspace.shared.frontmostApplication, stackIndex: externalIndex
        )
        if !accepted {
            previewExternalDrop(at: nil)
        } else if externalIndex != nil {
            // 成功时由列表刷新填入空位，入库失败时收起空位。
            dropCleanup = Task { [weak self, task = store.ingestionTask] in
                await task?.value
                guard !Task.isCancelled else { return }
                self?.previewExternalDrop(at: nil)
            }
        }
        return accepted
    }
}
