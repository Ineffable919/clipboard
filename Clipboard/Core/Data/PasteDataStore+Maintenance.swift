//
//  PasteDataStore+Maintenance.swift
//  Clipboard
//
//  Created by crown on 2026/9/2
//

import AppKit
import Combine
import SQLite

extension PasteDataStore {
    func moveItemsToFirst(_ models: [PasteboardModel]) {
        guard !models.isEmpty else { return }

        let ids = models.compactMap(\.id)
        Task { await sqlManager.promoteItems(ids) }

        let movedIds = Set(models.compactMap(\.id))
        var list = dataList.value.filter { item in
            guard let id = item.id else { return true }
            return !movedIds.contains(id)
        }

        list.insert(contentsOf: models, at: 0)

        if list.count > pageSize {
            list = Array(list.prefix(pageSize))
        }
        updateData(with: list, changeType: .moveToFirst)
    }

    @discardableResult
    func deleteItems(_ items: PasteboardModel...) -> Task<[ClipRecord], Never>? {
        deleteItems(items)
    }

    @discardableResult
    func deleteItems(_ items: [PasteboardModel]) -> Task<[ClipRecord], Never>? {
        let deletedIds = Set(items.compactMap(\.id))
        var list = dataList.value
        list.removeAll { item in
            guard let id = item.id else { return false }
            return deletedIds.contains(id)
        }
        guard !deletedIds.isEmpty else { return nil }

        let purge = Task { [sqlManager] in await sqlManager.delete(ids: deletedIds) }
        let deficit = pageSize - list.count
        if deficit > 0, hasMoreData {
            backfill(after: purge, deletedIds: deletedIds, deficit: deficit, currentCount: list.count)
        } else {
            updateData(with: list, changeType: .delete)
            refreshCounts(after: purge)
        }
        return purge
    }

    private func backfill(
        after purge: Task<[ClipRecord], Never>,
        deletedIds: Set<Int64>,
        deficit: Int,
        currentCount: Int
    ) {
        let inFilter = isInFilterMode
        let activeFilter = currentFilter

        Task { [weak self, sqlManager] in
            guard let self else { return }

            _ = await purge.value
            let count = await sqlManager.getTotalCount()
            let filter = inFilter ? activeFilter : nil
            let rows = await sqlManager.search(
                filter: filter ?? (Col.hidden == 0),
                limit: deficit,
                offset: currentCount
            )
            let backfillItems = await mapRows(rows)
            let filtered: Int =
                if inFilter, let activeFilter {
                    await sqlManager.getCount(filter: activeFilter)
                } else {
                    count
                }

            await MainActor.run { [weak self] in
                guard let self else { return }
                totalCount = count
                filteredCount = filtered

                var finalList = dataList.value
                finalList.removeAll { item in
                    guard let id = item.id else { return false }
                    return deletedIds.contains(id)
                }

                let existingIds = Set(finalList.compactMap(\.id))
                let uniqueBackfill = backfillItems.filter { item in
                    guard let id = item.id else { return true }
                    return !existingIds.contains(id)
                }
                finalList += uniqueBackfill

                setHasMoreData(finalList.count >= pageSize)
                updateData(with: finalList, changeType: .delete)
                PasteMetadataCache.shared.invalidateAllCaches()
            }
        }
    }

    private func refreshCounts(after purge: Task<[ClipRecord], Never>) {
        let inFilter = isInFilterMode
        let activeFilter = currentFilter

        Task.detached(priority: .utility) { [weak self, sqlManager] in
            _ = await purge.value
            let count = await sqlManager.getTotalCount()
            let filtered: Int =
                if inFilter, let activeFilter {
                    await sqlManager.getCount(filter: activeFilter)
                } else {
                    count
                }

            await MainActor.run { [weak self] in
                guard let self else { return }
                self.totalCount = count
                self.filteredCount = filtered
                PasteMetadataCache.shared.invalidateAllCaches()
            }
        }
    }

    func deleteItems(filter: Expression<Bool>) {
        let inFilter = isInFilterMode
        let activeFilter = currentFilter

        Task.detached(priority: .utility) { [sqlManager] in
            await sqlManager.delete(filter: filter)
            let count = await sqlManager.getTotalCount()

            let filtered: Int =
                if inFilter, let activeFilter {
                    await sqlManager.getCount(filter: activeFilter)
                } else {
                    count
                }

            await MainActor.run { [weak self] in
                guard let self else { return }
                totalCount = count
                filteredCount = filtered
                PasteMetadataCache.shared.invalidateAllCaches()
            }
        }
    }

    func deleteItemsByGroup(_ groupId: Int) {
        deleteItems(filter: Col.group == groupId)
    }

    func remove(at index: Int) {
        var list = dataList.value
        list.remove(at: index)
        dataList.send(list)
    }

    func clearExpiredData() {
        let lastDate = PasteUserDefaults.lastClearDate
        let dateStr = Date().formatted(date: .numeric, time: .omitted)
        if lastDate == dateStr {
            return
        }
        PasteUserDefaults.lastClearDate = dateStr

        let currentValue = PasteUserDefaults.historyTime
        let timeUnit = HistoryTimeUnit(rawValue: currentValue)
        clearData(for: timeUnit)
    }

    func clearData(for timeUnit: HistoryTimeUnit) {
        guard let cutoff = timeUnit.cutoffTimestamp() else { return }
        log.info("清理过期数据，截止时间戳：\(cutoff)")
        clearDeletionHistory()
        let list = dataList.value.filter { $0.group != -1 || $0.timestamp >= cutoff }
        updateData(with: list)
        deleteItems(filter: Col.timestamp < cutoff && Col.group == -1)
    }

    func hasExpiredHistory(_ timeUnit: HistoryTimeUnit) async throws -> Bool {
        guard let cutoff = timeUnit.cutoffTimestamp() else { return false }
        return try await sqlManager.hasExpiredHistory(before: cutoff)
    }

    func applyHistoryLimit(_ timeUnit: HistoryTimeUnit) async throws {
        guard let cutoff = timeUnit.cutoffTimestamp() else { return }
        clearDeletionHistory()
        try await sqlManager.deleteExpiredHistory(before: cutoff)
        PasteMetadataCache.shared.invalidateAllCaches()
        await reloadHistory()
    }

    func loadHistoryPage() async -> [PasteboardModel]? {
        while !Task.isCancelled {
            let revision = listRevision
            let filterVersion = filterRevision
            let filter = isInFilterMode ? currentFilter : nil
            let rows = await sqlManager.search(filter: filter ?? (Col.hidden == 0), limit: pageSize)
            let list = await mapRows(rows)
            let count = await sqlManager.getTotalCount()
            let filtered = if let filter { await sqlManager.getCount(filter: filter) } else { count }
            guard !Task.isCancelled else { return nil }
            guard revision == listRevision, filterVersion == filterRevision else { continue }
            totalCount = count
            filteredCount = filtered
            setHasMoreData(list.count < filtered)
            return list
        }
        return nil
    }

    func clearAllData() async throws -> Bool {
        guard !clearingHistory.value else { return false }
        clearingHistory.send(true)
        defer { clearingHistory.send(false) }
        clearDeletionHistory()
        let reclaimed = try await sqlManager.clearHistory()
        SourceAppCache.shared.replace([])
        AppColorService.shared.clearColors()
        PasteMetadataCache.shared.invalidateAllCaches()
        LinkPreviewCache.shared.removeAll()
        CategoryChipStore.shared.clearUserCategories()
        resetToDefault()
        return reclaimed
    }

    func updateDbItem(id: Int64, item: PasteboardModel) {
        Task {
            await sqlManager.update(id: id, item: item)
        }
    }

    func updateNote(_ model: PasteboardModel, note: String?) {
        guard let id = model.id, model.note != note else { return }
        model.updateNote(val: note)
        Task {
            await sqlManager.updateItemNote(id: id, note: note)
        }
    }

    func updateItemGroupInDB(id: Int64, groupId: Int) async {
        await sqlManager.updateItemGroup(id: id, groupId: groupId)
    }

    func promoteItemsInDB(_ ids: [Int64]) async {
        await sqlManager.promoteItems(ids)
    }

    func updateItemHidden(itemId: Int64, hidden: Bool) {
        if let model = dataList.value.first(where: { $0.id == itemId }),
            hidden != model.hidden
        {
            model.updateHidden(val: hidden)
        }

        Task {
            await sqlManager.updateItemHidden(id: itemId, hidden: hidden)
        }
    }

    func getCountByGroup(groupId: Int) async -> Int {
        await sqlManager.getCountByGroup(groupId: groupId)
    }
}
