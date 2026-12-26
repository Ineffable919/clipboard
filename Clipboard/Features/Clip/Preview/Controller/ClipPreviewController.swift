//
//  ClipPreviewController.swift
//  Clipboard
//
//  Created by crown on 2026/4/27
//
//  预览 ViewController：组装 header/content/footer 布局
//

import AppKit
import SnapKit

// MARK: - ClipPreviewController

final class ClipPreviewController: NSViewController {
    private static let verticalInset = Const.space8
    private static let contentSpacing = Const.space6
    private static let headerHeight: CGFloat = 24
    private static let barInset = Const.space12
    static let contentInset = Const.space6

    // MARK: - State

    private(set) var model: PasteboardModel?
    private var defaultBrowserName: String?
    private var defaultAppForFile: String?
    private var fileSize: String?
    private var metadataTask: Task<Void, Never>?
    private var limit = NSSize.zero

    // MARK: - Callbacks

    var onContentInteraction: (() -> Void)?
    var onDismiss: (() -> Void)?
    var onPinToChip: ((PasteboardModel, Int) -> Void)?
    var onUnpin: ((PasteboardModel) -> Void)?
    var onCreateChip: ((PasteboardModel) -> Void)?
    var onSizeChange: ((NSSize, Bool) -> Void)?
    var onDrag: (() -> Void)?

    // MARK: - Subviews

    private let headerView = PreviewHeaderBar()
    private let contentView = ClipPreviewContentView()
    private let footerView = PreviewFooterBar()
    private var contentBottomConstraint: Constraint?
    private var footerHeightConstraint: Constraint?

    // MARK: - Lifecycle

    override func loadView() {
        let dragView = PreviewDragView()
        dragView.excludedView = contentView
        dragView.onDrag = { [weak self] in self?.onDrag?() }
        view = dragView
        view.wantsLayer = true
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        setupLayout()
        bindActions()

        contentView.onMouseDown = { [weak self] in
            guard let self else { return }
            onContentInteraction?()
            view.window?.makeFirstResponder(contentView)
        }
        footerView.onStatisticsChange = { [weak self] in
            guard let self, let model, footerView.preferredTextWidth > footerView.bounds.width else { return }
            resize(for: model, footerHeight: footerView.preferredHeight)
        }
    }

    // MARK: - Public API

    @discardableResult
    func configure(
        with model: PasteboardModel,
        maxHeight: CGFloat = Const.maxPreviewHeight,
        maxWidth: CGFloat = Const.maxPreviewWidth
    ) -> NSSize {
        metadataTask?.cancel()
        metadataTask = nil

        self.model = model
        limit = NSSize(width: maxWidth, height: maxHeight)
        defaultBrowserName = nil
        defaultAppForFile = nil
        fileSize = nil

        headerView.configure(model: model)
        headerView.updateMarkdownToggle(visible: model.usesMarkdownPreview, isRendered: true)
        footerView.configure(
            model: model,
            fileSize: nil,
            browserName: nil,
            defaultAppForFile: nil
        )
        let footerHeight = footerView.preferredHeight
        footerHeightConstraint?.update(offset: footerHeight)

        // 不可用预览保留窗口尺寸，提示在标题栏下方的全部空间内居中
        footerView.isHidden = model.type == .unknown
        let bottomOffset = footerView.isHidden ? footerHeight + Self.verticalInset : -Self.contentSpacing
        contentBottomConstraint?.update(offset: bottomOffset)

        let reservedHeight = Self.reservedHeight(footerHeight: footerHeight)
        let size = fittedSize(for: model, reservedHeight: reservedHeight)
        contentView.configure(
            with: model,
            maxContentH: max(size.height - reservedHeight, 0),
            maxContentW: max(size.width - Self.contentInset * 2, 0)
        )

        if view.window?.isVisible != true {
            view.setFrameSize(size)
            view.layoutSubtreeIfNeeded()
        }

        metadataTask = Task { @MainActor [weak self] in
            self?.loadMetadata(for: model)
        }

        return size
    }

    func fillWindow() {
        contentView.fillWindow()
    }

    func refreshHeader() {
        guard let model else { return }
        headerView.configure(model: model)
    }

    func cleanup() {
        RichTextCache.scheduleClear()
        metadataTask?.cancel()
        metadataTask = nil
        model = nil
        defaultBrowserName = nil
        defaultAppForFile = nil
        fileSize = nil
        contentView.reset()
    }

    // MARK: - Layout

    private func setupLayout() {
        view.addSubview(headerView)
        view.addSubview(contentView)
        view.addSubview(footerView)

        headerView.snp.makeConstraints { make in
            make.top.equalToSuperview().inset(Self.verticalInset)
            make.leading.trailing.equalToSuperview().inset(Self.barInset)
            make.height.equalTo(Self.headerHeight)
        }

        contentView.snp.makeConstraints { make in
            make.top.equalTo(headerView.snp.bottom).offset(Self.contentSpacing)
            make.leading.trailing.equalToSuperview().inset(Self.contentInset)
            contentBottomConstraint = make.bottom.equalTo(footerView.snp.top).offset(-Self.contentSpacing).constraint
        }

        footerView.snp.makeConstraints { make in
            make.leading.trailing.equalToSuperview().inset(Self.barInset)
            make.bottom.equalToSuperview().inset(Self.verticalInset)
            footerHeightConstraint =
                make.height
                .equalTo(PreviewFooterBar.minimumHeight).constraint
        }
    }

    private static func reservedHeight(footerHeight: CGFloat) -> CGFloat {
        verticalInset * 2 + headerHeight + contentSpacing * 2 + footerHeight
    }

    private func fittedSize(
        for model: PasteboardModel, reservedHeight: CGFloat, markdownSource: NSAttributedString? = nil
    ) -> NSSize {
        let minWidth = max(headerView.fittingSize.width, footerView.preferredTextWidth) + Self.barInset * 2
        return ClipPreviewPopover.fitSize(
            for: model, reservedHeight: reservedHeight, minTextWidth: minWidth, limit: limit,
            markdownSource: markdownSource
        )
    }

    private func resize(for model: PasteboardModel, footerHeight: CGFloat, animated: Bool = true) {
        onSizeChange?(fittedSize(
            for: model, reservedHeight: Self.reservedHeight(footerHeight: footerHeight),
            markdownSource: contentView.visibleMarkdownSource
        ), animated)
    }

    // MARK: - Actions

    private func bindActions() {
        headerView.onClose = { [weak self] in
            self?.onDismiss?()
        }
        headerView.onShare = { [weak self] sourceView in
            guard let model = self?.model else { return }
            let items = model.shareableItems
            guard !items.isEmpty else { return }
            let picker = NSSharingServicePicker(items: items)
            picker.show(relativeTo: sourceView.bounds, of: sourceView, preferredEdge: .minY)
        }
        headerView.onEdit = { [weak self] in
            guard let model = self?.model else { return }
            self?.onDismiss?()
            EditWindowController.shared.openWindow(with: model)
        }
        headerView.onToggleMarkdown = { [weak self] in
            guard let self, let model else { return }
            let isRendered = contentView.toggleMarkdownMode()
            headerView.setMarkdownRendered(isRendered)
            resize(for: model, footerHeight: footerView.preferredHeight, animated: false)
        }
        headerView.onOpenWithApp = { [weak self] in
            guard let path = self?.model?.cachedFilePaths?.first else { return }
            NSWorkspace.shared.open(URL(fileURLWithPath: path))
        }
        headerView.onPinToChip = { [weak self] chipId in
            guard let model = self?.model else { return }
            self?.onPinToChip?(model, chipId)
            self?.headerView.configure(model: model)
        }
        headerView.onUnpin = { [weak self] in
            guard let model = self?.model else { return }
            self?.onUnpin?(model)
            self?.headerView.configure(model: model)
        }
        headerView.onCreateChip = { [weak self] in
            guard let model = self?.model else { return }
            self?.onCreateChip?(model)
        }
        footerView.onShowInFinder = { [weak self] in
            guard let path = self?.model?.cachedFilePaths?.first else { return }
            NSWorkspace.shared.selectFile(path, inFileViewerRootedAtPath: "")
        }
        footerView.onOpenInBrowser = { [weak self] in
            guard let url = self?.model?.attributeString.string.asCompleteURL()
            else { return }
            NSWorkspace.shared.open(url)
        }
    }

    // MARK: - Metadata Loading

    private func loadMetadata(for model: PasteboardModel) {
        guard !Task.isCancelled else { return }

        defaultBrowserName = bundleDisplayName(
            for: NSWorkspace.shared.urlForApplication(
                toOpen: URL(string: "https://")!
            )
        )

        let isSingleFile = model.type == .file && model.fileSize() == 1
        if isSingleFile, let filePath = model.cachedFilePaths?.first {
            let url = URL(fileURLWithPath: filePath)
            defaultAppForFile = bundleDisplayName(
                for: NSWorkspace.shared.urlForApplication(toOpen: url)
            )
            if let attrs = try? FileManager.default.attributesOfItem(
                atPath: url.path
            ),
                let size = attrs[.size] as? Int64
            {
                fileSize = size.formatted(.byteCount(style: .file))
            }
        }

        guard !Task.isCancelled else { return }

        headerView.configure(model: model)
        let previousFooterHeight = footerView.preferredHeight
        footerView.configure(
            model: model,
            fileSize: fileSize,
            browserName: defaultBrowserName,
            defaultAppForFile: defaultAppForFile
        )
        let footerHeight = footerView.preferredHeight
        if footerHeight != previousFooterHeight {
            footerHeightConstraint?.update(offset: footerHeight)
            resize(for: model, footerHeight: footerHeight)
        }
        headerView.updateOpenWithApp(
            isSingleFile: isSingleFile,
            defaultAppForFile: defaultAppForFile
        )
    }

    private func bundleDisplayName(for appURL: URL?) -> String? {
        guard let appURL, let bundle = Bundle(url: appURL) else { return nil }
        return bundle.object(forInfoDictionaryKey: "CFBundleDisplayName")
            as? String
            ?? bundle.object(forInfoDictionaryKey: "CFBundleName") as? String
    }
}
