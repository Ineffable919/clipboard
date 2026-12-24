//
//  StackDragging.swift
//  Clipboard
//
//  Created by crown on 2026/12/20
//

import AppKit

@MainActor
final class StackDragging: NSObject, NSDraggingSource {
    private let preview = DragPreview()
    private(set) weak var card: StackCard?
    var didDropInPanel = false

    func begin(_ source: StackCard, event: NSEvent) {
        if preview.isLanding { reset() }
        guard !preview.isVisible, source.window != nil else { return }
        let writers = source.model.stackWriters(plain: Stack.shared.plain)
        guard !writers.isEmpty, let image = source.dragImage() else { return }
        let items = writers.map { writer in
            let item = NSDraggingItem(pasteboardWriter: writer)
            item.setDraggingFrame(source.bounds, contents: nil)
            return item
        }
        preview.show(image, from: source)
        card = source
        source.alphaValue = 0
        let session = source.beginDraggingSession(with: items, event: event, source: self)
        session.animatesToStartingPositionsOnCancelOrFail = false
    }

    func draggingSession(
        _ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext
    ) -> NSDragOperation {
        context == .withinApplication ? .move : .copy
    }

    func draggingSession(_ session: NSDraggingSession, willBeginAt screenPoint: NSPoint) {
        preview.anchor(at: screenPoint)
    }

    func draggingSession(_ session: NSDraggingSession, movedTo screenPoint: NSPoint) {
        preview.move(to: screenPoint)
    }

    func draggingSession(_ session: NSDraggingSession, endedAt screenPoint: NSPoint, operation: NSDragOperation) {
        guard let card, let list = card.superview as? StackList, let index = list.index(of: card) else {
            reset()
            return
        }
        list.cancelPreview()
        if !didDropInPanel, operation == .copy {
            Stack.shared.remove(at: [index], consumed: true)
            reset()
            return
        }
        preview.land(in: list) { [weak list, weak card] in
            guard let card, list?.index(of: card) != nil else { return nil }
            return card
        } completion: { [weak self] in
            self?.restore()
        }
    }

    func reset() {
        preview.reset()
        restore()
    }

    private func restore() {
        card?.alphaValue = 1
        card = nil
        didDropInPanel = false
    }
}
