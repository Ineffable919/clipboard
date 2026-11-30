//
//  ClipCollectionView+Drag.swift
//  Clipboard
//
//  Created by crown on 2026/11/28
//

import AppKit

// MARK: - Drop Line

extension ClipCollectionView {
    func showDropLine(before indexPath: IndexPath) {
        guard
            let frame = collectionViewLayout?.layoutAttributesForInterItemGap(
                before: indexPath
            )?.frame,
            !frame.isEmpty, let layer
        else {
            hideDropLine()
            return
        }
        guard dropLine.superlayer == nil || dropLine.frame != frame else {
            return
        }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        if dropLine.superlayer == nil {
            layer.addSublayer(dropLine)
        }
        dropLine.frame = frame
        dropLine.cornerRadius = frame.width / 2
        dropLine.zPosition = 10
        effectiveAppearance.performAsCurrentDrawingAppearance {
            dropLine.backgroundColor =
                NSColor.controlAccentColor.withAlphaComponent(0.65).cgColor
        }
        dropLine.isHidden = false
        CATransaction.commit()
    }

    func hideDropLine() {
        dropLine.removeFromSuperlayer()
    }
}

// MARK: - Dragging

extension ClipCollectionView {
    override func draggingExited(_ sender: (any NSDraggingInfo)?) {
        super.draggingExited(sender)
        hideDropLine()
        onDropEnded?()
    }

    override func draggingEnded(_ sender: any NSDraggingInfo) {
        super.draggingEnded(sender)
        hideDropLine()
        onDropEnded?()
    }

    override func draggingSession(
        _ session: NSDraggingSession,
        willBeginAt screenPoint: NSPoint
    ) {
        super.draggingSession(session, willBeginAt: screenPoint)
        onInteractionFocus?()
    }

    override func draggingSession(
        _ session: NSDraggingSession,
        movedTo screenPoint: NSPoint
    ) {
        super.draggingSession(session, movedTo: screenPoint)
        onDragMoved?(screenPoint)
    }

    override func draggingSession(
        _ session: NSDraggingSession,
        endedAt screenPoint: NSPoint,
        operation: NSDragOperation
    ) {
        hideDropLine()
        super.draggingSession(
            session,
            endedAt: screenPoint,
            operation: operation
        )

        if #unavailable(macOS 26.0) {
            onDragEnded?(screenPoint)
        }
    }
}
