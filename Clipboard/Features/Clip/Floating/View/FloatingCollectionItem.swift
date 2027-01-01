//
//  FloatingCollectionItem.swift
//  Clipboard
//
//  Created by crown on 2026/9/5
//

import AppKit
import Combine

final class FloatingCollectionItem: NSCollectionViewItem {
    static let id = NSUserInterfaceItemIdentifier("FloatingCollectionItem")

    private var isFocused = true
    private var linkPreviewCancellable: AnyCancellable?
    let cardView = FloatingCardRowView()

    deinit {
        MainActor.assumeIsolated {
            cardView.removeFromSuperview()
        }
    }

    override func loadView() {
        view = cardView
        linkPreviewCancellable = UserDefaults.standard
            .publisher(for: \.enableLinkPreview)
            .dropFirst()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.cardView.reloadLinkContent() }
    }

    func configure(
        with model: PasteboardModel,
        keyword: String,
        isFocused: Bool,
        quickPasteIndex: Int?,
        displayMode: FloatingDisplayMode = .standard
    ) {
        self.isFocused = isFocused
        cardView.configure(
            with: model,
            keyword: keyword,
            isSelected: isSelected,
            isFocused: isFocused,
            quickPasteIndex: quickPasteIndex,
            displayMode: displayMode
        )
    }

    override var draggingImageComponents: [NSDraggingImageComponent] {
        guard let history = collectionView?.delegate as? FloatingHistoryView,
            let drag = history.drag else { return super.draggingImageComponents }
        if drag.preview.isVisible { return [] }
        guard let image = dragImage() else { return super.draggingImageComponents }
        let component = NSDraggingImageComponent(key: .icon)
        component.contents = image
        component.frame = view.bounds
        return [component]
    }

    func dragImage() -> NSImage? {
        guard let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return nil }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        cardView.updateSelection(isSelected: false, isFocused: isFocused)
        view.cacheDisplay(in: view.bounds, to: bitmap)
        cardView.updateSelection(isSelected: isSelected, isFocused: isFocused)
        CATransaction.commit()
        let image = NSImage(size: view.bounds.size)
        image.addRepresentation(bitmap)
        return image
    }

    func setFocused(_ focused: Bool) {
        isFocused = focused
        cardView.updateSelection(isSelected: isSelected, isFocused: focused)
    }

    func setQuickPasteIndex(_ index: Int?) {
        cardView.quickPasteIndex = index
    }

    func setShowPlainTextIndicator(_ show: Bool) {
        cardView.showPlainTextIndicator = show
    }

    override var isSelected: Bool {
        didSet {
            cardView.updateSelection(
                isSelected: isSelected,
                isFocused: isFocused
            )
        }
    }

    var onPaste: (() -> Void)? {
        get { cardView.onPaste }
        set { cardView.onPaste = newValue }
    }

    var onPastePlainText: (() -> Void)? {
        get { cardView.onPastePlainText }
        set { cardView.onPastePlainText = newValue }
    }

    var onCopy: (() -> Void)? {
        get { cardView.onCopy }
        set { cardView.onCopy = newValue }
    }

    var onEdit: (() -> Void)? {
        get { cardView.onEdit }
        set { cardView.onEdit = newValue }
    }

    var onDelete: (() -> Void)? {
        get { cardView.onDelete }
        set { cardView.onDelete = newValue }
    }

    var onTogglePreview: (() -> Void)? {
        get { cardView.onTogglePreview }
        set { cardView.onTogglePreview = newValue }
    }

    var onAssignToChip: ((Int) -> Void)? {
        get { cardView.onAssignToChip }
        set { cardView.onAssignToChip = newValue }
    }

    var onCreateChip: ((PasteboardModel) -> Void)? {
        get { cardView.onCreateChip }
        set { cardView.onCreateChip = newValue }
    }
}
