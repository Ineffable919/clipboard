//
//  LinkPreviewMetadata.swift
//  Clipboard
//
//  Created by crown on 2026/4/12
//
//  链接预览加载结果
//

import AppKit

nonisolated struct LinkPreviewMetadata {
    let title: String?
    let previewImage: NSImage?
    let iconImage: NSImage?

    var isEmpty: Bool { title == nil && previewImage == nil && iconImage == nil }

    /// 最近复制的链接优先加载
    @MainActor
    static func isUrgent(_ model: PasteboardModel) -> Bool {
        Int64(Date.now.timeIntervalSince1970) - model.timestamp < 60
    }

    @MainActor
    static var maxPixels: Int {
        let scale = NSScreen.screens.map(\.backingScaleFactor).max() ?? 2
        return Int((Const.cardSize * scale).rounded(.up))
    }
}
