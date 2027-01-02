//
//  TopBarView+Undo.swift
//  Clipboard
//
//  Created by crown on 2026/12/28
//

import AppKit
import Combine

extension TopBarView {
    func setupLeadingControls() {
        leadingControls.orientation = .horizontal
        leadingControls.spacing = Const.space8
        leadingControls.alignment = .centerY
        leadingControls.addArrangedSubview(pauseBtn)
        leadingControls.addArrangedSubview(undoBtn)
        addSubview(leadingControls)

        let title = String(localized: "stackUndo")
        undoBtn.toolTip = title
        undoBtn.setAccessibilityElement(true)
        undoBtn.setAccessibilityRole(.button)
        undoBtn.setAccessibilityLabel(title)
        undoBtn.action = { PasteDataStore.main.undoDeletion() }
        undoBtn.isHidden = true
        undoBtn.alphaValue = 0
        PasteDataStore.main.canUndoDelete
            .removeDuplicates()
            .sink { [weak self] in self?.setUndoVisible($0) }
            .store(in: &cancellables)
    }

    private func setUndoVisible(_ visible: Bool) {
        if visible {
            undoBtn.isHidden = false
            updateChipWidths()
        }
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.2
            undoBtn.animator().alphaValue = visible ? 1 : 0
        } completionHandler: { [weak self] in
            Task { @MainActor in
                guard let self, !PasteDataStore.main.canUndoDelete.value else { return }
                self.undoBtn.isHidden = true
                self.updateChipWidths()
            }
        }
    }
}
