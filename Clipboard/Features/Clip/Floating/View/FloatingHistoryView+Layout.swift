//
//  FloatingHistoryView+Layout.swift
//  Clipboard
//
//  Created by crown on 2026/9/5
//

import AppKit
import SnapKit

// MARK: - Setup & Data

extension FloatingHistoryView {
    func setup() {
        wantsLayer = true

        collectionLayout.scrollDirection = .vertical
        collectionLayout.minimumInteritemSpacing = 0
        collectionLayout.minimumLineSpacing = FloatConst.cardSpacing

        collectionLayout.sectionInset = scrollInsets
        collectionLayout.itemSize = NSSize(
            width: FloatConst.cardSize,
            height: FloatConst.cardHeight
        )

        collectionView.collectionViewLayout = collectionLayout
        collectionView.backgroundColors = [.clear]
        collectionView.isSelectable = true
        collectionView.allowsEmptySelection = false
        collectionView.allowsMultipleSelection = true
        collectionView.focusRingType = .none
        collectionView.delegate = self
        collectionView.register(
            FloatingCollectionItem.self,
            forItemWithIdentifier: FloatingCollectionItem.id
        )
        collectionView.registerForDraggedTypes(PasteboardType.supportTypes)
        collectionView.setDraggingSourceOperationMask(.every, forLocal: true)
        collectionView.setDraggingSourceOperationMask(.copy, forLocal: false)
        setupCallbacks()

        scrollView.wantsLayer = true
        scrollView.drawsBackground = false
        scrollView.hasVerticalScroller = true
        scrollView.autohidesScrollers = true
        scrollView.scrollerStyle = .overlay
        scrollView.verticalScrollElasticity = .automatic
        scrollView.horizontalScrollElasticity = .none
        scrollView.documentView = collectionView
        scrollView.scrollerInsets = NSEdgeInsets(
            top: scrollInsets.top,
            left: 0,
            bottom: scrollInsets.bottom,
            right: 0
        )
        addSubview(scrollView)

        setupSource()

        emptyStateView.isHidden = true
        addSubview(emptyStateView)

        scrollView.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }
        emptyStateView.snp.makeConstraints { make in
            make.center.equalToSuperview()
            make.leading.greaterThanOrEqualToSuperview().offset(Const.space16)
            make.trailing.lessThanOrEqualToSuperview().offset(-Const.space16)
        }
    }

    /// 头部与底部不再自带玻璃，列表滚到这两处时渐隐，避免卡片与控件重叠
    func updateEdgeFade() {
        guard #available(macOS 26.0, *), let layer = scrollView.layer else { return }
        let height = scrollView.bounds.height
        guard height > 0 else { return }
        // 渐变终点落在首尾卡片静止时的边缘，静止状态下卡片完整可见
        let top = displayMode.headerHeight
        let bottom = height - displayMode.footerHeight
        let spacing = displayMode.cardSpacing
        let stops = [0, top - 6, top + spacing, bottom - spacing, bottom + 6, height]
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        edgeFade.frame = layer.bounds
        edgeFade.colors = [NSColor.clear, .clear, .black, .black, .clear, .clear].map(\.cgColor)
        edgeFade.locations = stops.map { NSNumber(value: Double(min(max($0 / height, 0), 1))) }
        // 渐变按自上而下排列，未翻转的图层原点在底部
        let flipped = layer.contentsAreFlipped()
        edgeFade.startPoint = CGPoint(x: 0.5, y: flipped ? 0 : 1)
        edgeFade.endPoint = CGPoint(x: 0.5, y: flipped ? 1 : 0)
        if layer.mask !== edgeFade { layer.mask = edgeFade }
        CATransaction.commit()
    }

    private func setupCallbacks() {
        let clickGesture = NSClickGestureRecognizer(
            target: self,
            action: #selector(handleBackgroundClick(_:))
        )
        clickGesture.buttonMask = 0x1
        clickGesture.delegate = self
        addGestureRecognizer(clickGesture)

        collectionView.onBecomeFirstResponder = { [weak self] in
            self?.setFocusRegion(.collection)
        }
        collectionView.onDragMoved = { [weak self] screenPoint in
            self?.handleDragMoved(screenPoint)
        }
        collectionView.onDragEnded = { [weak self] screenPoint in
            self?.handleDragEnded(screenPoint)
        }
        collectionView.onShiftClick = { [weak self] clickedPath in
            guard let self else { return }
            let lower = min(selectedIndex, clickedPath.item)
            let upper = max(selectedIndex, clickedPath.item)
            collectionView.selectionIndexPaths = Set((lower...upper).map { IndexPath(item: $0, section: 0) })
            scrollTo(index: clickedPath.item)
        }
        collectionView.onClick = { [weak self] indexPath in
            guard let self else { return }
            resetSelectIndex(indexPath)
        }
    }

    private func setupSource() {
        dataSource = NSCollectionViewDiffableDataSource<Int, PasteboardModel>(
            collectionView: collectionView
        ) { [weak self] collectionView, indexPath, model in
            guard let self else { return nil }
            guard
                let item = collectionView.makeItem(
                    withIdentifier: FloatingCollectionItem.id,
                    for: indexPath
                ) as? FloatingCollectionItem
            else { return nil }
            let row = indexPath.item
            item.configure(
                with: model,
                keyword: PasteDataStore.main.searchWord,
                isFocused: env.focusRegion == .collection,
                quickPasteIndex: quickPasteDisplayIndex(for: row),
                displayMode: displayMode
            )
            item.setShowPlainTextIndicator(isPlainTextModifierPressed)
            bindActions(to: item, model: model)
            return item
        }
    }

    private func bindActions(to item: FloatingCollectionItem, model: PasteboardModel) {
        item.onPaste = { [weak self] in
            guard let self, let row = dataSource.indexPath(for: model)?.item else { return }
            pasteItem(at: row)
        }
        item.onPastePlainText = { [weak self] in
            guard let self, let row = dataSource.indexPath(for: model)?.item else { return }
            pasteItem(at: row, isAttribute: false)
        }
        item.onCopy = { [weak self] in
            guard let self, let row = dataSource.indexPath(for: model)?.item else { return }
            copyItem(at: row)
        }
        item.onEdit = { [weak self] in
            guard let self, let row = dataSource.indexPath(for: model)?.item else { return }
            openEditWindow(at: row)
        }
        item.onDelete = { [weak self] in
            guard let self, let row = dataSource.indexPath(for: model)?.item else { return }
            requestDelete(at: row)
        }
        item.onTogglePreview = { [weak self] in
            guard let self, let row = dataSource.indexPath(for: model)?.item else { return }
            onTogglePreview?(row)
        }
        item.onAssignToChip = { [weak self] chipId in
            guard let self, let row = dataSource.indexPath(for: model)?.item else { return }
            _ = topVM?.assignModelToChip(model: dataList[row], chipId: chipId)
        }
        item.onCreateChip = { [weak self] model in
            self?.onCreateChip?(model)
        }
    }

    // MARK: - Data

    func applySnapshot(animating: Bool = false, completion: (() -> Void)? = nil) {
        var snapshot = NSDiffableDataSourceSnapshot<Int, PasteboardModel>()
        snapshot.appendSections([0])
        snapshot.appendItems(dataList, toSection: 0)
        dataSource.apply(snapshot, animatingDifferences: animating, completion: completion)
    }

    func resetToFirst(animated: Bool = false) {
        guard !dataList.isEmpty else { return }
        selectRow(0)
        scrollView.scroll(to: .zero, animated: animated)
        updateQuickPasteDisplay()
    }

    func adjustSelectionAfterDelete() {
        guard !dataList.isEmpty else {
            selectedIndex = 0
            return
        }
        selectedIndex = min(selectedIndex, dataList.count - 1)
        restoreSelection()
        scrollTo(index: selectedIndex)
    }

    func restoreSelection() {
        guard selectedIndex < dataList.count else { return }
        collectionView.selectionIndexPaths = [
            IndexPath(item: selectedIndex, section: 0)
        ]
    }

    func selectRow(_ index: Int) {
        guard index >= 0, index < dataList.count else { return }
        selectedIndex = index
        collectionView.selectionIndexPaths = [
            IndexPath(item: index, section: 0)
        ]
    }

    // MARK: - Scroll

    func scrollTo(index: Int, animated: Bool = true) {
        guard index >= 0,
            collectionView.numberOfSections > 0,
            index < collectionView.numberOfItems(inSection: 0)
        else {
            scrollView.stopScrolling()
            return
        }

        let indexPath = IndexPath(item: index, section: 0)
        guard let attrs = collectionView.layoutAttributesForItem(at: indexPath),
            let clipView = collectionView.enclosingScrollView?.contentView
        else {
            scrollView.stopScrolling()
            return
        }

        let visibleRect = clipView.documentVisibleRect
        let topCover = scrollInsets.top - Const.selectionBorderWidth
        let bottomCover = scrollInsets.bottom
        let peek = displayMode.cardHeight / 3

        let effectiveMinY = visibleRect.minY + topCover + peek
        let effectiveMaxY = visibleRect.maxY - bottomCover - peek

        var newOriginY = visibleRect.origin.y
        if attrs.frame.minY < effectiveMinY {
            newOriginY = attrs.frame.minY - topCover - peek
        } else if attrs.frame.maxY > effectiveMaxY {
            newOriginY =
                attrs.frame.maxY + bottomCover + peek - visibleRect.height
        }

        let maxScrollY = max(
            0,
            collectionView.bounds.height - visibleRect.height
        )
        newOriginY = min(max(0, newOriginY), maxScrollY)

        scrollView.scroll(to: NSPoint(x: 0, y: newOriginY), animated: animated)
    }

    // MARK: - Quick Paste Display

    func updateQuickPasteDisplay() {
        for case let item as FloatingCollectionItem
            in collectionView.visibleItems()
        {
            guard let indexPath = collectionView.indexPath(for: item) else {
                continue
            }
            item.setQuickPasteIndex(quickPasteDisplayIndex(for: indexPath.item))
        }
    }

    func quickPasteDisplayIndex(for rowIndex: Int) -> Int? {
        guard isQuickPastePressed, rowIndex < 9 else { return nil }
        return rowIndex + 1
    }

    func updatePlainTextIndicatorDisplay() {
        for case let item as FloatingCollectionItem in collectionView.visibleItems() {
            item.setShowPlainTextIndicator(isPlainTextModifierPressed)
        }
    }
}
