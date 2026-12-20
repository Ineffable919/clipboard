//
//  StackDragging.swift
//  Clipboard
//
//  Created by crown on 2026/12/20
//

import AppKit

@MainActor
final class StackDragging: NSObject, NSDraggingSource {
    private let previewOpacity: CGFloat = 0.9
    private(set) weak var card: StackCard?
    var didDropInPanel = false
    private var preview: NSWindow?
    private var link: CADisplayLink?
    private var offset = NSPoint.zero
    private var startFrame = NSRect.zero
    private var startTime: CFTimeInterval = 0

    func begin(_ source: StackCard, event: NSEvent) {
        if link != nil { reset() }
        guard preview == nil, let panel = source.window else { return }
        let writers = source.model.stackWriters(plain: Stack.shared.plain)
        guard !writers.isEmpty, let image = source.dragImage() else { return }
        let items = writers.map { writer in
            let item = NSDraggingItem(pasteboardWriter: writer)
            item.setDraggingFrame(source.bounds, contents: nil)
            return item
        }
        let frame = panel.convertToScreen(source.convert(source.bounds, to: nil))
        let window = NSWindow(contentRect: frame, styleMask: .borderless, backing: .buffered, defer: false)
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.ignoresMouseEvents = true
        window.isReleasedWhenClosed = false
        window.level = NSWindow.Level(rawValue: panel.level.rawValue + 1)
        window.alphaValue = previewOpacity
        window.contentView = NSImageView(image: image)
        preview = window
        card = source
        window.orderFrontRegardless()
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
        guard let frame = preview?.frame else { return }
        offset = NSPoint(x: frame.minX - screenPoint.x, y: frame.minY - screenPoint.y)
    }

    func draggingSession(_ session: NSDraggingSession, movedTo screenPoint: NSPoint) {
        preview?.setFrameOrigin(NSPoint(x: screenPoint.x + offset.x, y: screenPoint.y + offset.y))
    }

    func draggingSession(_ session: NSDraggingSession, endedAt screenPoint: NSPoint, operation: NSDragOperation) {
        guard let card, let list = card.superview as? StackList, let index = list.index(of: card),
              let preview else {
            reset()
            return
        }
        list.cancelPreview()
        if !didDropInPanel, operation == .copy {
            Stack.shared.remove(at: [index], consumed: true)
            reset()
            return
        }
        guard !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else {
            reset()
            return
        }
        startFrame = preview.frame
        startTime = CACurrentMediaTime()
        let displayLink = list.displayLink(target: self, selector: #selector(land(_:)))
        link = displayLink
        displayLink.add(to: .main, forMode: .common)
    }

    @objc private func land(_ link: CADisplayLink) {
        let progress = min(1, max(0, (link.targetTimestamp - startTime) / 0.22))
        guard progress < 1, let card, let panel = card.window, panel.isVisible,
              let list = card.superview as? StackList, list.index(of: card) != nil else {
            reset()
            return
        }
        let target = panel.convertToScreen(card.convert(card.bounds, to: nil))
        let remaining = pow(1 - progress, 3)
        preview?.setFrameOrigin(NSPoint(
            x: target.minX + (startFrame.minX - target.minX) * remaining,
            y: target.minY + (startFrame.minY - target.minY) * remaining
        ))
        preview?.alphaValue = card.visibleRect.isEmpty ? previewOpacity * remaining : previewOpacity
    }

    func reset() {
        link?.invalidate()
        link = nil
        preview?.orderOut(nil)
        preview = nil
        card?.alphaValue = 1
        card = nil
        didDropInPanel = false
    }
}
