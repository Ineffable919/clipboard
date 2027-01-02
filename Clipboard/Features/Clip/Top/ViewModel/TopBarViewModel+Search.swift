//
//  TopBarViewModel+Search.swift
//  Clipboard
//
//  Created by crown on 2026/10/6
//

import AppKit
import Combine

extension TopBarViewModel {
    // MARK: - Search Methods

    func applyInputQuery(_ input: SearchInputQuery) {
        query = input.text
        let removedTags = tags.filter { !input.tags.contains($0) }
        guard !removedTags.isEmpty else { return }
        for tag in removedTags {
            removeTag(tag, notify: false)
        }
        filterDidChange.send()
    }

    /// 处理查询变化，支持快捷指令（如 @img, @text 等）
    func handleQueryChange() {
        let trimmedQuery = query.trimmingCharacters(in: .whitespaces)

        if trimmedQuery.hasPrefix("@"), displayModeRaw == 0 {
            let command = String(trimmedQuery.dropFirst()).lowercased()
            if let type = parseShortcutCommand(command) {
                query = ""
                clearQueryRequested.send()
                toggleType(type)
                return
            }
        }

        performSearch()
    }

    func parseShortcutCommand(_ command: String) -> PasteModelType? {
        switch command {
        case "img", "image", "图片": .image
        case "text", "txt", "文本": .string
        case "file", "文件": .file
        case "link", "链接": .link
        case "color", "颜色": .color
        case "rich", "富文本": .rich
        default: nil
        }
    }

    func resetFilterState() {
        isModeResetting = true
        defer { isModeResetting = false }

        query = ""
        tags.removeAll()
        selectedTypes.removeAll()
        selectedAppIDs.removeAll()
        selectedDateFilter = nil
        selectedGroupIds.removeAll()

        if chipStore.selectedChipId != -1 {
            chipStore.selectedChipId = -1
        }

        lastSearchCriteria = nil
    }

    func willSearchCriteriaChange() -> Bool {
        let trimmedQuery = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let criteria = SearchCriteria(
            keyword: trimmedQuery,
            selectedTypes: selectedTypes,
            selectedAppIDs: selectedAppIDs,
            selectedDateFilter: selectedDateFilter,
            selectedGroupIds: selectedGroupIds
        )
        return criteria != lastSearchCriteria
    }

    func performSearch() {
        let trimmedQuery = query.trimmingCharacters(
            in: .whitespacesAndNewlines
        )

        let criteria = SearchCriteria(
            keyword: trimmedQuery,
            selectedTypes: selectedTypes,
            selectedAppIDs: selectedAppIDs,
            selectedDateFilter: selectedDateFilter,
            selectedGroupIds: selectedGroupIds
        )

        if criteria == lastSearchCriteria {
            return
        }
        lastSearchCriteria = criteria

        if criteria.isEmpty {
            store.resetToDefault()
        } else {
            store.searchData(criteria)
        }
    }
}

extension TopBarViewModel {
    // MARK: - Computed

    var pauseMenuTitle: String {
        guard PasteBoard.main.isPaused else { return String(localized: "pause") }
        guard let endTime = PasteBoard.main.pauseEndTime else { return String(localized: "paused") }
        return String(localized: "pauseUntil", defaultValue: "暂停到 \(pauseTimeString(from: endTime))")
    }

    var formattedRemainingTime: String {
        guard let endTime = PasteBoard.main.pauseEndTime else { return String(localized: "paused") }
        let remaining = max(0, endTime.timeIntervalSinceNow)
        guard remaining > 0 else { return String(localized: "paused") }
        return Duration.seconds(remaining).formatted(.time(pattern: .hourMinuteSecond))
    }

    // MARK: - Actions

    func resume() {
        PasteBoard.main.resume()
    }

    func pauseIndefinitely() {
        PasteBoard.main.pause()
    }

    func pause(for minutes: Int) {
        PasteBoard.main.pause(for: TimeInterval(minutes * 60))
    }

    // MARK: - Private

    func pauseTimeString(from date: Date) -> String {
        date.formatted(
            .dateTime.hour(.twoDigits(amPM: .omitted)).minute(.twoDigits)
        )
    }
}

// MARK: - Drag & Drop

extension TopBarViewModel {
    func assignModelToChip(model: PasteboardModel, chipId: Int) -> Bool {
        assignModelsToChip([model], chipId: chipId)
    }

    func assignModelsToChip(
        _ models: [PasteboardModel],
        chipId: Int,
        promoteToFirst: Bool = false
    ) -> Bool {
        let liveById = Dictionary(
            store.dataList.value.compactMap { item in item.id.map { ($0, item) } },
            uniquingKeysWith: { first, _ in first }
        )

        var seenIDs = Set<Int64>()
        var orderedIDs: [Int64] = []
        var liveModels: [PasteboardModel] = []
        var groupChangedIDs: [Int64] = []

        for model in models {
            guard let modelId = model.id, seenIDs.insert(modelId).inserted else {
                continue
            }
            let liveModel = liveById[modelId] ?? model
            orderedIDs.append(modelId)
            liveModels.append(liveModel)
            if liveModel.group != chipId {
                liveModel.updateGroup(val: chipId)
                groupChangedIDs.append(modelId)
            }
        }

        guard !orderedIDs.isEmpty else {
            return false
        }

        persistChipAssignment(
            groupChangedIDs: groupChangedIDs,
            chipId: chipId,
            promoteIDs: promoteToFirst ? orderedIDs : []
        )
        applyChipAssignmentToList(
            liveModels: liveModels,
            droppedIDs: seenIDs,
            chipId: chipId,
            promoteToFirst: promoteToFirst,
            hasGroupChanges: !groupChangedIDs.isEmpty
        )
        return true
    }

    private func persistChipAssignment(
        groupChangedIDs: [Int64],
        chipId: Int,
        promoteIDs: [Int64]
    ) {
        guard !groupChangedIDs.isEmpty || !promoteIDs.isEmpty else { return }
        Task {
            for modelId in groupChangedIDs {
                await store.updateItemGroupInDB(id: modelId, groupId: chipId)
            }
            if !promoteIDs.isEmpty {
                await store.promoteItemsInDB(promoteIDs)
            }
        }
    }

    private func applyChipAssignmentToList(
        liveModels: [PasteboardModel],
        droppedIDs: Set<Int64>,
        chipId: Int,
        promoteToFirst: Bool,
        hasGroupChanges: Bool
    ) {
        if !selectedGroupIds.isEmpty, !selectedGroupIds.contains(chipId) {
            var list = store.dataList.value
            list.removeAll { item in item.id.map(droppedIDs.contains) ?? false }
            store.updateData(with: list, changeType: .delete)
        } else if promoteToFirst {
            var list = store.dataList.value.filter { item in
                !(item.id.map(droppedIDs.contains) ?? false)
            }
            list.insert(contentsOf: liveModels, at: 0)
            store.updateData(with: list, changeType: .promoteToFirst)
        } else if hasGroupChanges {
            store.updateData(with: store.dataList.value, changeType: .update)
        }
    }
}
