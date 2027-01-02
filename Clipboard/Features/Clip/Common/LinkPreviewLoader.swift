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

enum LinkPreviewLoader {
    enum Content: Sendable {
        case title
        /// 预览图和图标都加载，主卡片与浮窗共用同一份结果
        case images(previewPixels: Int, iconPixels: Int)
    }

    /// `onTitle` 在拿到网页元数据后立即回调，图片加载完成前即可先展示标题
    static func fetch(
        for url: URL,
        content: Content,
        onTitle: @escaping @MainActor @Sendable (String?) -> Void
    ) async -> LinkPreviewMetadata {
        do {
            let metadata = try await fetchMetadata(for: url)
            try Task.checkCancellation()
            let title = metadata.title
            await onTitle(title)
            try Task.checkCancellation()

            guard case let .images(previewPixels, iconPixels) = content else {
                return LinkPreviewMetadata(title: title, previewImage: nil, iconImage: nil, imagesLoaded: false)
            }
            let preview = await loadImage(from: metadata.imageProvider, maxPixels: previewPixels)
            try Task.checkCancellation()
            let icon = await loadImage(from: metadata.iconProvider, maxPixels: iconPixels)
            try Task.checkCancellation()
            // 网页有图片但全部加载失败时视为未完成，下次可见时重试
            let hasNoImages = metadata.imageProvider == nil && metadata.iconProvider == nil
            return LinkPreviewMetadata(
                title: title,
                previewImage: preview,
                iconImage: icon,
                imagesLoaded: preview != nil || icon != nil || hasNoImages
            )
        } catch {
            return .empty
        }
    }

    private static let hardTimeout = 5.0

    private static func fetchMetadata(for url: URL) async throws -> LPLinkMetadata {
        let race = FetchRace(timeout: hardTimeout)
        let hardTimeout = hardTimeout

        try Task.checkCancellation()
        let box = try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                race.install(continuation)
                guard !Task.isCancelled else {
                    race.cancel()
                    return
                }
                // LPMetadataProvider 的 timeout 与 cancel() 对不可达地址都不及时（实测约 60s），
                // 因此不再等它返回，超时后直接放弃，避免长期占用并发名额
                let watchdog = Task {
                    try await Task.sleep(for: .seconds(hardTimeout))
                    race.cancel()
                }
                Task {
                    do {
                        let metadata = try await race.fetch(url)
                        race.finish(.success(MetadataBox(value: metadata)))
                    } catch {
                        race.finish(.failure(error))
                    }
                    watchdog.cancel()
                }
            }
        } onCancel: {
            race.cancel()
        }
        return box.value
    }

    private static func loadImage(from provider: NSItemProvider?, maxPixels: Int) async -> CGImage? {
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
    private static func downsample(_ data: Data, maxPixels: Int) -> CGImage? {
        let options = [kCGImageSourceShouldCache: false] as CFDictionary
        guard let source = CGImageSourceCreateWithData(data as CFData, options) else { return nil }
        let thumbnailOptions =
            [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: maxPixels,
                kCGImageSourceShouldCacheImmediately: true
            ] as CFDictionary
        return CGImageSourceCreateThumbnailAtIndex(source, 0, thumbnailOptions)
    }
}

private struct MetadataBox: @unchecked Sendable {
    let value: LPLinkMetadata
}

private final class FetchRace: @unchecked Sendable {
    private let lock = NSLock()
    private var continuation: CheckedContinuation<MetadataBox, Error>?

    private let provider = LPMetadataProvider()

    init(timeout: TimeInterval) {
        provider.timeout = timeout
    }

    func fetch(_ url: URL) async throws -> LPLinkMetadata {
        try await provider.startFetchingMetadata(for: url)
    }

    func cancel() {
        guard let pending = takeContinuation() else { return }
        pending.resume(throwing: CancellationError())
        provider.cancel()
    }

    func install(_ continuation: CheckedContinuation<MetadataBox, Error>) {
        lock.lock()
        defer { lock.unlock() }
        self.continuation = continuation
    }

    func finish(_ result: Result<MetadataBox, Error>) {
        takeContinuation()?.resume(with: result)
    }

    private func takeContinuation() -> CheckedContinuation<MetadataBox, Error>? {
        lock.withLock {
            defer { continuation = nil }
            return continuation
        }
    }
}
