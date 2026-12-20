//
//  PasteDataStore+TextIngestion.swift
//  Clipboard
//
//  Created by crown on 2026/9/30
//

import AppKit

extension PasteDataStore {
    func addNewItem(_ item: NSPasteboard, sourceApp: NSRunningApplication? = nil, chipId: Int = -1) -> Bool {
        guard let payload = try? PasteboardModel.read(from: item) else { return false }
        return addNewItem(payload, sourceApp: sourceApp, chipId: chipId, isDrop: true)
    }

    func ingestText(
        _ payload: PasteboardModel.Payload,
        sourceApp: NSRunningApplication?,
        chipId: Int,
        destination: Stack.Destination?,
        onRichTextPrepared: (() -> Void)?
    ) -> Task<Void, Never> {
        let app = sourceApp ?? NSWorkspace.shared.frontmostApplication
        let appPath = app?.bundleURL?.path ?? ""
        let appName = app?.localizedName ?? ""
        let bundleID = app?.bundleIdentifier
        let timestamp = Int64(Date().timeIntervalSince1970)
        let data = payload.data
        let type = payload.type
        let previous = ingestionTask
        return Task {
            await previous?.value
            guard
                let content = await Task.detached(
                    priority: .utility,
                    operation: {
                        PasteboardTextPreparation.prepare(data, type: type)
                    }
                ).value
            else {
                PasteCaptureLog.warn("大文本预处理失败，字节数=\(data.count)")
                return
            }
            let model = PasteboardModel(
                pasteboardType: type,
                data: data,
                showData: content.showData,
                timestamp: timestamp,
                appPath: appPath,
                appName: appName,
                searchText: content.searchText,
                length: content.length,
                group: chipId,
                tag: content.tag,
                uniqueId: content.uniqueId,
                sourceBundleID: bundleID
            )
            PasteMetadataCache.shared.invalidateTagTypesCache(model)
            if type != .string { onRichTextPrepared?() }
            await insertModel(model, destination: destination)
        }
    }
}
