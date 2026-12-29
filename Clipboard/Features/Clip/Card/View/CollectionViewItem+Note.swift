//
//  CollectionViewItem+Note.swift
//  Clipboard
//
//  Created by crown on 2026/12/29
//

import AppKit

// MARK: - Note Editing

extension CollectionViewItem {
    func isNoteField(at windowPoint: NSPoint) -> Bool {
        headView.isNoteField(at: windowPoint)
    }

    /// 标题和输入框区域不响应双击粘贴
    func isNoteArea(at windowPoint: NSPoint) -> Bool {
        headView.isTitle(at: windowPoint) || headView.isNoteField(at: windowPoint)
    }

    func beginNoteEditing(at windowPoint: NSPoint) -> Bool {
        guard let model = item, headView.isTitle(at: windowPoint) else { return false }
        delegate?.noteEditingDidChange(true)
        headView.beginNoteEditing(for: model) { [weak delegate] note, commit in
            if commit {
                delegate?.updateNote(model, note: note)
            }
            delegate?.noteEditingDidChange(false)
        }
        return true
    }

    func endNoteEditing() {
        headView.endNoteEditing()
    }
}
