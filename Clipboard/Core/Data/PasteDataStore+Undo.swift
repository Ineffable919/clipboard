//
//  PasteDataStore+Undo.swift
//  Clipboard
//
//  Created by crown on 2026/12/28
//

import Combine
import Foundation

@MainActor
final class DeletionHistory {
    static let shared = DeletionHistory()
    private static let limit = 20

    private var batches: [DeletionBatch] = []
    let canUndo = CurrentValueSubject<Bool, Never>(false)

    private init() {}

    func push(_ batch: DeletionBatch) {
        guard !batch.isEmpty else { return }
        batches.append(batch)
        if batches.count > Self.limit {
            batches.removeFirst(batches.count - Self.limit)
        }
        canUndo.send(true)
    }

    func pop() -> DeletionBatch? {
        let batch = batches.popLast()
        canUndo.send(!batches.isEmpty)
        return batch
    }

    func clear() {
        batches.removeAll()
        canUndo.send(false)
    }
}

extension PasteDataStore {
    var canUndoDelete: CurrentValueSubject<Bool, Never> {
        DeletionHistory.shared.canUndo
    }

    func recordDeletion(_ batch: DeletionBatch) {
        DeletionHistory.shared.push(batch)
    }

    func clearDeletionHistory() {
        DeletionHistory.shared.clear()
    }

    func undoDeletion() {
        guard let batch = DeletionHistory.shared.pop() else { return }

        let chipIds = Set(CategoryChipStore.shared.chips.map(\.id))
        Task { [weak self, sqlManager] in
            var records = await batch.purged?.value ?? []
            // 原分组已删除时放回“全部”，否则隐藏卡片将无处可见
            for index in records.indices where records[index].group != -1 && !chipIds.contains(records[index].group) {
                records[index].group = -1
                records[index].hidden = false
            }
            await sqlManager.restore(records)
            for id in batch.hidden {
                await sqlManager.updateItemHidden(id: id, hidden: false)
            }
            for item in batch.ungrouped where chipIds.contains(item.group) {
                await sqlManager.updateItemGroup(id: item.id, groupId: item.group)
            }

            guard let self else { return }
            PasteMetadataCache.shared.invalidateAllCaches()
            await reloadHistory()
        }
    }
}
