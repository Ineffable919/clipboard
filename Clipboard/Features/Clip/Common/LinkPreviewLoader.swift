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

    private static let hardTimeout = 5.0

    private static func fetchMetadata(for url: URL) async throws -> LPLinkMetadata {
        let provider = LPMetadataProvider()
        provider.timeout = 5.0
        nonisolated(unsafe) let unsafeProvider = provider
        let race = FetchRace()
        let hardTimeout = hardTimeout

        try Task.checkCancellation()
        let box = try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                race.install(continuation)
                // LPMetadataProvider 的 timeout 与 cancel() 对不可达地址都不及时（实测约 60s），
                // 因此不再等它返回，超时后直接放弃，避免长期占用并发名额
                let watchdog = Task {
                    try await Task.sleep(for: .seconds(hardTimeout))
                    race.finish(.failure(CancellationError()))
                    unsafeProvider.cancel()
                }
                Task {
                    do {
                        let metadata = try await unsafeProvider.startFetchingMetadata(for: url)
                        race.finish(.success(MetadataBox(value: metadata)))
                    } catch {
                        race.finish(.failure(error))
                    }
                    watchdog.cancel()
                }
            }
        } onCancel: {
            race.finish(.failure(CancellationError()))
            unsafeProvider.cancel()
        }
        return box.value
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

nonisolated private struct MetadataBox: @unchecked Sendable {
    let value: LPLinkMetadata
}

nonisolated private final class FetchRace: @unchecked Sendable {
    private let lock = NSLock()
    private var continuation: CheckedContinuation<MetadataBox, Error>?

    func install(_ continuation: CheckedContinuation<MetadataBox, Error>) {
        lock.lock()
        defer { lock.unlock() }
        self.continuation = continuation
    }

    func finish(_ result: Result<MetadataBox, Error>) {
        lock.lock()
        let pending = continuation
        continuation = nil
        lock.unlock()
        pending?.resume(with: result)
    }
}
