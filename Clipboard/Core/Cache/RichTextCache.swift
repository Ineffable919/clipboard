//
//  RichTextCache.swift
//  Clipboard
//
//  Created by crown on 2026/12/23
//

import AppKit

/// 复用最近一条完整富文本的解析与显示结果，避免反复开关大 RTF 预览时重复解析
enum RichTextCache {
    private struct Entry {
        let id: String
        let type: PasteboardType
        let text: NSAttributedString
        var display: NSAttributedString?
    }

    private nonisolated struct Parsed: @unchecked Sendable {
        let text: NSAttributedString?
    }

    private static var entry: Entry?
    private static var expiry: Task<Void, Never>?
    private static let backgroundThreshold = 256 * 1024

    /// 大 RTF 首次预览需要后台解析，小内容仍同步显示
    static func needsLoad(_ model: PasteboardModel) -> Bool {
        guard model.type == .rich, model.pasteboardType == .rtf || model.pasteboardType == .rtfd,
            model.data.count >= backgroundThreshold
        else { return false }
        return !matches(model)
    }

    /// 后台解析后写入缓存，任务取消时丢弃结果，避免覆盖更新的预览
    static func load(_ model: PasteboardModel) async {
        let data = model.data
        let type = model.pasteboardType
        let worker = Task.detached(priority: .userInitiated) {
            autoreleasepool { Parsed(text: NSAttributedString(with: data, type: type)) }
        }
        let parsed = await withTaskCancellationHandler {
            await worker.value
        } onCancel: {
            worker.cancel()
        }
        guard !Task.isCancelled, let text = parsed.text else { return }
        expiry?.cancel()
        entry = Entry(id: model.uniqueId, type: type, text: text)
    }

    private static func matches(_ model: PasteboardModel) -> Bool {
        guard let entry else { return false }
        return entry.id == model.uniqueId && entry.type == model.pasteboardType
    }

    static func text(for model: PasteboardModel) -> NSAttributedString? {
        expiry?.cancel()
        if let entry, matches(model) {
            return entry.text
        }
        guard let text = NSAttributedString(with: model.data, type: model.pasteboardType) else { return nil }
        entry = Entry(id: model.uniqueId, type: model.pasteboardType, text: text)
        return text
    }

    /// 显示用富文本只取决于内容本身，随解析结果一并缓存
    static func displayText(for model: PasteboardModel) -> NSAttributedString? {
        guard let text = text(for: model) else { return nil }
        if let display = entry?.display { return display }
        let display = model.displayRichText(text)
        entry?.display = display
        return display
    }

    /// 关闭预览后保留一段时间，便于再次打开，超时后释放内存
    static func scheduleClear() {
        expiry?.cancel()
        expiry = Task {
            try? await Task.sleep(for: .seconds(30))
            guard !Task.isCancelled else { return }
            entry = nil
        }
    }
}
