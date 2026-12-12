//
//  LinkPreviewMetadata.swift
//  Clipboard
//
//  Created by crown on 2026/4/12
//
//  链接预览加载结果
//

import AppKit

nonisolated struct LinkPreviewMetadata: Sendable {
    let title: String?
    let previewImage: CGImage?
    let iconImage: CGImage?
    /// 是否已尝试加载图片；只抓标题的结果不能满足需要图片的视图
    let imagesLoaded: Bool

    static let empty = LinkPreviewMetadata(title: nil, previewImage: nil, iconImage: nil, imagesLoaded: false)

    var isEmpty: Bool { title == nil && previewImage == nil && iconImage == nil }

    /// 解码后的位图字节数，用作内存缓存成本
    var cost: Int {
        [previewImage, iconImage].reduce(256) { total, image in
            total + (image.map { $0.bytesPerRow * $0.height } ?? 0)
        }
    }

    /// 最近复制的链接优先加载
    @MainActor
    static func isUrgent(_ model: PasteboardModel) -> Bool {
        Int64(Date.now.timeIntervalSince1970) - model.timestamp < 60
    }

    /// 预览图按卡片宽度降采样，图标按 64pt 降采样
    @MainActor
    static var imageContent: LinkPreviewLoader.Content {
        let scale = NSScreen.screens.map(\.backingScaleFactor).max() ?? 2
        return .images(
            previewPixels: Int((Const.cardSize * scale).rounded(.up)),
            iconPixels: Int((64 * scale).rounded(.up))
        )
    }
}
