//
//  StorageSettingView.swift
//  Clipboard
//
//  Created by crown on 2026/1/9
//

import SwiftUI
import UniformTypeIdentifiers

// MARK: - 存储设置视图

struct StorageSettingView: View {
    @Environment(\.colorScheme) private var colorScheme

    @State private var totalCount: Int = 0
    @State private var databaseSize: Int64 = 0
    @State private var isExporting = false
    @State private var isImporting = false
    @State private var showAlert = false
    @State private var alertTitle = ""
    @State private var alertMessage = ""

    private let store = PasteDataStore.main

    var body: some View {
        ScrollView(.vertical) {
            VStack(alignment: .leading, spacing: Const.space20) {
                VStack(alignment: .leading, spacing: 0) {
                    DataStatRow(
                        title: String(localized: .storageItemCount),
                        value: String(
                            localized: .storageItemCountSizeValue(
                                totalCount,
                                databaseSize.formatted(.byteCount(style: .file))
                            )
                        )
                    )
                }
                .settingsStyle()

                VStack(alignment: .leading, spacing: Const.space12) {
                    Text(.storageBackupTitle)
                        .font(.settingSection)
                        .fontWeight(.semibold)
                        .padding(.leading, Const.space10)

                    VStack(alignment: .leading, spacing: 0) {
                        DataActionRow(
                            title: String(localized: .storageExportTitle),
                            subtitle: String(localized: .storageExportDesc),
                            buttonTitle: String(localized: .storageExportButton),
                            isLoading: isExporting
                        ) {
                            exportDatabase()
                        }

                        SettingDivider()

                        DataActionRow(
                            title: String(localized: .storageImportTitle),
                            subtitle: String(localized: .storageImportDesc),
                            buttonTitle: String(localized: .storageImportButton),
                            isLoading: isImporting
                        ) {
                            importDatabase()
                        }
                    }
                    .settingsStyle()

                    VStack(alignment: .leading, spacing: Const.space4) {
                        Text(.storageNotesTitle)
                            .font(.caption)

                        VStack(alignment: .leading, spacing: Const.space4) {
                            Text(.storageNoteDeduplicate)
                            Text(.storageNotePreserveExistingData)
                            Text(.storageNoteBackupRegularly)
                        }
                        .font(.caption2)
                    }
                    .foregroundStyle(.secondary)
                    .padding(.leading, Const.space10)
                }
            }
            .padding([.horizontal, .bottom], Const.space20)
        }
        .scrollIndicators(.hidden)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .task {
            totalCount = await PasteSQLManager.manager.getTotalCount()
            databaseSize = Self.databaseFileSize()
        }
        .alert(alertTitle, isPresented: $showAlert) {
            Button(String(localized: .commonConfirm), role: .cancel) {}
        } message: {
            Text(alertMessage)
        }
    }

    // MARK: - 导出数据库

    private func exportDatabase() {
        let panel = NSSavePanel()
        panel.title = String(localized: .storageExportPanelTitle)
        panel.nameFieldLabel = String(localized: .storageFileNameLabel)
        panel.nameFieldStringValue = "Clip_Backup_\(formattedDate()).sqlite3"
        panel.allowedContentTypes = [
            UTType(filenameExtension: "sqlite3") ?? .database
        ]
        panel.canCreateDirectories = true

        guard panel.runModal() == .OK, let url = panel.url else { return }

        isExporting = true

        let chipsData = try? JSONEncoder().encode(PasteUserDefaults.userCategoryChip)

        Task.detached(priority: .userInitiated) {
            let result = await PasteSQLManager.manager.exportDatabase(to: url, userChipsData: chipsData)

            await MainActor.run {
                isExporting = false
                if result.success {
                    log.info("数据库导出成功: \(url.lastPathComponent)")
                    alertTitle = result.message
                    alertMessage = ""
                } else {
                    log.error("数据库导出失败: \(result.message)")
                    alertTitle = String(localized: .storageExportFailureTitle)
                    alertMessage = result.message
                }
                showAlert = true
            }
        }
    }

    // MARK: - 导入数据库

    private func importDatabase() {
        let panel = NSOpenPanel()
        panel.title = String(localized: .storageImportPanelTitle)
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.allowedContentTypes = [
            UTType(filenameExtension: "sqlite3") ?? .database
        ]

        let clipDataDir = URL.documentsDirectory.appending(path: "Clip")
        if FileManager.default.fileExists(atPath: clipDataDir.path) {
            panel.directoryURL = clipDataDir
        }

        guard panel.runModal() == .OK, let url = panel.url else { return }

        isImporting = true

        Task.detached(priority: .userInitiated) {
            let result = await PasteSQLManager.manager.importDatabase(from: url)

            await MainActor.run {
                isImporting = false

                if result.success {
                    log.info("数据库导入成功: \(result.message)")
                    alertTitle = String(localized: .storageImportSuccessTitle)
                    alertMessage = result.message

                    Task {
                        PasteDataStore.main.clearDeletionHistory()
                        await PasteDataStore.main.resetDefaultList()
                        let count = await PasteSQLManager.manager.getTotalCount()
                        store.totalCount = count
                        totalCount = count
                        databaseSize = Self.databaseFileSize()
                        PasteMetadataCache.shared.invalidateTagTypesCache()
                        store.notifyCategoryChipsChanged()
                    }
                } else {
                    log.error("数据库导入失败: \(result.message)")
                    alertTitle = String(localized: .storageImportFailureTitle)
                    alertMessage =
                        result.message.contains(
                            String(localized: .importCancelled)
                        )
                        ? String(localized: .storageImportCancelled)
                        : result.message
                }
                showAlert = true
            }
        }
    }

    /// 数据库占用大小（含 WAL / SHM 文件）
    private static func databaseFileSize() -> Int64 {
        let path = ClipboardPaths.database
        return ["", "-wal", "-shm"].reduce(into: 0) { total, suffix in
            let attrs = try? FileManager.default.attributesOfItem(atPath: path + suffix)
            total += (attrs?[.size] as? NSNumber)?.int64Value ?? 0
        }
    }

    private func formattedDate() -> String {
        let components = Calendar.current.dateComponents(
            [.year, .month, .day],
            from: Date()
        )
        let year = components.year ?? 0
        let month = (components.month ?? 0).formatted(
            .number.precision(.integerLength(2))
        )
        let day = (components.day ?? 0).formatted(
            .number.precision(.integerLength(2))
        )
        return "\(year)\(month)\(day)"
    }
}

// MARK: - 数据统计行

struct DataStatRow: View {
    let title: String
    let value: String

    var body: some View {
        SettingRow(title: Text(verbatim: title)) {
            Text(verbatim: value)
                .font(.settingTitle)
        }
    }
}

// MARK: - 数据操作行

struct DataActionRow: View {
    let title: String
    let subtitle: String
    let buttonTitle: String
    let isLoading: Bool
    let action: () -> Void

    var body: some View {
        SettingRow(
            title: Text(verbatim: title),
            subtitle: Text(verbatim: subtitle)
        ) {
            if isLoading {
                ProgressView()
                    .controlSize(.small)
            } else {
                SystemButton(title: buttonTitle, action: action)
            }
        }
    }
}

#Preview {
    StorageSettingView()
        .frame(width: Const.settingWidth - 150, height: Const.settingHeight)
}
