//
//  CardViewModel.swift
//  Clipboard
//
//  Created by crown on 2026/4/17
//

import Combine

@MainActor
final class CardViewModel {
    private let store = PasteDataStore.main

    func delete(_ item: PasteboardModel) {
        deleteMultiple([item])
    }

    func deleteMultiple(_ items: [PasteboardModel]) {
        guard !items.isEmpty else { return }
        let isInGroup = CategoryChipStore.shared.selectedChipId != -1

        var toUngroup: [PasteboardModel] = []
        var toHide: [PasteboardModel] = []
        var toPermDelete: [PasteboardModel] = []

        for item in items {
            if isInGroup {
                if item.hidden {
                    toPermDelete.append(item)
                } else {
                    toUngroup.append(item)
                }
            } else if item.group != -1 {
                toHide.append(item)
            } else {
                toPermDelete.append(item)
            }
        }

        var batch = DeletionBatch()
        let viewOnlyIds = Set((toUngroup + toHide).compactMap(\.id))
        if !viewOnlyIds.isEmpty {
            var list = store.dataList.value
            list.removeAll { viewOnlyIds.contains($0.id ?? -1) }
            store.updateData(with: list, changeType: .delete)

            batch.ungrouped = ungroup(toUngroup)
            batch.hidden = hide(toHide)
        }

        if !toPermDelete.isEmpty {
            batch.purged = store.deleteItems(toPermDelete)
        }
        store.recordDeletion(batch)
    }

    private func ungroup(_ items: [PasteboardModel]) -> [(id: Int64, group: Int)] {
        let changes = items.compactMap { item in item.id.map { (id: $0, group: item.group) } }
        guard !changes.isEmpty else { return [] }
        Task {
            for change in changes {
                await store.updateItemGroupInDB(id: change.id, groupId: -1)
            }
        }
        return changes
    }

    private func hide(_ items: [PasteboardModel]) -> [Int64] {
        let ids = items.compactMap(\.id)
        for id in ids {
            store.updateItemHidden(itemId: id, hidden: true)
        }
        return ids
    }
}
