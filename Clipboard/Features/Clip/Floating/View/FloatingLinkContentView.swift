//
//  FloatingLinkContentView.swift
//  Clipboard
//
//  Created by crown on 2026/10/2
//

import AppKit
import SnapKit

// MARK: - FloatingLinkContentView

final class FloatingLinkContentView: NSView {
    private let iconView = NSImageView()
    private let titleLabel = NSTextField(labelWithString: "")
    private let urlLabel = NSTextField(labelWithString: "")
    private lazy var previewRequest = LinkPreviewRequest(view: self)
    private var storedTask: Task<Void, Never>?
    private let displayMode: FloatingDisplayMode

    init(model: PasteboardModel, keyword: String, displayMode: FloatingDisplayMode) {
        self.displayMode = displayMode
        super.init(frame: .zero)

        setupViews()
        configure(with: model, keyword: keyword)
    }

    @available(*, unavailable)
    required init?(coder _: NSCoder) {
        fatalError()
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        previewRequest.viewDidMoveToWindow()
    }

    override func viewWillDraw() {
        super.viewWillDraw()
        previewRequest.updateVisibility()
    }

    private func setupViews() {
        iconView.imageScaling = .scaleProportionallyUpOrDown
        iconView.image = NSImage(systemSymbolName: "link", accessibilityDescription: nil)
        iconView.contentTintColor = .secondaryLabelColor
        addSubview(iconView)
        iconView.snp.makeConstraints { make in
            make.leading.equalToSuperview()
            make.centerY.equalToSuperview()
            make.width.height.equalTo(20)
        }

        let textStack = NSStackView()
        textStack.orientation = .vertical
        textStack.alignment = .leading
        textStack.spacing = 2
        addSubview(textStack)
        textStack.snp.makeConstraints { make in
            make.leading.equalTo(iconView.snp.trailing).offset(Const.space6)
            make.trailing.equalToSuperview()
            make.centerY.equalToSuperview()
        }

        titleLabel.font = .systemFont(ofSize: NSFont.systemFontSize, weight: .medium)
        titleLabel.lineBreakMode = .byTruncatingTail
        titleLabel.maximumNumberOfLines = 1

        urlLabel.font = .systemFont(ofSize: NSFont.labelFontSize, weight: .regular)
        urlLabel.textColor = .secondaryLabelColor
        urlLabel.lineBreakMode = .byTruncatingMiddle
        urlLabel.maximumNumberOfLines = 1

        textStack.addArrangedSubview(titleLabel)
        textStack.addArrangedSubview(urlLabel)
        if displayMode == .minimal {
            urlLabel.isHidden = true
            titleLabel.snp.makeConstraints { $0.width.equalTo(textStack) }
        }
    }

    private func configure(with model: PasteboardModel, keyword: String) {
        let urlString = model.attributeString.string
        if keyword.isEmpty {
            urlLabel.stringValue = urlString
        } else {
            urlLabel.attributedStringValue = model.highlightedPlainText(keyword: keyword)
        }

        loadMetadata(model: model)
    }

    private func loadMetadata(model: PasteboardModel) {
        let urlString = model.attributeString.string
        applyMetadata(title: nil, icon: nil, urlString: urlString)
        guard let url = urlString.trimmingCharacters(in: .whitespacesAndNewlines).asCompleteURL() else { return }
        let modelID = model.uniqueId
        let urgent = LinkPreviewMetadata.isUrgent(model)

        if let cached = LinkPreviewStore.cached(modelID) {
            apply(cached, urlString: urlString)
            if !cached.imagesLoaded { loadRemote(modelID: modelID, url: url, urlString: urlString, urgent: urgent) }
            return
        }
        // 本地读取不进网络队列，避免排在慢请求之后
        storedTask = Task { [weak self] in
            let stored = await LinkPreviewStore.stored(modelID)
            guard !Task.isCancelled, let self else { return }
            if let stored { apply(stored, urlString: urlString) }
            if stored?.imagesLoaded != true {
                loadRemote(modelID: modelID, url: url, urlString: urlString, urgent: urgent)
            }
        }
    }

    private func loadRemote(modelID: String, url: URL, urlString: String, urgent: Bool) {
        let content = LinkPreviewMetadata.imageContent
        previewRequest.load(urgent: urgent) { [weak self] in
            let metadata = await LinkPreviewStore.fetch(modelID, url: url, content: content) { [weak self] title in
                guard let title else { return }
                self?.applyMetadata(title: title, icon: nil, urlString: urlString)
            }
            guard !Task.isCancelled, let self else { return true }
            if !metadata.isEmpty { apply(metadata, urlString: urlString) }
            return metadata.imagesLoaded
        }
    }

    /// 浮窗优先显示网站图标，没有时用预览图
    private func apply(_ metadata: LinkPreviewMetadata, urlString: String) {
        let icon = (metadata.iconImage ?? metadata.previewImage).map { NSImage(cgImage: $0, size: .zero) }
        applyMetadata(title: metadata.title, icon: icon, urlString: urlString)
    }

    private func applyMetadata(title: String?, icon: NSImage?, urlString: String) {
        let title = title?.trimmingCharacters(in: .whitespacesAndNewlines)
        titleLabel.stringValue =
            title.flatMap { $0.isEmpty ? nil : $0 }
            ?? URL(string: urlString)?.host() ?? urlString
        if displayMode == .minimal {
            toolTip = "\(titleLabel.stringValue)\n\(urlString)"
        }
        if let icon {
            iconView.image = icon
            iconView.contentTintColor = nil
        }
    }
}
