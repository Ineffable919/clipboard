//
//  PasteboardModel+Pasteboard.swift
//  Clipboard
//
//  Created by crown on 2026/3/11
//

import AppKit

extension PasteboardModel {
    convenience init?(with pasteboard: NSPasteboard, sourceApp: NSRunningApplication? = nil) {
        guard let item = pasteboard.pasteboardItems?.first else {
            PasteCaptureLog.warn("读取失败，没有条目")
            return nil
        }

        guard let type = Self.readType(from: pasteboard, item: item) else {
            PasteCaptureLog.warn("读取失败，首个条目的类型不受支持")
            return nil
        }

        var content: Data?
        var searchText = ""
        var length = 0

        if type.isFile() {
            guard let paths = Self.extractFilePaths(from: pasteboard, item: item),
                !paths.isEmpty
            else {
                PasteCaptureLog.warn("读取失败，没有可读取的文件 URL")
                return nil
            }

            searchText = Self.normalizeSearchText(paths.joined(separator: " "))

            let filePathsString = paths.joined(separator: "\n")
            content = filePathsString.data(using: .utf8) ?? Data()
        } else {
            content = item.data(forType: type)
        }
        guard content != nil else {
            PasteCaptureLog.warn("取不到声明类型的数据，类型=\(type.rawValue)")
            return nil
        }

        var showData: Data?
        if type.isText() {
            guard let text = Self.prepareText(content, type: type) else { return nil }
            length = text.source.length
            showData = text.showData
            searchText = Self.normalizeSearchText(text.source.string)
        }

        let calculatedTag = Self.calculateTag(type: type, content: content ?? Data())

        let app = sourceApp ?? NSWorkspace.shared.frontmostApplication

        self.init(
            pasteboardType: type,
            data: content ?? Data(),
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

    private static func readType(from pasteboard: NSPasteboard, item: NSPasteboardItem) -> PasteboardType? {
        if let paths = extractFilePaths(from: pasteboard, item: item), !paths.isEmpty {
            return .fileURL
        }
        return item.availableType(from: PasteboardType.supportTypes)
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
        default:
            return ""
        }
    }
}
