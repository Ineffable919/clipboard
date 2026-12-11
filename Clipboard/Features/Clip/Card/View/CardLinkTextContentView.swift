//
//  CardLinkTextContentView.swift
//  Clipboard
//
//  Created by crown on 2026/12/1
//

import AppKit
import SnapKit

// MARK: - CardLinkTextContentView

final class CardLinkTextContentView: NSView, PassthroughMouseEvents {
    private let textView = CardTextView()
    private lazy var previewRequest = LinkPreviewRequest(view: self)
    private var storedTask: Task<Void, Never>?

    private var model: PasteboardModel
    private var keyword: String
    private var title: String?
    private var requestedModelID = ""

    init(model: PasteboardModel, keyword: String) {
        self.model = model
        self.keyword = keyword
        super.init(frame: .zero)
        textView.trailingInset = Const.space20
        addSubview(textView)
        textView.snp.makeConstraints { $0.edges.equalToSuperview() }
        render()
        loadTitle()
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

    func updateKeyword(_ keyword: String, model: PasteboardModel) {
        self.keyword = keyword
        self.model = model
        render()
    }

    func cancelLoad() {
        storedTask?.cancel()
        storedTask = nil
        previewRequest.cancel()
        requestedModelID = ""
    }

    // MARK: - Private

    private var urlString: String {
        model.attributeString.string.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func loadTitle() {
        guard requestedModelID != model.uniqueId,
            let url = urlString.asCompleteURL()
        else { return }
        let modelID = model.uniqueId
        requestedModelID = modelID
        let urgent = LinkPreviewMetadata.isUrgent(model)

        // 只需要标题，任何已保存的结果都可直接使用
        if let cached = LinkPreviewStore.cached(modelID) {
            applyTitle(cached.title)
            return
        }
        storedTask = Task { [weak self] in
            let stored = await LinkPreviewStore.stored(modelID)
            guard !Task.isCancelled, let self, requestedModelID == modelID else { return }
            if let stored {
                applyTitle(stored.title)
            } else {
                loadRemote(modelID: modelID, url: url, urgent: urgent)
            }
        }
    }

    private func loadRemote(modelID: String, url: URL, urgent: Bool) {
        previewRequest.load(urgent: urgent) { [weak self] in
            let metadata = await LinkPreviewStore.fetch(modelID, url: url, content: .title) { [weak self] title in
                guard let title else { return }
                self?.applyTitle(title)
            }
            guard !Task.isCancelled else { return true }
            if !metadata.isEmpty { self?.applyTitle(metadata.title) }
            return !metadata.isEmpty
        }
    }

    private func applyTitle(_ title: String?) {
        let normalized = title?
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacing(/\s+/, with: " ")
        let value = normalized.flatMap { $0.isEmpty || $0 == "/" ? nil : $0 }
        guard value != self.title else { return }
        self.title = value
        render()
    }

    private func render() {
        let titleText = title ?? urlString.asCompleteURL()?.host() ?? urlString
        let text = NSMutableAttributedString(
            string: titleText + "\n",
            attributes: [
                .font: NSFont.preferredFont(forTextStyle: .body).withWeight(.semibold),
                .foregroundColor: NSColor.labelColor
            ]
        )

        let url = NSMutableAttributedString(
            attributedString: keyword.isEmpty
                ? NSAttributedString(string: urlString)
                : model.highlightedPlainText(keyword: keyword)
        )
        let range = NSRange(location: 0, length: url.length)
        url.addAttributes(
            [
                .font: NSFont.preferredFont(forTextStyle: .body),
                .foregroundColor: NSColor.secondaryLabelColor
            ],
            range: range
        )
        let titleParagraph = NSMutableParagraphStyle()
        titleParagraph.paragraphSpacing = Const.space4
        text.addAttribute(
            .paragraphStyle,
            value: titleParagraph,
            range: NSRange(location: 0, length: text.length)
        )

        // URL 没有空格，按字符换行避免整段被挤到下一行
        let urlParagraph = NSMutableParagraphStyle()
        urlParagraph.lineBreakMode = .byCharWrapping
        url.addAttribute(.paragraphStyle, value: urlParagraph, range: range)
        text.append(url)

        textView.setText(text)
    }
}

private extension NSFont {
    func withWeight(_ weight: NSFont.Weight) -> NSFont {
        .systemFont(ofSize: pointSize, weight: weight)
    }
}
