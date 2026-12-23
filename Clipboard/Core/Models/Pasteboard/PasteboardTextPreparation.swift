//
//  PasteboardTextPreparation.swift
//  Clipboard
//
//  Created by crown on 2026/9/30
//

import AppKit

enum PasteboardTextPreparation {
    nonisolated static func prepareForSave(_ text: String) -> PasteContent? {
        guard !text.allSatisfy(\.isWhitespace) else { return nil }
        let data = Data(text.utf8)
        return PasteContent(
            type: .string,
            data: data,
            showData: Data(text.prefix(250).utf8),
            searchText: text,
            length: text.utf16.count,
            tag: PasteboardModel.calculateTextTag(text)
        )
    }

    nonisolated struct Content: Sendable {
        let showData: Data?
        let tag: String
        let searchText: String
        let length: Int
        let uniqueId: String
    }

    nonisolated static func prepare(_ data: Data, type: PasteboardType) -> Content? {
        autoreleasepool {
            let text: String
            let preview: NSAttributedString
            if type == .string {
                guard let decoded = String(data: data, encoding: .utf8) else { return nil }
                text = decoded
                preview = NSAttributedString(string: String(text.prefix(300)))
            } else {
                guard let richText = NSAttributedString(with: data, type: type) else { return nil }
                text = richText.string
                preview = richText
            }
            guard !text.allSatisfy(\.isWhitespace) else { return nil }
            let showData: Data?
            if preview.length > 300 {
                showData = preview.attributedSubstring(from: NSRange(location: 0, length: 300))
                    .toData(with: type)
            } else {
                showData = type == .string ? preview.toData(with: type) : data
            }
            // 富文本按正文去重，与 generateUniqueId 的规则一致
            let identity = type == .string ? data : text.data(using: .utf8) ?? data
            return Content(
                showData: showData,
                tag: PasteboardModel.calculateTextTag(text, fallback: type == .string ? "string" : "rich"),
                searchText: PasteboardModel.normalizeSearchText(text),
                length: text.utf16.count,
                uniqueId: identity.sha256Hex
            )
        }
    }
}
