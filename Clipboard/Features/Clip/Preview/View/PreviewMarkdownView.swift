//
//  PreviewMarkdownView.swift
//  Clipboard
//
//  Created by crown on 2026/7/1
//
//  markdown 预览内容视图：默认渲染，可切换查看原文
//

import AppKit
import SnapKit
import WebKit

final class PreviewMarkdownView: NSView, WKNavigationDelegate, WKUIDelegate {
    private let webView: WKWebView
    private let sourceScrollView = NSScrollView()
    private let sourceTextView = NSTextView()
    private let model: PasteboardModel
    private var renderTask: Task<Void, Never>?
    private var hasLoadedRenderedContent = false
    private var hasLoadedSourceContent = false

    /// 是否处于渲染态
    private(set) var isRendered = true

    init(model: PasteboardModel) {
        self.model = model
        let configuration = Self.makeWebConfiguration()
        webView = WKWebView(frame: .zero, configuration: configuration)
        super.init(frame: .zero)
        wantsLayer = true

        setupWebView()
        setupSourceScrollView()
        setupSourceTextView()
        setupLayout()

        applyContent()
    }

    @available(*, unavailable)
    required init?(coder _: NSCoder) {
        fatalError()
    }

    deinit {
        renderTask?.cancel()
    }

    override func layout() {
        let oldSize = sourceScrollView.frame.size
        super.layout()
        // 尺寸变化时 NSTextView 重排会自行滚动以保持可见位置，预览内容应始终从顶部开始
        defer {
            if sourceScrollView.frame.size != oldSize {
                sourceScrollView.contentView.scroll(to: .zero)
                sourceScrollView.reflectScrolledClipView(sourceScrollView.contentView)
            }
        }
        let contentWidth = sourceScrollView.contentSize.width
        guard contentWidth > 0 else { return }
        if sourceTextView.frame.width != contentWidth {
            sourceTextView.frame = NSRect(
                x: 0,
                y: 0,
                width: contentWidth,
                height: max(sourceScrollView.contentSize.height, 1)
            )
            sourceTextView.minSize = NSSize(width: 0, height: sourceScrollView.contentSize.height)
            sourceTextView.maxSize = NSSize(width: contentWidth, height: .greatestFiniteMagnitude)
            sourceTextView.textContainer?.containerSize = NSSize(
                width: contentWidth,
                height: .greatestFiniteMagnitude
            )
        }
    }

    // MARK: - Public API

    @discardableResult
    func toggleRendered() -> Bool {
        isRendered.toggle()
        applyContent()
        return isRendered
    }

    // MARK: - Private Setup

    private static func makeWebConfiguration() -> WKWebViewConfiguration {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        MarkdownHTMLSanitizer.install(in: configuration.userContentController)
        configuration.defaultWebpagePreferences.allowsContentJavaScript = false
        configuration.preferences.javaScriptCanOpenWindowsAutomatically = false
        configuration.suppressesIncrementalRendering = false
        return configuration
    }

    private func setupWebView() {
        webView.navigationDelegate = self
        webView.uiDelegate = self
        webView.allowsBackForwardNavigationGestures = false
        webView.allowsMagnification = false
    }

    private func setupSourceScrollView() {
        sourceScrollView.hasVerticalScroller = true
        sourceScrollView.hasHorizontalScroller = false
        sourceScrollView.autohidesScrollers = true
        sourceScrollView.scrollerStyle = .overlay
        sourceScrollView.borderType = .noBorder
        sourceScrollView.drawsBackground = false
        sourceScrollView.isHidden = true
    }

    private func setupSourceTextView() {
        sourceTextView.isEditable = false
        sourceTextView.isSelectable = true
        sourceTextView.drawsBackground = true
        sourceTextView.backgroundColor = .textBackgroundColor
        sourceTextView.isAutomaticLinkDetectionEnabled = false
        sourceTextView.textContainerInset = NSSize(width: Const.space8, height: Const.space8)
        sourceTextView.isVerticallyResizable = true
        sourceTextView.isHorizontallyResizable = false
        sourceTextView.autoresizingMask = .width
        sourceTextView.textContainer?.widthTracksTextView = true
        sourceTextView.layoutManager?.allowsNonContiguousLayout = true
        sourceScrollView.documentView = sourceTextView
    }

    private func setupLayout() {
        addSubview(webView)
        addSubview(sourceScrollView)

        webView.snp.makeConstraints { $0.edges.equalToSuperview() }
        sourceScrollView.snp.makeConstraints { $0.edges.equalToSuperview() }
    }

    // MARK: - Content

    private func applyContent() {
        webView.isHidden = !isRendered
        sourceScrollView.isHidden = isRendered

        if isRendered {
            loadRenderedContentIfNeeded()
        } else {
            loadSourceContentIfNeeded()
        }
        updateSourceBackground()
    }

    private func loadRenderedContentIfNeeded() {
        guard !hasLoadedRenderedContent, renderTask == nil else { return }

        let source = model.markdownSource
        if model.length <= Const.maxTextSize {
            applyRenderedHTML(MarkdownHTMLRenderer.htmlDocument(for: source))
            return
        }

        renderTask = Task { @concurrent [weak self] in
            let html = MarkdownHTMLRenderer.htmlDocument(for: source)
            guard !Task.isCancelled else { return }
            await self?.applyRenderedHTML(html)
        }
    }

    private func applyRenderedHTML(_ html: String) {
        guard !hasLoadedRenderedContent else { return }
        hasLoadedRenderedContent = true
        renderTask = nil
        webView.loadHTMLString(html, baseURL: URL(fileURLWithPath: "/"))
    }

    private func loadSourceContentIfNeeded() {
        guard !hasLoadedSourceContent else { return }
        hasLoadedSourceContent = true
        applyOriginalContent(source: model.markdownSource)
    }

    private func applyOriginalContent(source: String) {
        switch model.type {
        case .rich:
            applyOriginalRichContent()
        default:
            applyMarkdownSourceContent(source)
        }
    }

    private func applyOriginalRichContent() {
        let base =
            NSAttributedString(with: model.data, type: model.pasteboardType)
            ?? model.attributeString

        if model.hasBgColor {
            sourceTextView.textStorage?.setAttributedString(model.displayRichText(base))
        } else {
            let mutable = NSMutableAttributedString(attributedString: base)
            mutable.addAttribute(
                .foregroundColor,
                value: NSColor.labelColor,
                range: NSRange(location: 0, length: mutable.length)
            )
            sourceTextView.textStorage?.setAttributedString(mutable)
        }
        if let content = sourceTextView.textStorage {
            model.cachePreviewColors(content)
        }
    }

    private func applyMarkdownSourceContent(_ source: String) {
        sourceTextView.textStorage?.setAttributedString(
            NSAttributedString(
                string: source,
                attributes: [
                    .font: NSFont.monospacedSystemFont(ofSize: NSFont.systemFontSize - 1, weight: .regular),
                    .foregroundColor: NSColor.labelColor
                ]
            ))
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        updateSourceBackground()
    }

    private func updateSourceBackground() {
        effectiveAppearance.performAsCurrentDrawingAppearance {
            let background =
                model.type == .rich
                ? model.richBackground(on: .textBackgroundColor, forPreview: true)
                : nil
            sourceTextView.backgroundColor = background ?? .textBackgroundColor
            layer?.backgroundColor = isRendered ? nil : sourceTextView.backgroundColor.cgColor
        }
    }

    // MARK: - WKNavigationDelegate

    func webView(
        _: WKWebView,
        decidePolicyFor navigationAction: WKNavigationAction,
        decisionHandler: @escaping @MainActor @Sendable (WKNavigationActionPolicy) -> Void
    ) {
        guard navigationAction.navigationType == .linkActivated else {
            decisionHandler(.allow)
            return
        }

        guard let url = navigationAction.request.url else {
            decisionHandler(.cancel)
            return
        }
        if url.isFileURL, url.path == "/", url.fragment != nil {
            decisionHandler(.allow)
            return
        }

        guard ["http", "https", "mailto"].contains(url.scheme?.lowercased() ?? "") else {
            decisionHandler(.cancel)
            return
        }

        NSWorkspace.shared.open(url)
        decisionHandler(.cancel)
    }

    // MARK: - WKUIDelegate

    func webView(
        _: WKWebView,
        createWebViewWith _: WKWebViewConfiguration,
        for navigationAction: WKNavigationAction,
        windowFeatures _: WKWindowFeatures
    ) -> WKWebView? {
        guard let url = navigationAction.request.url,
            ["http", "https", "mailto"].contains(url.scheme?.lowercased() ?? "")
        else {
            return nil
        }

        NSWorkspace.shared.open(url)
        return nil
    }
}
