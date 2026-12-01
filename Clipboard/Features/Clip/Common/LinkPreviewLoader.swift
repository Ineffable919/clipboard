//
//  LinkPreviewLoader.swift
//  Clipboard
//
//  Created by crown on 2026/10/26
//

import AppKit
import ImageIO
@preconcurrency import LinkPresentation
import UniformTypeIdentifiers

nonisolated enum LinkPreviewLoader {
    enum ImagePolicy {
        case previewThenIcon
        case iconOrPreview
        case none
    }

    /// `onTitle` 在拿到网页元数据后立即回调，图片加载完成前即可先展示标题
    @concurrent
    static func fetch(
        for url: URL,
        imagePolicy: ImagePolicy,
        maxPixels: Int,
        onTitle: @escaping @MainActor @Sendable (String?) -> Void
    ) async -> sending LinkPreviewMetadata {
        do {
            let metadata = try await fetchMetadata(for: url)
            try Task.checkCancellation()
            let title = metadata.title
            await onTitle(title)
            try Task.checkCancellation()

            switch imagePolicy {
            case .previewThenIcon:
                let preview = await loadImage(from: metadata.imageProvider, maxPixels: maxPixels)
                try Task.checkCancellation()
                let icon = preview == nil ? await loadImage(from: metadata.iconProvider, maxPixels: maxPixels) : nil
                return LinkPreviewMetadata(title: metadata.title, previewImage: preview, iconImage: icon)
            case .iconOrPreview:
                // 按 provider 是否存在选择来源，图标解码失败时不再加载预览图
                let icon = await loadImage(
                    from: metadata.iconProvider ?? metadata.imageProvider,
                    maxPixels: maxPixels
                )
                return LinkPreviewMetadata(title: metadata.title, previewImage: nil, iconImage: icon)
            case .none:
                return LinkPreviewMetadata(title: metadata.title, previewImage: nil, iconImage: nil)
            }
        } catch {
            return LinkPreviewMetadata(title: nil, previewImage: nil, iconImage: nil)
        }
    }

    private static func fetchMetadata(for url: URL) async throws -> LPLinkMetadata {
        let provider = LPMetadataProvider()
        provider.timeout = 5.0
        nonisolated(unsafe) let unsafeProvider = provider

        try Task.checkCancellation()
        return try await withTaskCancellationHandler {
            try await provider.startFetchingMetadata(for: url)
        } onCancel: {
            unsafeProvider.cancel()
        }
    }

    private static func loadImage(from provider: NSItemProvider?, maxPixels: Int) async -> NSImage? {
        guard let provider, !Task.isCancelled else { return nil }
        let progress = Progress(totalUnitCount: 1)
        let data: Data? = await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                let load = provider.loadDataRepresentation(for: .image) { data, _ in
                    continuation.resume(returning: data)
                }
                progress.addChild(load, withPendingUnitCount: 1)
                if Task.isCancelled { load.cancel() }
            }
        } onCancel: {
            progress.cancel()
        }
        guard let data, !Task.isCancelled else { return nil }
        return downsample(data, maxPixels: maxPixels)
    }

    /// 后台降采样并提前解码，避免主线程绘制大图拖慢滚动
    private static func downsample(_ data: Data, maxPixels: Int) -> NSImage? {
        let options = [kCGImageSourceShouldCache: false] as CFDictionary
        guard let source = CGImageSourceCreateWithData(data as CFData, options) else { return nil }
        let thumbnailOptions =
            [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: maxPixels,
                kCGImageSourceShouldCacheImmediately: true
            ] as CFDictionary
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, thumbnailOptions) else { return nil }
        return NSImage(cgImage: image, size: .zero)
    }
}
