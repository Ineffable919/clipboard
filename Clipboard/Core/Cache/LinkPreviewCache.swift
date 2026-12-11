//
//  LinkPreviewCache.swift
//  Clipboard
//
//  Created by crown on 2026/12/11
//
//  已解码的链接预览，按 unique_id 缓存；NSCache 线程安全，可在后台写入
//

import Foundation

nonisolated final class LinkPreviewCache: @unchecked Sendable {
    static let shared = LinkPreviewCache()

    private let cache = NSCache<NSString, Entry>()

    private init() {
        cache.totalCostLimit = 16 * 1024 * 1024
    }

    func metadata(for id: String) -> LinkPreviewMetadata? {
        cache.object(forKey: id as NSString)?.metadata
    }

    func insert(_ metadata: LinkPreviewMetadata, for id: String) {
        if !metadata.imagesLoaded, self.metadata(for: id)?.imagesLoaded == true { return }
        cache.setObject(Entry(metadata), forKey: id as NSString, cost: metadata.cost)
    }

    func removeAll() {
        cache.removeAllObjects()
    }

    nonisolated private final class Entry {
        let metadata: LinkPreviewMetadata

        init(_ metadata: LinkPreviewMetadata) {
            self.metadata = metadata
        }
    }
}
