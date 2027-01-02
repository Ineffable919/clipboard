//
//  FloatingUndoButton.swift
//  Clipboard
//
//  Created by crown on 2026/12/28
//

import AppKit
import Combine

final class FloatingUndoButton: NSButton {
    private var cancellable: AnyCancellable?

    var pointSize: CGFloat = 15 {
        didSet { updateIcon() }
    }

    init() {
        super.init(frame: .zero)
        isBordered = false
        title = ""
        imageScaling = .scaleNone
        contentTintColor = .secondaryLabelColor
        let label = String(localized: "stackUndo")
        toolTip = label
        setAccessibilityLabel(label)
        target = self
        action = #selector(undo)
        isHidden = true
        alphaValue = 0
        updateIcon()
        cancellable = PasteDataStore.main.canUndoDelete
            .removeDuplicates()
            .sink { [weak self] in self?.setVisible($0) }
    }

    @available(*, unavailable)
    required init?(coder _: NSCoder) {
        fatalError()
    }

    private func updateIcon() {
        image = NSImage(systemSymbolName: "arrow.uturn.backward", accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: pointSize, weight: .regular))
    }

    private func setVisible(_ visible: Bool) {
        if visible { isHidden = false }
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.2
            animator().alphaValue = visible ? 1 : 0
        } completionHandler: { [weak self] in
            Task { @MainActor in
                guard let self, !PasteDataStore.main.canUndoDelete.value else { return }
                self.isHidden = true
            }
        }
    }

    @objc private func undo() {
        PasteDataStore.main.undoDeletion()
    }
}
