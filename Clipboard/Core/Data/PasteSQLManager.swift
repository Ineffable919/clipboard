//
//  PasteSQLManager.swift
//  Clipboard
//
//  Created by crown on 2025/9/16
//

import AppKit
import Foundation
import SQLite

// Col is defined in Clipboard/Shared/ClipboardSchema.swift (shared with clipmcp target)

actor PasteSQLManager {
    static let manager = PasteSQLManager()

    private static var databaseDirectory: URL {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        return appSupport.appendingPathComponent(Bundle.main.bundleIdentifier ?? "clip")
    }

    static var databasePath: String {
        databaseDirectory.appendingPathComponent("Clip.sqlite3").path
    }

    var connection: Connection?

    let table: Table
    var apps: [Int64: SourceApp] = [:]
    var appIdentities: [String: Int64] = [:]

    private init() {
        table = Table("clip")
    }

    private func openDatabase() throws {
        guard connection == nil else { return }
        try FileManager.default.createDirectory(at: Self.databaseDirectory, withIntermediateDirectories: true)
        let database = try Connection(Self.databasePath)
        database.busyTimeout = 5.0
        try database.execute("PRAGMA journal_mode=WAL")
        try normalizeTableNames(on: database)
        Self.createTable(on: database, table: table)
        connection = database
    }

    private func normalizeTableNames(on database: Connection) throws {
        let names = try database.prepare(
            "SELECT name FROM sqlite_master WHERE type='table' AND name IN ('Clip', 'App')"
        ).compactMap { $0[0] as? String }
        guard !names.isEmpty else { return }

        // SQLite 表名不区分大小写，仅改变大小写需要中转。
        try database.transaction(.immediate) {
            for name in names {
                try database.run("ALTER TABLE \(name) RENAME TO \(name)_rename")
                try database.run("ALTER TABLE \(name)_rename RENAME TO \(name.lowercased())")
            }
        }
    }

    nonisolated static func createTable(on conn: Connection, table: Table) {
        let statement = table.create(ifNotExists: true, withoutRowid: false) { schema in
            schema.column(Col.id, primaryKey: true)
            schema.column(Col.uniqueId)
            schema.column(Col.type)
            schema.column(Col.data)
            schema.column(Col.showData)
            schema.column(Col.timestamp)
            schema.column(Col.appID)
            schema.column(Col.searchText)
            schema.column(Col.length)
            schema.column(Col.group, defaultValue: -1)
            schema.column(Col.tag)
            schema.column(Col.hidden, defaultValue: 0)
            schema.column(Col.note)
        }
        do {
            try conn.run(statement)
            try PasteOrder.setup(on: conn)
        } catch {
            log.error("Create Table Error: \(error)")
        }
    }

    nonisolated static func addNoteColumn(on conn: Connection) throws {
        let columns = try conn.prepare("PRAGMA table_info(clip)").compactMap { $0[1] as? String }
        guard !columns.contains("note") else { return }
        try conn.run("ALTER TABLE clip ADD COLUMN note TEXT")
    }

    nonisolated static func createIndexes(on conn: Connection) {
        let indexes = [
            (
                "idx_app_hidden_ts",
                "CREATE INDEX IF NOT EXISTS idx_app_hidden_ts ON clip(app_id, hidden, timestamp DESC)"
            ),
            (
                "idx_tag_hidden_ts",
                "CREATE INDEX IF NOT EXISTS idx_tag_hidden_ts ON clip(tag, hidden, timestamp DESC)"
            ),
            (
                "idx_group_ts",
                "CREATE INDEX IF NOT EXISTS idx_group_ts ON clip(\"group\", timestamp DESC)"
            ),
            (
                "uidx_unique_id",
                "CREATE UNIQUE INDEX IF NOT EXISTS uidx_unique_id ON clip(unique_id)"
            ),
            (
                "idx_hidden_ts",
                "CREATE INDEX IF NOT EXISTS idx_hidden_ts ON clip(hidden, timestamp DESC)"
            )
        ]

        var failedIndexes: [String] = []
        for (name, statement) in indexes {
            do {
                try conn.run(statement)
            } catch {
                failedIndexes.append(name)
                log.warn("创建索引 \(name) 失败: \(error)")
            }
        }

        guard failedIndexes.isEmpty else { return }

        let obsoleteIndexes = [
            "idx_app_name",
            "idx_tag",
            "idx_ts",
            "idx_group",
            "idx_unique_id"
        ]
        for name in obsoleteIndexes {
            do {
                try conn.run("DROP INDEX IF EXISTS \(name)")
            } catch {
                log.warn("清理旧索引 \(name) 失败: \(error)")
            }
        }
        log.info("索引初始化成功")
    }

    func setup() async -> Bool {
        do {
            try openDatabase()
            guard let connection else { return false }
            try SourceAppSQL.create(on: connection)
            let backupURL = Self.databaseDirectory.appending(path: "Clip.before-app-migration.sqlite3")
            let started = ContinuousClock.now
            if try SourceAppMigration.run(on: connection, backupURL: backupURL) {
                log.info("应用信息迁移完成，耗时：\(started.duration(to: .now))")
            }
            // 需在应用信息迁移之后，该迁移按固定列清单重建表
            try Self.addNoteColumn(on: connection)
            try SourceAppSQL.reassignMissing(on: connection, fallback: .current)
            try loadApps()
        } catch {
            log.error("应用信息迁移失败，保留原数据库：\(error)")
            return false
        }
        await migrateUniqueIdIfNeeded()

        guard let connection else { return false }
        Self.createIndexes(on: connection)
        do {
            try LinkPreviewSQL.create(on: connection)
        } catch {
            log.error("创建链接预览表失败：\(error)")
        }
        return true
    }
}
