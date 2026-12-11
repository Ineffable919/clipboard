//
//  PasteSQLManager+LinkPreview.swift
//  Clipboard
//
//  Created by crown on 2026/12/11
//

import Foundation
import SQLite

extension PasteSQLManager {
    func linkPreview(for uniqueId: String) -> LinkPreviewRecord? {
        guard let connection else { return nil }
        do {
            let statement = try connection.prepare(
                "SELECT title, image, icon, images_loaded FROM link_preview WHERE unique_id = ?",
                uniqueId
            )
            guard let row = try statement.failableNext() else { return nil }
            return LinkPreviewRecord(
                uniqueId: uniqueId,
                title: row[0] as? String,
                image: (row[1] as? Blob).map(Data.fromDatatypeValue),
                icon: (row[2] as? Blob).map(Data.fromDatatypeValue),
                imagesLoaded: (row[3] as? Int64 ?? 0) != 0
            )
        } catch {
            log.error("读取链接预览失败：\(error)")
            return nil
        }
    }

    /// 仅当历史记录仍存在时写入，避免删除或编辑后写回过期结果；
    /// 只有标题的结果不覆盖已加载图片的结果
    func saveLinkPreview(_ record: LinkPreviewRecord) {
        guard let connection else { return }
        do {
            try connection.run(
                """
                INSERT INTO link_preview (unique_id, title, image, icon, images_loaded, fetched_at)
                SELECT ?, ?, ?, ?, ?, ?
                WHERE EXISTS (SELECT 1 FROM Clip WHERE unique_id = ?)
                ON CONFLICT(unique_id) DO UPDATE SET
                    title = excluded.title,
                    image = excluded.image,
                    icon = excluded.icon,
                    images_loaded = excluded.images_loaded,
                    fetched_at = excluded.fetched_at
                WHERE excluded.images_loaded >= link_preview.images_loaded
                """,
                record.uniqueId,
                record.title,
                record.image?.datatypeValue,
                record.icon?.datatypeValue,
                Int64(record.imagesLoaded ? 1 : 0),
                Int64(Date.now.timeIntervalSince1970),
                record.uniqueId
            )
        } catch {
            log.error("保存链接预览失败：\(error)")
        }
    }
}
