//
//  PasteDataStore.swift
//  Clipboard
//
//  Created by crown on 2025/9/15
//

import AppKit
import Combine
import SQLite
import SwiftUI

typealias Expression = SQLite.Expression

@MainActor final class PasteDataStore {
    static let main = PasteDataStore()
    let pageSize = 50

    private(set) var dataList = CurrentValueSubject<[PasteboardModel], Never>([])

    private(set) var searchWord: String = ""
    private(set) var chipsVersion: Int = 0

    var totalCount: Int = 0
    private(set) var pageIndex = 0
    private(set) var isLoadingPage = false
    private(set) var hasMoreData = false
    private(set) var listRevision = 0
    private(set) var filterRevision = 0
    private(set) var isReordering = false
    var filteredCount: Int = 0

    enum DataChangeType {
        case loadMore
        case searchFilter
        case reset
        case new
        case delete
        case moveToFirst
        case promoteToFirst
        case update
        case reorder
    }

    private(set) var lastDataChangeType: DataChangeType = .reset

    private(set) var currentFilter: Expression<Bool>?
    private(set) var isInFilterMode: Bool = false
    private var lastRequestedPage = 0

    let sqlManager = PasteSQLManager.manager
    private var searchTask: Task<Void, Error>?
    private var loadPageTask: Task<Void, Never>?
    private var isReloading = false
    var repairingTagIds = Set<Int64>()
    let clearingHistory = CurrentValueSubject<Bool, Never>(false)
    private var orderRevision = 0
    private(set) var ingestionTask: Task<Void, Never>?

    func setup() async -> Bool {
        guard await sqlManager.setup() else { return false }
        SourceAppCache.shared.replace(await sqlManager.getDistinctAppInfo())
        await resetDefaultList()
        let count = await sqlManager.getTotalCount()
        totalCount = count
        filteredCount = count
        SourceAppCache.shared.warmMissingIcons()
        return true
    }

    func notifyCategoryChipsChanged() {
        chipsVersion &+= 1
    }

    func updateData(
        with list: [PasteboardModel],
        changeType: DataChangeType = .reset
    ) {
        listRevision &+= 1
        lastDataChangeType = changeType
        dataList.send(list)
    }

    func setHasMoreData(_ value: Bool) {
        hasMoreData = value
    }
}

// MARK: - 数据操作

extension PasteDataStore {
    func loadNextPage() {
        guard !isLoadingPage, !isReordering, !isReloading else { return }
        let effectiveTotal = isInFilterMode ? filteredCount : totalCount
        guard dataList.value.count < effectiveTotal else { return }

        let nextPage = pageIndex + 1
        guard nextPage != lastRequestedPage else { return }

        loadPageTask?.cancel()

        isLoadingPage = true
        lastRequestedPage = nextPage
        pageIndex = nextPage

        let currentOffset = dataList.value.count
        let filter = isInFilterMode ? currentFilter : nil

        log.debug(
            "loadNextPage \(pageIndex) (filterMode: \(isInFilterMode))"
        )

        loadPageTask = Task { [weak self] in
            guard let self else { return }

            let newItems: [PasteboardModel]
            if let filter {
                let rows = await sqlManager.search(
                    filter: filter,
                    limit: pageSize,
                    offset: currentOffset
                )
                newItems = await mapRows(rows)
            } else {
                newItems = await getItems(
                    limit: pageSize,
                    offset: currentOffset
                )
            }

            guard !Task.isCancelled else { return }

            guard !newItems.isEmpty else {
                hasMoreData = false
                isLoadingPage = false
                return
            }

            var list = dataList.value
            list += newItems

            updateData(with: list, changeType: .loadMore)
            hasMoreData = (newItems.count == pageSize)
            isLoadingPage = false
        }
    }

    func resetDefaultList() async {
        pageIndex = 0
        currentFilter = nil
        isInFilterMode = false
        searchWord = ""
        let list = await getItems(limit: pageSize, offset: pageSize * pageIndex)
        filteredCount = totalCount
        updateData(with: list)
        hasMoreData = list.count == pageSize
    }

    func resetToDefault() {
        filterRevision &+= 1
        listRevision &+= 1
        searchTask?.cancel()
        loadPageTask?.cancel()
        isLoadingPage = false
        lastRequestedPage = 0
        Task {
            await resetDefaultList()
        }
    }

    /// 数据库提交成功后再发布顺序，失败时维持当前列表
    func reorderItems(_ ids: [Int64], before: Int64?, after: Int64?) async -> Bool {
        guard !isReordering else { return false }
        isReordering = true
        defer { isReordering = false }
        loadPageTask?.cancel()
        isLoadingPage = false
        lastRequestedPage = max(0, (dataList.value.count - 1) / pageSize)
        pageIndex = lastRequestedPage
        let revision = listRevision
        guard let order = await sqlManager.reorderItems(ids, before: before, after: after) else { return false }
        orderRevision &+= 1

        if revision == listRevision {
            applyOrder(order)
        } else {
            // await 期间有新内容或切换筛选时，按最新数据库顺序同步，保留当前列表成员
            await refreshOrder()
        }
        return true
    }

    private func refreshOrder() async {
        while !Task.isCancelled {
            let revision = listRevision
            guard let order = await sqlManager.orderedItemIDs() else { return }
            guard revision == listRevision else { continue }
            applyOrder(order)
            return
        }
    }

    private func applyOrder(_ ids: [Int64]) {
        let models = Dictionary(
            dataList.value.compactMap { model in
                model.id.map { ($0, model) }
            }, uniquingKeysWith: { first, _ in first })
        updateData(with: ids.compactMap { models[$0] }, changeType: .reorder)
    }

    /// 数据搜索（关键词 + 自定义分组 + 过滤视图）
    func searchData(_ criteria: SearchCriteria) {
        filterRevision &+= 1
        searchTask?.cancel()
        loadPageTask?.cancel()
        isLoadingPage = false
        listRevision &+= 1

        searchTask = Task {
            let filter = PasteFilterBuilder.buildFilter(from: criteria)

            searchWord = criteria.keyword
            currentFilter = filter
            isInFilterMode = (filter != nil)
            pageIndex = 0
            lastRequestedPage = 0

            let count = await sqlManager.getCount(filter: filter)
            try Task.checkCancellation()

            var result: [PasteboardModel]
            var revision: Int
            repeat {
                revision = orderRevision
                let rows = await sqlManager.search(filter: filter, limit: pageSize)
                try Task.checkCancellation()
                result = await mapRows(rows)
            } while revision != orderRevision

            filteredCount = count
            updateData(with: result, changeType: .searchFilter)
            hasMoreData = result.count == pageSize
        }
    }

    func addNewItem(
        _ payload: PasteboardModel.Payload, sourceApp: NSRunningApplication?,
        chipId: Int = -1, isDrop: Bool = false, stackIndex: Int? = nil, onPrepared: (() -> Void)? = nil
    ) -> Bool {
        let destination = isDrop ? nil : Stack.shared.session.map { Stack.Destination($0, stackIndex) }
        if payload.data.count > 1_048_576, isDrop ? payload.type == .string : payload.type.isText() {
            ingestionTask = ingestText(
                payload, sourceApp: sourceApp, chipId: chipId, destination: destination, onRichTextPrepared: onPrepared
            )
            if payload.type == .string { onPrepared?() }
            return true
        }
        guard let model = PasteboardModel(with: payload, sourceApp: sourceApp) else { return false }
        if chipId != -1 { model.updateGroup(val: chipId) }
        PasteMetadataCache.shared.invalidateTagTypesCache(model)

        let previous = ingestionTask
        ingestionTask = Task {
            await previous?.value
            await insertModel(model, destination: destination)
            // 识别不放进入库队列：Vision 首次加载模型可能耗时十几秒，不能阻塞后续条目入库
            Task(priority: .utility) { await self.runOCRIfNeeded(model) }
        }
        onPrepared?()
        return true
    }

    func runOCRIfNeeded(_ model: PasteboardModel) async {
        guard model.type == .image, let id = model.id else { return }
        let rawText = await OCRViewService.shared.recognizeText(from: model.data)
        guard !rawText.isEmpty else { return }
        model.updateSearchText(val: PasteboardModel.normalizeSearchText(rawText))
        await sqlManager.update(id: id, item: model)
    }

    private func prepareApp(for model: PasteboardModel) async -> Bool {
        do {
            let id: Int64
            if let existing = model.appID {
                id = existing
            } else {
                id = try await sqlManager.resolveApp(
                    name: model.appName, path: model.appPath, bundleID: model.sourceBundleID
                )
            }
            model.appID = id
            return true
        } catch {
            log.error("\(PasteCaptureLog.prefix)保存来源应用失败：\(error)")
            return false
        }
    }

    func insertModel(_ model: PasteboardModel, destination: Stack.Destination? = nil) async {
        guard await prepareApp(for: model) else { return }
        let sourceAppID = model.appID
        let result = await sqlManager.insert(
            item: model,
            timestamp: model.timestamp,
            group: model.group
        )
        guard result.id >= 0 else { return }
        model.appID = result.appID
        await sqlManager.refreshAppCache()
        SourceAppCache.shared.refreshIconIfNeeded(for: sourceAppID)
        AppColorService.shared.updateColor(for: model)
        let count = await sqlManager.getTotalCount()
        model.id = result.id
        if let drop = destination, drop.session == Stack.shared.session { Stack.shared.add([model], at: drop.index) }
        if let group = result.group {
            model.updateGroup(val: group)
        }
        totalCount = count
        if isInFilterMode, let filter = currentFilter {
            filteredCount = await sqlManager.getCount(filter: filter)
            guard let id = model.id,
                await sqlManager.getCount(filter: filter && Col.id == id) > 0
            else {
                PasteCaptureLog.info("条目未进入当前筛选列表，id=\(result.id)")
                return
            }
        } else {
            filteredCount = count
        }

        var list = dataList.value
        list.removeAll(where: { $0.uniqueId == model.uniqueId })
        list.insert(model, at: 0)
        let truncated = Array(list.prefix(pageSize))
        hasMoreData = list.count >= pageSize

        pageIndex = 0
        lastRequestedPage = 0
        loadPageTask?.cancel()
        isLoadingPage = false

        updateData(with: truncated, changeType: .new)
        PasteCaptureLog.info("条目已发布到历史列表，id=\(result.id)")
    }

    func reloadHistory() async {
        guard !isReloading else { return }
        isReloading = true
        defer { isReloading = false }
        loadPageTask?.cancel()
        searchTask?.cancel()
        isLoadingPage = false
        guard let list = await loadHistoryPage() else { return }
        pageIndex = 0
        lastRequestedPage = 0
        updateData(with: list, changeType: .delete)
    }

    /// 编辑更新
    func updateItemContent(
        id: Int64,
        content: PasteContent,
        searchText: String
    ) async -> Bool {
        let loadedLimit = max(pageSize, dataList.value.count)
        loadPageTask?.cancel()
        isLoadingPage = false

        guard
            await sqlManager.updateItemContent(
                id: id,
                content: content,
                searchText: searchText
            )
        else {
            return false
        }

        let list: [PasteboardModel]
        if isInFilterMode, let currentFilter {
            let rows = await sqlManager.search(filter: currentFilter, limit: loadedLimit)
            list = await mapRows(rows)
        } else {
            list = await getItems(limit: loadedLimit)
        }

        totalCount = await sqlManager.getTotalCount()
        if isInFilterMode, let currentFilter {
            filteredCount = await sqlManager.getCount(filter: currentFilter)
        } else {
            filteredCount = totalCount
        }
        let effectiveTotal = isInFilterMode ? filteredCount : totalCount
        hasMoreData = list.count < effectiveTotal
        pageIndex = max(0, (list.count - 1) / pageSize)
        lastRequestedPage = pageIndex
        updateData(with: list, changeType: .moveToFirst)
        return true
    }
}
