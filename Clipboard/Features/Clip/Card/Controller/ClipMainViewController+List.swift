//
//  ClipMainViewController+List.swift
//  Clipboard
//
//  Created by crown on 2026/9/5
//

import AppKit
import Combine

extension ClipMainViewController {
    func initDiffableDataSource() {
        diffableDataSource = NSCollectionViewDiffableDataSource<
            ClipSection, PasteboardModel
        >(
            collectionView: collectionView
        ) { [weak self] collectionView, indexPath, model in
            let item = collectionView.makeItem(
                withIdentifier: CollectionViewItem.identifier,
                for: indexPath
            )
            guard let self, let cItem = item as? CollectionViewItem else {
                return item
            }
            cItem.delegate = self
            cItem.configure(with: model, keyword: PasteDataStore.main.searchWord)
            cItem.quickPasteIndex = quickPasteIndex(for: indexPath.item)
            return cItem
        }
    }

    func applySnapshot(items: [PasteboardModel]? = nil, animating: Bool = true, completion: (() -> Void)? = nil) {
        var snapshot = NSDiffableDataSourceSnapshot<ClipSection, PasteboardModel>()
        snapshot.appendSections([.main])
        snapshot.appendItems(items ?? dataList.value)
        reorderHover = nil
        diffableDataSource.apply(snapshot, animatingDifferences: animating) { [weak self] in
            self?.updateEmptyState()
            completion?()
        }
    }

    func displayedModel(at indexPath: IndexPath) -> PasteboardModel? {
        diffableDataSource.itemIdentifier(for: indexPath)
    }

    var displayedItemCount: Int {
        collectionView.numberOfSections > 0 ? collectionView.numberOfItems(inSection: 0) : 0
    }

    func restoreSelection() {
        guard displayedItemCount > 0 else { return }
        setSelection(to: selectIndexPath)
        updateSelectedItemBorder()
    }
}

// MARK: - Focus

extension ClipMainViewController {
    func initFocus() {
        topBarView.onFocusRegionChange = { [weak self] region in
            self?.setFocusRegion(region)
        }

        topBarView.searchField.onBecomeFirstResponder = { [weak self] in
            self?.setFocusRegion(.search)
        }

        // 按下即离开搜索，与搜索框展开收起的响应保持同步
        let clickGesture = PressDownGestureRecognizer(
            target: self,
            action: #selector(handleContentViewClick(_:))
        )
        clickGesture.delegate = self
        contentView.addGestureRecognizer(clickGesture)
    }

    func setFocusRegion(_ region: FocusRegion) {
        guard region != focusRegion else { return }
        focusRegion = region
        if region != .collection {
            isQuickPastePressed = false
            isPlainTextModifierPressed = false
        }
        updateSelectedItemBorder()
        if region == .collection {
            Task { @MainActor [weak self] in
                guard let self, focusRegion == .collection else { return }
                view.window?.makeFirstResponder(collectionView)
            }
        }
    }

    func updateSelectedItemBorder() {
        let isFocused = focusRegion == .collection
        for indexPath in collectionView.selectionIndexPaths {
            (collectionView.item(at: indexPath) as? CollectionViewItem)?
                .setFocused(isFocused)
        }
    }

    @objc func handleContentViewClick(_: NSGestureRecognizer) {
        setFocusRegion(.collection)
        // 立即移交焦点，搜索框随按下同步收起
        view.window?.makeFirstResponder(collectionView)
    }
}

// MARK: - List Presenter

extension ClipMainViewController {
    func initListPresenter() {
        presenter.applyFull = { [weak self] items, animating, completion in
            self?.applySnapshot(items: items, animating: animating, completion: completion)
        }
        presenter.applyReorder = { [weak self] items in self?.applyReorder(items) }
        presenter.appendItems = { [weak self] newItems in
            guard let self else { return }
            var snapshot = diffableDataSource.snapshot()
            let existing = Set(snapshot.itemIdentifiers.map(\.uniqueId))
            let appended =
                newItems
                .filter { !existing.contains($0.uniqueId) }
            guard !appended.isEmpty else { return }
            snapshot.appendItems(appended, toSection: .main)
            reorderHover = nil
            diffableDataSource.applyIncrementally(snapshot) { [weak self] in
                self?.updateEmptyState()
            }
        }
        presenter.currentSnapshotItems = { [weak self] in
            self?.diffableDataSource.snapshot().itemIdentifiers ?? []
        }
        presenter.resetSelection = { [weak self] animated in
            guard let self else { return }
            scrollView.scroll(to: .zero, animated: animated)
            selectIndexPath = IndexPath(item: 0, section: 0)
            restoreSelection()
            updateQuickPasteDisplay()
        }
        presenter.restoreSelection = { [weak self] in self?.restoreSelection() }
        presenter.adjustAfterDelete = { [weak self] in self?.adjustSelectionAfterDelete() }
        // 抽屉的空状态在快照完成后更新，避免与删除动画重叠
        presenter.reconfigureItems = { [weak self] items in
            guard let self else { return }
            let identifiers = diffableDataSource.snapshot().itemIdentifiers
            let indexMap = Dictionary(uniqueKeysWithValues: identifiers.enumerated().map { ($1.uniqueId, $0) })
            for item in items {
                guard let idx = indexMap[item.uniqueId] else { continue }
                (collectionView.item(at: IndexPath(item: idx, section: 0)) as? CollectionViewItem)?
                    .configure(with: item, keyword: PasteDataStore.main.searchWord)
            }
        }

        presenter.previewIsShown = { [weak self] in self?.previewPopover?.isShown == true }
        presenter.closePreview = { [weak self] in self?.closePreviewPopover() }
        presenter.retargetPreview = { [weak self] in self?.retargetPreviewToSelection() }
        presenter.refreshPreviewHeader = { [weak self] in self?.previewPopover?.refreshHeader() }

        presenter.isVerticalScroll = false
        presenter.loadMoreThreshold = (Const.cardSize + Const.cardSpace) * 2

        presenter.startObserving(scrollView: scrollView)
    }
}

// MARK: - Observe

extension ClipMainViewController {
    func initObserve() {
        topBarView.searchField.$query
            .map(\.text)
            .removeDuplicates()
            .dropFirst()
            .debounce(for: .milliseconds(300), scheduler: DispatchQueue.main)
            .sink { [weak self] _ in
                guard let self else { return }
                topVM.handleQueryChange()
            }
            .store(in: &cancellables)

        store.chipsContentDidChange
            .receive(on: DispatchQueue.main)
            .sink { [weak self] in
                guard let self else { return }
                topBarView.reloadChips()
                applySnapshot(animating: false)
                restoreSelection()
            }
            .store(in: &cancellables)

        topVM.filterDidChange
            .debounce(for: .milliseconds(100), scheduler: DispatchQueue.main)
            .sink { [weak self] in
                guard let self else { return }
                topVM.performSearch()
            }
            .store(in: &cancellables)
    }

    private func adjustSelectionAfterDelete() {
        guard displayedItemCount > 0 else { return }
        let safeItem = min(selectIndexPath.item, displayedItemCount - 1)
        let safePath = IndexPath(item: safeItem, section: 0)
        selectIndexPath = safePath
        setSelection(to: safePath)
        scrollTo(indexPath: safePath, animated: false)
        updateSelectedItemBorder()
    }

    func updateEmptyState() {
        let isEmpty = diffableDataSource.snapshot().numberOfItems == 0
        emptyStateView.isHidden = !isEmpty
    }
}
