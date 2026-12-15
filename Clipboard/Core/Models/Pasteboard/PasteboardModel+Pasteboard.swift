//
//  PasteboardModel+Pasteboard.swift
//  Clipboard
//
//  Created by crown on 2026/3/11
//

import AppKit

extension PasteboardModel {
    struct Payload {
        let type: PasteboardType
        let data: Data
        let searchText: String
    }

    convenience init?(with payload: Payload, sourceApp: NSRunningApplication? = nil) {
        let type = payload.type
        var searchText = payload.searchText
        var length = 0
        var showData: Data?
        if type.isText() {
            guard let text = Self.prepareText(payload.data, type: type) else { return nil }
            length = text.source.length
            showData = text.showData
            searchText = Self.normalizeSearchText(text.source.string)
        }

        let calculatedTag = Self.calculateTag(type: type, content: payload.data)

        let app = sourceApp ?? NSWorkspace.shared.frontmostApplication

        self.init(
            pasteboardType: type,
            data: payload.data,
            showData: showData ?? Data(),
            timestamp: Int64(Date().timeIntervalSince1970),
            appPath: app?.bundleURL?.path ?? "",
            appName: app?.localizedName ?? "",
            searchText: searchText,
            length: length,
            group: -1,
            tag: calculatedTag,
            sourceBundleID: app?.bundleIdentifier
        )
    }

    static func read(from pasteboard: NSPasteboard) -> Payload? {
        guard let item = pasteboard.pasteboardItems?.first else {
            PasteCaptureLog.warn("读取失败，没有条目")
            return nil
        }

        let paths = extractFilePaths(from: pasteboard, item: item)
        let type: PasteboardType
        if let paths, !paths.isEmpty {
            type = .fileURL
        } else if let preferred = item.availableType(from: PasteboardType.supportTypes) {
            type = preferred
        } else {
            return readArchive(from: pasteboard)
        }

        if type.isFile() {
            guard let paths = paths ?? extractFilePaths(from: pasteboard, item: item), !paths.isEmpty else {
                PasteCaptureLog.warn("读取失败，没有可读取的文件 URL")
                return nil
            }
            return Payload(
                type: type,
                data: Data(paths.joined(separator: "\n").utf8),
                searchText: normalizeSearchText(paths.joined(separator: " "))
            )
        }
        return readData(from: item, preferred: type)
    }

    /// 无支持类型（如聊天应用的图文混排消息）时原样归档，只供粘贴
    private static func readArchive(from pasteboard: NSPasteboard) -> Payload? {
        guard let archive = PasteboardArchive(pasteboard: pasteboard), let data = archive.encoded() else {
            PasteCaptureLog.warn("读取失败，首个条目的类型不受支持且无法归档")
            return nil
        }
        let types = archive.items.flatMap { $0.map(\.type) }
        PasteCaptureLog.info("无支持的类型，按未知内容归档，条目=\(archive.items.count)，类型=\(types)")
        return Payload(type: .archive, data: data, searchText: "")
    }

    private static func readData(from item: NSPasteboardItem, preferred type: PasteboardType) -> Payload? {
        let isRichText = type == .rtf || type == .rtfd
        if let data = item.data(forType: type), !isRichText || !data.isEmpty {
            return Payload(type: type, data: data, searchText: "")
        }

        if isRichText {
            let types = item.types
            for fallback in [PasteboardType.rtf, .rtfd, .string] where fallback != type && types.contains(fallback) {
                guard let data = item.data(forType: fallback), !data.isEmpty else { continue }
                PasteCaptureLog.info("首选文本类型未提供数据，首选=\(type.rawValue)，改用=\(fallback.rawValue)")
                return Payload(type: fallback, data: data, searchText: "")
            }
        }

        PasteCaptureLog.warn("取不到声明类型的数据，类型=\(type.rawValue)")
        return nil
    }

    private static func prepareText(
        _ content: Data?, type: PasteboardType
    ) -> (source: NSAttributedString, showData: Data?)? {
        let text = NSAttributedString(with: content, type: type) ?? NSAttributedString()
        guard !text.string.allSatisfy(\.isWhitespace) else {
            PasteCaptureLog.warn("文本解码失败或内容为空白，类型=\(type.rawValue)")
            return nil
        }
        let preview =
            text.length > 300
            ? text.attributedSubstring(from: NSRange(location: 0, length: 300)) : text
        return (text, preview.toData(with: type))
    }

    // MARK: - 从剪贴板提取文件路径

    static func extractFilePaths(
        from pasteboard: NSPasteboard,
        item: NSPasteboardItem
    ) -> [String]? {
        if let urls = pasteboard.readObjects(
            forClasses: [NSURL.self],
            options: [.urlReadingFileURLsOnly: true]
        ) as? [URL], !urls.isEmpty {
            return urls.map(\.path)
        }

        let appleURLType = NSPasteboard.PasteboardType("Apple URL pasteboard type")
        if let paths = parseFileURLStrings(from: item, type: appleURLType) {
            return paths
        }

        let gnomeType = NSPasteboard.PasteboardType("x-special/gnome-copied-files")
        if let str = item.string(forType: gnomeType) {
            let lines = str.components(separatedBy: "\n")
                .dropFirst()
            let paths = lines.compactMap { extractPathFromFileURL($0) }
            if !paths.isEmpty {
                return paths
            }
        }

        let skipTypes: Set<String> = [
            NSPasteboard.PasteboardType.string.rawValue,
            NSPasteboard.PasteboardType.rtf.rawValue,
            NSPasteboard.PasteboardType.rtfd.rawValue,
            "public.utf8-plain-text",
            "public.html"
        ]
        let hasTextContent = item.types.contains { skipTypes.contains($0.rawValue) }
        guard !hasTextContent else { return nil }
        for itemType in item.types where !skipTypes.contains(itemType.rawValue) {
            if let str = item.string(forType: itemType) ?? (item.propertyList(forType: itemType) as? String) {
                let paths = str.components(separatedBy: "\n")
                    .compactMap { extractPathFromFileURL($0) }
                if !paths.isEmpty {
                    return paths
                }
            }
        }

        return nil
    }

    private static func parseFileURLStrings(
        from item: NSPasteboardItem,
        type: NSPasteboard.PasteboardType
    ) -> [String]? {
        guard let str = item.string(forType: type) else { return nil }
        let paths = str.components(separatedBy: "\n")
            .compactMap { extractPathFromFileURL($0) }
        return paths.isEmpty ? nil : paths
    }

    private static func extractPathFromFileURL(_ raw: String) -> String? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.hasPrefix("file:") else { return nil }

        if let url = URL(string: trimmed), url.isFileURL {
            return url.path
        }

        let stripped = trimmed.replacing("file:", with: "")
        let path =
            stripped.hasPrefix("//")
            ? String(stripped.dropFirst(2))
            : stripped
        return path.hasPrefix("/") ? path : nil
    }

    nonisolated static func calculateTextTag(_ text: String) -> String {
        if text.isCSSHexColor { return "color" }
        if text.asCompleteURL() != nil { return "link" }
        return "string"
    }

    static func calculateTag(type: PasteboardType, content: Data) -> String {
        switch type {
        case .rtf, .rtfd:
            if let attr = NSAttributedString(with: content, type: type) {
                if attr.string.isCSSHexColor {
                    return "color"
                }
                if attr.string.asCompleteURL() != nil {
                    return "link"
                }
            }
            return "rich"
        case .string:
            guard let str = String(data: content, encoding: .utf8) else {
                return "string"
            }
            return calculateTextTag(str)
        case .png, .tiff:
            return "image"
        case .fileURL:
            return "file"
        case .archive:
            return "unknown"
        default:
            return ""
        }
    }
}
