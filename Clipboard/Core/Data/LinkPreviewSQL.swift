//
//  LinkPreviewSQL.swift
//  Clipboard
//
//  Created by crown on 2026/12/11
//

import Foundation
import SQLite

/// 链接预览表按 unique_id 关联历史记录；触发器在记录删除或内容变化时清理预览，
/// 覆盖 MCP 等使用独立连接的删除路径
///
/// - `image`：网页的预览大图（og:image），按卡片宽度降采样
/// - `icon`：网站图标（favicon / apple-touch-icon），按 64pt 降采样
nonisolated enum LinkPreviewSQL {
    static func create(on database: Connection) throws {
        try database.execute(
            """
            CREATE TABLE IF NOT EXISTS link_preview (
                unique_id TEXT PRIMARY KEY NOT NULL,
                title TEXT,
                image BLOB,
                icon BLOB,
                images_loaded INTEGER NOT NULL DEFAULT 0,
                fetched_at INTEGER NOT NULL
            );
            CREATE TRIGGER IF NOT EXISTS trg_link_preview_delete AFTER DELETE ON Clip
            BEGIN
                DELETE FROM link_preview WHERE unique_id = OLD.unique_id;
            END;
            CREATE TRIGGER IF NOT EXISTS trg_link_preview_rekey AFTER UPDATE OF unique_id ON Clip
            WHEN OLD.unique_id <> NEW.unique_id
            BEGIN
                DELETE FROM link_preview WHERE unique_id = OLD.unique_id;
            END;
            """)
    }

    /// 导出副本不带预览：导入不读取该表，打开卡片时会重新抓取
    static func drop(on database: Connection) throws {
        try database.execute(
            """
            DROP TRIGGER IF EXISTS trg_link_preview_delete;
            DROP TRIGGER IF EXISTS trg_link_preview_rekey;
            DROP TABLE IF EXISTS link_preview;
            """)
    }
}
