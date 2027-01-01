//
//  CardLinkPreviewContentView.swift
//  Clipboard
//
//  Created by crown on 2026/4/12
//

import AppKit
import QuartzCore
import SnapKit

// MARK: - CardLinkPreviewContentView

final class CardLinkPreviewContentView: NSView, PassthroughMouseEvents {
    // MARK: - Subviews

    private let imageBackground = CAGradientLayer()

    private lazy var imageContainerView: NSView = {
        let view = NSView()
        view.wantsLayer = true
        view.layer?.addSublayer(imageBackground)
        return view
    }()

    private lazy var previewImageView: NSView = {
        let view = NSView()
        view.wantsLayer = true
        view.layerContentsRedrawPolicy = .never
        view.layer?.masksToBounds = true
        view.isHidden = true
        return view
    }()

    private lazy var iconImageView: NSImageView = {
        let image = NSImageView()
        image.imageScaling = .scaleProportionallyUpOrDown
        image.isHidden = true
        return image
    }()

    private lazy var placeholderImageView: NSImageView = {
        let image = NSImageView()
        image.image = NSImage(
            systemSymbolName: "safari",
            accessibilityDescription: nil
        )
        image.symbolConfiguration = .init(pointSize: 42, weight: .regular)
        image.imageScaling = .scaleProportionallyUpOrDown
        return image
    }()

    private lazy var infoView: DynamicBackgroundView = {
        let view = DynamicBackgroundView()
        view.wantsLayer = true
        return view
    }()

    private lazy var titleLabel: NSTextField = {
        let field = NSTextField(labelWithString: "")
        field.font = .systemFont(
            ofSize: NSFont.systemFontSize,
            weight: .semibold
        )
        field.textColor = .labelColor
        field.lineBreakMode = .byTruncatingTail
        field.maximumNumberOfLines = 1
        return field
    }()

    private lazy var urlLabel: NSTextField = {
        let field = NSTextField(labelWithString: "")
        field.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
        field.textColor = .secondaryLabelColor
        field.lineBreakMode = .byTruncatingMiddle
        field.maximumNumberOfLines = 1
        field.usesSingleLineMode = true
        field.cell?.wraps = false
        field.cell?.truncatesLastVisibleLine = true
        field.allowsEditingTextAttributes = false
        return field
    }()

    // MARK: - State

    private lazy var previewRequest = LinkPreviewRequest(view: self)
    private var storedTask: Task<Void, Never>?

    private var requestedModelID = ""
    private var previewSize: NSSize?

    // MARK: - Init

    init(model: PasteboardModel, keyword: String) {
        super.init(frame: .zero)
        wantsLayer = true
        layer?.masksToBounds = true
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

    // MARK: - Public

    func configure(with model: PasteboardModel, keyword: String) {
        let urlString = model.attributeString.string
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let url = urlString.asCompleteURL()

        urlLabel.attributedStringValue = makeURLAttributedString(
            urlString: url.map(Self.displayURL) ?? urlString,
            keyword: keyword
        )

        guard requestedModelID != model.uniqueId else { return }
        cancelLoad()
        titleLabel.stringValue = url?.host() ?? urlString
        resetImageViews()

        guard let url else { return }
        let modelID = model.uniqueId
        requestedModelID = modelID
        let urgent = LinkPreviewMetadata.isUrgent(model)

        if let cached = LinkPreviewStore.cached(modelID) {
            applyMetadata(cached, url: url, animated: false)
            if !cached.imagesLoaded { loadRemote(modelID: modelID, url: url, urgent: urgent) }
            return
        }
        // 本地读取不进网络队列，避免排在慢请求之后
        storedTask = Task { [weak self] in
            let stored = await LinkPreviewStore.stored(modelID)
            guard !Task.isCancelled, let self, requestedModelID == modelID else { return }
            if let stored { applyMetadata(stored, url: url, animated: false) }
            if stored?.imagesLoaded != true { loadRemote(modelID: modelID, url: url, urgent: urgent) }
        }
    }

    func cancelLoad() {
        storedTask?.cancel()
        storedTask = nil
        previewRequest.cancel()
        requestedModelID = ""
    }

    private func loadRemote(modelID: String, url: URL, urgent: Bool) {
        let content = LinkPreviewMetadata.imageContent
        previewRequest.load(urgent: urgent) { [weak self] in
            let metadata = await LinkPreviewStore.fetch(modelID, url: url, content: content) { [weak self] title in
                guard let title, !Task.isCancelled, let self, self.requestedModelID == modelID else { return }
                self.applyTitle(title, url: url)
            }

            guard !Task.isCancelled, let self, requestedModelID == modelID else { return true }
            if !metadata.isEmpty { applyMetadata(metadata, url: url, animated: true) }
            return metadata.imagesLoaded
        }
    }

    func updateKeyword(_ keyword: String, model: PasteboardModel) {
        configure(with: model, keyword: keyword)
    }

    // MARK: - Appearance

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        updateBackground()
    }

    override func layout() {
        super.layout()
        imageBackground.frame = imageContainerView.bounds
        updatePreviewScaling()
    }

    // MARK: - Private: Layout

    private func setupViews() {
        addSubview(imageContainerView)
        addSubview(infoView)

        imageContainerView.addSubview(placeholderImageView)
        imageContainerView.addSubview(previewImageView)
        imageContainerView.addSubview(iconImageView)

        infoView.addSubview(titleLabel)
        infoView.addSubview(urlLabel)

        infoView.snp.makeConstraints { make in
            make.leading.trailing.bottom.equalToSuperview()
            make.height.equalTo(48)
        }

        imageContainerView.snp.makeConstraints { make in
            make.top.leading.trailing.equalToSuperview()
            make.bottom.equalTo(infoView.snp.top)
        }

        previewImageView.snp.makeConstraints { $0.edges.equalToSuperview() }

        iconImageView.snp.makeConstraints { make in
            make.center.equalToSuperview()
            make.width.height.equalTo(42)
        }

        placeholderImageView.snp.makeConstraints { make in
            make.center.equalToSuperview()
            make.width.height.equalTo(42)
        }

        titleLabel.snp.makeConstraints { make in
            make.top.equalToSuperview().offset(Const.space8)
            make.leading.trailing.equalToSuperview().inset(Const.space8)
        }

        urlLabel.snp.makeConstraints { make in
            make.top.equalTo(titleLabel.snp.bottom).offset(Const.space4)
            make.leading.trailing.equalToSuperview().inset(Const.space8)
            make.bottom.lessThanOrEqualToSuperview().inset(Const.space4)
        }

        imageBackground.startPoint = CGPoint(x: 0.5, y: 1)
        imageBackground.endPoint = CGPoint(x: 0.5, y: 0)
        infoView.dynamicBackgroundColor = .textBackgroundColor
        updateBackground()
    }

    private func updateBackground() {
        let isDark = effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        effectiveAppearance.performAsCurrentDrawingAppearance {
            let top: NSColor = isDark ? .windowBackgroundColor : .white
            let bottom = NSColor(hex: isDark ? "#1C1C1E" : "#F2F2F7")
            imageBackground.colors = [top.cgColor, bottom.cgColor]
        }
        placeholderImageView.contentTintColor = isDark
            ? .white.withAlphaComponent(0.55)
            : .black.withAlphaComponent(0.5)
    }

    // MARK: - Private: Image state

    private func resetImageViews() {
        placeholderImageView.layer?.removeAnimation(forKey: "opacity")
        placeholderImageView.alphaValue = 1
        previewImageView.layer?.removeAnimation(forKey: "opacity")
        previewImageView.isHidden = true
        previewImageView.layer?.contents = nil
        previewSize = nil
        iconImageView.layer?.removeAnimation(forKey: "opacity")
        iconImageView.isHidden = true
        iconImageView.image = nil
    }

    private func applyTitle(_ title: String?, url: URL) {
        titleLabel.stringValue =
            Self.singleLineTitle(title) ?? url.host() ?? url.absoluteString
    }

    private func applyMetadata(_ metadata: LinkPreviewMetadata, url: URL, animated: Bool) {
        applyTitle(metadata.title, url: url)
        if let image = metadata.previewImage, image.width != image.height {
            previewSize = NSSize(width: image.width, height: image.height)
            updatePreviewScaling()
            previewImageView.layer?.contents = image
            revealImage(previewImageView, animated: animated)
        } else if let icon = metadata.previewImage ?? metadata.iconImage {
            iconImageView.image = NSImage(cgImage: icon, size: .zero)
            revealImage(iconImageView, animated: animated)
        }
    }

    private func updatePreviewScaling() {
        let size = imageContainerView.bounds.size
        guard let previewSize, size.width > 0, size.height > 0 else { return }
        let imageRatio = previewSize.width / previewSize.height
        let viewRatio = size.width / size.height
        // 比例接近时铺满，差异过大时保留整张图。
        let fills = max(imageRatio, viewRatio) <= 1.2 * min(imageRatio, viewRatio)
        previewImageView.layer?.contentsGravity = fills ? .resizeAspectFill : .resizeAspect
    }

    private func revealImage(_ view: NSView, animated: Bool) {
        view.isHidden = false
        view.alphaValue = 1
        placeholderImageView.alphaValue = 0
        guard animated, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return }

        for (imageView, targetOpacity) in [(view, 1), (placeholderImageView, 0)] {
            let animation = CABasicAnimation(keyPath: "opacity")
            animation.fromValue = 1 - targetOpacity
            animation.toValue = targetOpacity
            animation.duration = 0.18
            imageView.layer?.add(animation, forKey: "opacity")
        }
    }
}

// MARK: - URL label

extension CardLinkPreviewContentView {
    static func displayURL(_ url: URL) -> String {
        guard let host = url.host(), let scheme = url.scheme?.lowercased() else {
            return url.absoluteString
        }
        let domain = host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
        let prefix = scheme == "http" || scheme == "https" ? "" : scheme + "://"
        var value = prefix + domain + url.path(percentEncoded: false)
        if let query = url.query() {
            value += "?" + query
        }
        return value.trimmingCharacters(in: ["/"])
    }

    private static func singleLineTitle(_ title: String?) -> String? {
        guard let title else { return nil }
        let normalized =
            title
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacing(/\s+/, with: " ")
        return normalized.isEmpty || normalized == "/" ? nil : normalized
    }

    private func makeURLAttributedString(
        urlString: String,
        keyword: String
    ) -> NSAttributedString {
        let paragraphStyle = NSMutableParagraphStyle()
        paragraphStyle.lineBreakMode = .byTruncatingMiddle
        let baseAttrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: NSFont.smallSystemFontSize),
            .foregroundColor: NSColor.secondaryLabelColor,
            .paragraphStyle: paragraphStyle
        ]

        let mutable = NSMutableAttributedString(
            string: urlString,
            attributes: baseAttrs
        )

        guard !keyword.isEmpty else {
            return mutable
        }

        let plain = urlString as NSString
        let options: NSString.CompareOptions = [
            .caseInsensitive, .diacriticInsensitive, .widthInsensitive
        ]
        var searchRange = NSRange(location: 0, length: plain.length)

        while searchRange.length > 0 {
            let found = plain.range(
                of: keyword,
                options: options,
                range: searchRange,
                locale: .current
            )
            guard found.location != NSNotFound else { break }
            mutable.addAttribute(
                .backgroundColor,
                value: NSColor.systemYellow.withAlphaComponent(0.65),
                range: found
            )
            let next = found.location + found.length
            guard next < plain.length else { break }
            searchRange = NSRange(location: next, length: plain.length - next)
        }

        return mutable
    }
}
