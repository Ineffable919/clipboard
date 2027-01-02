//
//  PasteboardModel.swift
//  Clipboard
//
//  Created by crown on 2025/9/13
//

import AppKit
import UniformTypeIdentifiers

@MainActor
final class PasteboardModel: @preconcurrency Identifiable, @preconcurrency Codable {
    var id: Int64?
    let uniqueId: String
    let pasteboardType: PasteboardType
    let data: Data
    let showData: Data?
    private(set) var timestamp: Int64
    var appID: Int64?
    let sourceBundleID: String?
    private let sourcePath: String
    private let sourceName: String
    var appPath: String { appID.flatMap { SourceAppCache.shared.apps[$0]?.path } ?? sourcePath }
    var appName: String { appID.flatMap { SourceAppCache.shared.apps[$0]?.name } ?? sourceName }
    private(set) var searchText: String
    let length: Int
    /// 截取后的富文本
    private(set) lazy var attributeString: NSAttributedString =
        .init(with: showData, type: pasteboardType) ?? NSAttributedString()

    var writeItem: PasteboardWritingItem {
        dragWriter(plain: false)
    }

    func dragWriter(plain: Bool) -> PasteboardWritingItem {
        let asPlainText = plain && pasteboardType.isText()
        return PasteboardWritingItem(
            data: asPlainText ? Data(plainText.utf8) : data,
            type: asPlainText ? .string : pasteboardType,
            plainText: plainText,
            appName: appName,
            timestamp: timestamp,
            itemID: id
        )
    }
    private(set) lazy var type = PasteModelType(
        with: pasteboardType,
        model: self
    )

    private(set) var group: Int
    let tag: String
    private(set) var hidden: Bool
    /// 用户备注，有值时替代卡片标题里的类型名
    private(set) var note: String?
    var runtimeCache = PasteboardModelRuntimeCache()

    var isLink: Bool {
        attributeString.string.isLink()
    }

    var isCSS: Bool {
        attributeString.string.isCSSHexColor
    }

    init(
        pasteboardType: PasteboardType,
        data: Data,
        showData: Data?,
        timestamp: Int64,
        appPath: String,
        appName: String,
        searchText: String,
        length: Int,
        group: Int,
        tag: String,
        hidden: Bool = false,
        note: String? = nil,
        uniqueId: String? = nil,
        appID: Int64? = nil,
        sourceBundleID: String? = nil
    ) {
        self.pasteboardType = pasteboardType
        self.data = data
        self.showData = showData
        self.timestamp = timestamp
        self.sourcePath = appPath
        self.sourceName = appName
        self.appID = appID
        self.sourceBundleID = sourceBundleID
        self.searchText = searchText
        self.length = length
        self.group = group
        self.tag = tag
        self.hidden = hidden
        self.note = note

        self.uniqueId =
            uniqueId
            ?? Self.generateUniqueId(
                for: pasteboardType,
                data: data
            )

        if pasteboardType == .fileURL {
            if let urlString = String(data: data, encoding: .utf8) {
                cachedFilePaths = urlString.components(separatedBy: "\n")
                    .filter { !$0.isEmpty }
            }
        }

        if pasteboardType == .png || pasteboardType == .tiff {
            cachedImageSize = Self.computeImageSize(from: data)
        }

        let colors = computeColors()
        cachedBackgroundColor = colors.background
        cachedForegroundColor = colors.foreground
        if type == .rich, needsContrastCheck {
            cachedRichForegrounds = Self.richForegrounds(in: displayRichText(attributeString))
        }
    }

    // MARK: - 纯文本（粘贴用）

    var plainText: String {
        if pasteboardType.isArchive() {
            return PasteboardArchive(data: data)?.plainText ?? ""
        }
        if pasteboardType.isText() {
            let att = NSAttributedString(with: data, type: pasteboardType)
            return att?.string ?? (String(data: data, encoding: .utf8) ?? "")
        }
        return String(data: data, encoding: .utf8) ?? ""
    }

    // MARK: - 搜索文本格式化

    nonisolated static func normalizeSearchText(_ raw: String) -> String {
        var output = ""
        output.reserveCapacity(raw.utf8.count)
        // 按完整字素保留，避免拆散 Emoji 的连接符、肤色和变体选择符
        for character in raw {
            guard let scalar = character.unicodeScalars.first else { continue }
            switch scalar.properties.generalCategory {
            case .uppercaseLetter, .lowercaseLetter, .titlecaseLetter, .modifierLetter, .otherLetter,
                .decimalNumber, .letterNumber, .otherNumber,
                .mathSymbol, .currencySymbol, .modifierSymbol, .otherSymbol:
                output.append(character)
            default:
                if scalar.value == 0x23 || scalar.value == 0x2A,
                    character.unicodeScalars.contains(where: { $0.value == 0x20E3 })
                {
                    output.append(character)
                }
            }
        }
        return output
    }

    // MARK: - 辅助

    static let formatter: NumberFormatter = {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        return formatter
    }()

    func introString() -> String {
        switch type {
        case .none:
            return ""
        case .image:
            guard let imgSize = imageSize() else { return "" }
            return "\(Int(imgSize.width)) × \(Int(imgSize.height)) "
        case .color:
            return ""
        case .link:
            if PasteUserDefaults.enableLinkPreview {
                return attributeString.string
            }
            return String(localized: "textCount", defaultValue: "\(length)个字符")
        case .string, .rich:
            return String(localized: "textCount", defaultValue: "\(length)个字符")
        case .file:
            guard let filePaths = cachedFilePaths else { return "" }
            return filePaths.count > 1
                ? String(localized: "fileCount", defaultValue: "\(filePaths.count) 个文件")
                : (filePaths.first ?? "")
        case .unknown:
            return String(localized: "previewUnavailable")
        }
    }

    func fileSize() -> Int {
        cachedFilePaths?.count ?? 0
    }

    func imageSize() -> CGSize? {
        cachedImageSize
    }

    @MainActor
    func loadThumbnail() async -> NSImage? {
        let scale = NSScreen.screens.map(\.backingScaleFactor).max() ?? 2
        let pixels = Int((max(Const.cardSize, Const.cntSize) * scale).rounded(.up))
        guard
            let image = await ImageThumbnailCache.shared.image(
                for: uniqueId, data: data, maxPixelSize: pixels
            ), !Task.isCancelled
        else { return nil }
        return NSImage(cgImage: image, size: .zero)
    }

    // MARK: - 状态更新

    func updateGroup(val: Int) {
        group = val
    }

    func updateHidden(val: Bool) {
        hidden = val
    }

    func updateDate() {
        timestamp = Int64(Date().timeIntervalSince1970)
    }

    func updateNote(val: String?) {
        note = val
    }

    func updateSearchText(val: String) {
        searchText = val
    }

    func getGroupChip() -> CategoryChip? {
        guard group != -1 else { return nil }
        return CategoryChipStore.shared.chips.first(where: { $0.id == group })
    }

    func displayCategoryName() -> String {
        if let chip = getGroupChip() {
            return chip.name
        }
        return type.string
    }

    // MARK: - Codable

    enum CodingKeys: String, CodingKey {
        case id, uniqueId, pasteboardType, data, showData, timestamp
        case appPath, appName, searchText, length, group, tag, hidden, note
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encodeIfPresent(id, forKey: .id)
        try container.encode(uniqueId, forKey: .uniqueId)
        try container.encode(pasteboardType.rawValue, forKey: .pasteboardType)
        try container.encode(data, forKey: .data)
        try container.encodeIfPresent(showData, forKey: .showData)
        try container.encode(timestamp, forKey: .timestamp)
        try container.encode(appPath, forKey: .appPath)
        try container.encode(appName, forKey: .appName)
        try container.encode(searchText, forKey: .searchText)
        try container.encode(length, forKey: .length)
        try container.encode(group, forKey: .group)
        try container.encode(tag, forKey: .tag)
        try container.encode(hidden, forKey: .hidden)
        try container.encodeIfPresent(note, forKey: .note)
    }

    convenience init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let pasteboardTypeRaw = try container.decode(
            String.self,
            forKey: .pasteboardType
        )

        try self.init(
            pasteboardType: PasteboardType(pasteboardTypeRaw),
            data: container.decode(Data.self, forKey: .data),
            showData: container.decodeIfPresent(Data.self, forKey: .showData),
            timestamp: container.decode(Int64.self, forKey: .timestamp),
            appPath: container.decode(String.self, forKey: .appPath),
            appName: container.decode(String.self, forKey: .appName),
            searchText: container.decode(String.self, forKey: .searchText),
            length: container.decode(Int.self, forKey: .length),
            group: container.decode(Int.self, forKey: .group),
            tag: container.decode(String.self, forKey: .tag),
            hidden: container.decode(Bool.self, forKey: .hidden),
            note: container.decodeIfPresent(String.self, forKey: .note),
            uniqueId: container.decode(String.self, forKey: .uniqueId)
        )

        id = try container.decodeIfPresent(Int64.self, forKey: .id)
    }
}

// MARK: - Equatable & Hashable

extension PasteboardModel: Equatable {
    nonisolated static func == (lhs: PasteboardModel, rhs: PasteboardModel) -> Bool {
        lhs.uniqueId == rhs.uniqueId
    }
}

extension PasteboardModel: Hashable {
    nonisolated func hash(into hasher: inout Hasher) {
        hasher.combine(uniqueId)
    }
}
