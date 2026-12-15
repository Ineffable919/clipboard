//
//  PasteboardType.swift
//  Clipboard
//
//  Created by crown on 2025/9/13
//

import AppKit

typealias PasteboardType = NSPasteboard.PasteboardType

extension PasteboardType {
    static let itemID = PasteboardType("com.clipboard.item-id")
    /// 无法识别的内容：原样归档所有条目与类型，仅用于写回
    static let archive = PasteboardType("com.clipboard.archive")

    static var supportTypes: [PasteboardType] = [
        .rtf, .rtfd, .fileURL, .png, .tiff, .string
    ]

    func isImage() -> Bool {
        self == .png || self == .tiff
    }

    func isText() -> Bool {
        !isImage() && !isFile() && !isArchive()
    }

    func isPlainText() -> Bool {
        self == .string
    }

    func isFile() -> Bool {
        self == .fileURL
    }

    func isArchive() -> Bool {
        self == .archive
    }
}
