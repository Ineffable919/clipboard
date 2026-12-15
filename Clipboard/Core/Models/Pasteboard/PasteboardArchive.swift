//
//  PasteboardArchive.swift
//  Clipboard
//
//  Created by crown on 2026/12/15
//
//  无法识别的剪贴板内容：按条目与类型顺序原样保存，粘贴时原样写回
//

import AppKit

nonisolated struct PasteboardArchive: Codable, Sendable {
    struct Entry: Codable, Sendable {
        let type: String
        let data: Data
    }

    /// 归档上限，避免私有大数据撑大数据库
    static let maxBytes = 20 * 1024 * 1024

    let items: [[Entry]]

    init(items: [[Entry]]) {
        self.items = items
    }

    init?(data: Data) {
        guard let archive = try? PropertyListDecoder().decode(Self.self, from: data) else { return nil }
        self = archive
    }

    func encoded() -> Data? {
        let encoder = PropertyListEncoder()
        encoder.outputFormat = .binary
        return try? encoder.encode(self)
    }

    var plainText: String? {
        let type = PasteboardType.string.rawValue
        for item in items {
            if let entry = item.first(where: { $0.type == type }),
                let text = String(data: entry.data, encoding: .utf8)
            {
                return text
            }
        }
        return nil
    }

    func pasteboardItems() -> [NSPasteboardItem] {
        items.map { entries in
            let item = NSPasteboardItem()
            for entry in entries {
                item.setData(entry.data, forType: PasteboardType(entry.type))
            }
            return item
        }
    }
}

extension PasteboardArchive {
    init?(pasteboard: NSPasteboard) {
        var total = 0
        var items: [[Entry]] = []
        for item in pasteboard.pasteboardItems ?? [] {
            var entries: [Entry] = []
            for type in item.types {
                guard let data = item.data(forType: type) else { continue }
                total += data.count
                guard total <= Self.maxBytes else {
                    PasteCaptureLog.warn("未知内容超出归档上限，已读取=\(total) 字节")
                    return nil
                }
                entries.append(Entry(type: type.rawValue, data: data))
            }
            if !entries.isEmpty { items.append(entries) }
        }
        guard !items.isEmpty else { return nil }
        self.init(items: items)
    }
}
