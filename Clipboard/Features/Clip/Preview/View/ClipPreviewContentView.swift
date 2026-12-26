//
//  ClipPreviewContentView.swift
//  Clipboard
//
//  Created by crown on 2026/4/25
//
//  根据剪贴板内容类型切换对应预览视图
//

import AppKit
import SnapKit

final class ClipPreviewContentView: NSView {
    private var currentContentView: NSView?
    private var mouseMonitor: Any?

    var onMouseDown: (() -> Void)?

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.masksToBounds = true
        layer?.cornerRadius = Const.settingsRadius
        layer?.cornerCurve = .continuous
        layer?.borderColor = NSColor.separatorColor.cgColor
    }

    @available(*, unavailable)
    required init?(coder _: NSCoder) {
        fatalError()
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        layer?.borderColor = NSColor.separatorColor.cgColor
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window != nil {
            installMouseMonitor()
        } else {
            removeMouseMonitor()
        }
    }

    func configure(
        with model: PasteboardModel,
        maxContentH: CGFloat,
        maxContentW: CGFloat
    ) {
        reset()

        layer?.borderWidth = model.type == .unknown ? 0 : 1
        let contentView = makeContentView(for: model, maxContentH: maxContentH, maxContentW: maxContentW)
        addSubview(contentView)
        contentView.snp.makeConstraints { $0.edges.equalToSuperview() }
        currentContentView = contentView
    }

    func reset() {
        (currentContentView as? PreviewResettable)?.resetPreview()
        currentContentView?.removeFromSuperview()
        currentContentView = nil
    }

    func fillWindow() {
        (currentContentView as? PreviewImageView)?.fillWindow()
        (currentContentView as? PreviewTextContentView)?.fillWindow()
        (currentContentView as? PreviewMarkdownView)?.fillWindow()
    }

    static func webPreviewURL(for model: PasteboardModel) -> URL? {
        guard model.type == .link, PasteUserDefaults.enableLinkPreview, model.isLink else { return nil }
        return model.attributeString.string.asCompleteURL()
    }

    static func fittingTextSize(
        for model: PasteboardModel,
        maxSize: NSSize,
        minWidth: CGFloat,
        markdownSource: NSAttributedString?
    ) -> NSSize {
        let rendersMarkdown = model.usesMarkdownPreview && markdownSource == nil
        let inset = PreviewTextContentView.textInset
        let padding = rendersMarkdown
            ? MarkdownHTMLRenderer.bodyPadding
            : NSSize(width: inset.width * 2, height: inset.height * 2)
        let text = markdownSource ?? measuringText(for: model, rendersMarkdown: rendersMarkdown)
        let containerSize = NSSize(
            width: max(maxSize.width - padding.width, 1),
            height: max(maxSize.height - padding.height, 1)
        )
        // 独立排版器会连续排版全文，长文本先用前缀测量；前缀装不满容器时再测全文
        var storage = measuringStorage(
            text.length > 16384 ? text.attributedSubstring(from: NSRange(location: 0, length: 16384)) : text,
            size: containerSize, rendersMarkdown: rendersMarkdown
        )
        if storage.length < text.length, let layout = storage.layoutManagers.first,
            let container = layout.textContainers.first,
            NSMaxRange(layout.glyphRange(for: container)) >= layout.numberOfGlyphs
        {
            storage = measuringStorage(text, size: containerSize, rendersMarkdown: rendersMarkdown)
        }
        guard let layout = storage.layoutManagers.first, let container = layout.textContainers.first else {
            return maxSize
        }

        let naturalWidth = ceil(layout.usedRect(for: container).maxX) + padding.width
        let width = hasWrappedLineOutsideTable(in: container, layout: layout, storage: storage)
            ? maxSize.width
            : min(max(naturalWidth, minWidth), maxSize.width)
        let textWidth = max(width - padding.width, 1)
        if textWidth != container.size.width {
            container.size.width = textWidth
            layout.ensureLayout(for: container)
        }

        let height = layout.firstUnlaidCharacterIndex() < storage.length
            ? maxSize.height
            : min(ceil(layout.usedRect(for: container).maxY) + padding.height, maxSize.height)
        return NSSize(width: width, height: height)
    }

    /// 文本存储持有排版器和容器，返回存储即可保证三者存活
    private static func measuringStorage(
        _ text: NSAttributedString, size: NSSize, rendersMarkdown: Bool
    ) -> NSTextStorage {
        let storage = NSTextStorage(attributedString: text)
        let layout = NSLayoutManager()
        let container = NSTextContainer(size: size)
        if rendersMarkdown { container.lineFragmentPadding = 0 }
        storage.addLayoutManager(layout)
        layout.addTextContainer(container)
        layout.ensureLayout(for: container)
        return storage
    }

    private static func measuringText(for model: PasteboardModel, rendersMarkdown: Bool) -> NSAttributedString {
        if rendersMarkdown, model.length <= Const.maxTextSize {
            return MarkdownAttributedRenderer.renderSync(model.markdownSource)
        }
        if model.type == .rich {
            return RichTextCache.text(for: model)
                ?? model.attributeString
        }
        return NSAttributedString(
            string: PreviewTextContentView.plainText(for: model),
            attributes: [.font: PreviewTextContentView.textFont]
        )
    }

    private static func hasWrappedLineOutsideTable(
        in container: NSTextContainer, layout: NSLayoutManager, storage: NSTextStorage
    ) -> Bool {
        var wrapped = false
        let characters = storage.mutableString
        layout.enumerateLineFragments(forGlyphRange: layout.glyphRange(for: container)) { _, _, _, glyphs, stop in
            let end = NSMaxRange(layout.characterRange(forGlyphRange: glyphs, actualGlyphRange: nil))
            guard end > 0, end < characters.length else { return }
            if let last = UnicodeScalar(characters.character(at: end - 1)), CharacterSet.newlines.contains(last) {
                return
            }
            if let style = storage.attribute(.paragraphStyle, at: end - 1, effectiveRange: nil) as? NSParagraphStyle,
                style.textBlocks.contains(where: { $0 is NSTextTableBlock })
            {
                return
            }
            wrapped = true
            stop.pointee = true
        }
        return wrapped
    }

    var isMarkdownContent: Bool {
        currentContentView is PreviewMarkdownView
    }

    func toggleMarkdownMode() -> Bool {
        guard let markdownView = currentContentView as? PreviewMarkdownView else {
            return true
        }
        return markdownView.toggleRendered()
    }

    var visibleMarkdownSource: NSAttributedString? {
        (currentContentView as? PreviewMarkdownView)?.visibleSource
    }

    private func makeContentView(
        for model: PasteboardModel,
        maxContentH: CGFloat,
        maxContentW: CGFloat
    ) -> NSView {
        switch model.type {
        case .color:
            PreviewColorView(model: model)
        case .image:
            PreviewImageView(model: model, maxContentW: maxContentW, maxContentH: maxContentH)
        case .file:
            PreviewFileView(model: model)
        case .link:
            if let url = Self.webPreviewURL(for: model) {
                PreviewWebView(url: url)
            } else {
                PreviewTextContentView(model: model)
            }
        case .string, .rich:
            if model.usesMarkdownPreview {
                PreviewMarkdownView(model: model)
            } else {
                PreviewTextContentView(model: model)
            }
        case .unknown:
            PreviewUnavailableView()
        case .none:
            PreviewEmptyView()
        }
    }

    private func installMouseMonitor() {
        guard mouseMonitor == nil else { return }
        mouseMonitor = NSEvent.addLocalMonitorForEvents(matching: .leftMouseDown) { [weak self] event in
            guard let self, let viewWindow = window else { return event }
            guard event.window === viewWindow else { return event }
            let locationInSelf = convert(event.locationInWindow, from: nil)
            if bounds.contains(locationInSelf) {
                onMouseDown?()
            }
            return event
        }
    }

    private func removeMouseMonitor() {
        if let monitor = mouseMonitor {
            NSEvent.removeMonitor(monitor)
            mouseMonitor = nil
        }
    }
}
