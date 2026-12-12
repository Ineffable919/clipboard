//
//  LinkPreviewStore.swift
//  Clipboard
//
//  Created by crown on 2026/12/11
//
//  链接预览按 内存 → SQLite → 网络 读取；除内存查找外均在后台执行
//

import Foundation
import ImageIO
import UniformTypeIdentifiers

nonisolated enum LinkPreviewStore {
    /// 同步查内存，命中时卡片首帧即可显示
    static func cached(_ id: String) -> LinkPreviewMetadata? {
        LinkPreviewCache.shared.metadata(for: id)
    }

    @concurrent
    static func stored(_ id: String) async -> LinkPreviewMetadata? {
        guard let record = await PasteSQLManager.manager.linkPreview(for: id), !Task.isCancelled else {
            return nil
        }
        let metadata = LinkPreviewMetadata(
            title: record.title,
            previewImage: decode(record.image),
            iconImage: decode(record.icon),
            imagesLoaded: record.imagesLoaded
        )
        LinkPreviewCache.shared.insert(metadata, for: id)
        return metadata
    }

    /// 抓取成功后写入内存和 SQLite；失败不保存，下次可见时重试
    @concurrent
    static func fetch(
        _ id: String,
        url: URL,
        content: LinkPreviewLoader.Content,
        onTitle: @escaping @MainActor @Sendable (String?) -> Void
    ) async -> LinkPreviewMetadata {
        let metadata = await LinkPreviewLoader.fetch(for: url, content: content, onTitle: onTitle)
        guard !metadata.isEmpty else { return metadata }
        LinkPreviewCache.shared.insert(metadata, for: id)
        let record = LinkPreviewRecord(
            uniqueId: id,
            title: metadata.title,
            image: encode(metadata.previewImage),
            icon: encode(metadata.iconImage),
            imagesLoaded: metadata.imagesLoaded
        )
        await PasteSQLManager.manager.saveLinkPreview(record)
        return metadata
    }

    /// 带透明通道的图片存 PNG，其余存 JPEG
    private static func encode(_ image: CGImage?) -> Data? {
        guard let image else { return nil }
        let opaque: Set<CGImageAlphaInfo> = [.none, .noneSkipFirst, .noneSkipLast]
        let type: UTType = opaque.contains(image.alphaInfo) ? .jpeg : .png
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data, type.identifier as CFString, 1, nil) else {
            return nil
        }
        let options = [kCGImageDestinationLossyCompressionQuality: 0.8] as CFDictionary
        CGImageDestinationAddImage(destination, image, options)
        return CGImageDestinationFinalize(destination) ? data as Data : nil
    }

    /// 后台立即解码，避免主线程绘制时再解码
    private static func decode(_ data: Data?) -> CGImage? {
        guard let data,
            let source = CGImageSourceCreateWithData(data as CFData, [kCGImageSourceShouldCache: false] as CFDictionary)
        else { return nil }
        return CGImageSourceCreateImageAtIndex(source, 0, [kCGImageSourceShouldCacheImmediately: true] as CFDictionary)
    }
}
