//
//  ClipPreviewPopover.swift
//  Clipboard
//
//  Created by crown on 2026/4/27
//
//  预览 Popover：NSPopover 子类，负责键盘事件拦截与尺寸计算
//

import AppKit
import Carbon

// MARK: - ClipPreviewPopover

final class ClipPreviewPopover: NSPopover {
    var onContentInteraction: (() -> Void)?
    var onPinToChip: ((PasteboardModel, Int) -> Void)?
    var onUnpin: ((PasteboardModel) -> Void)?
    var onCreateChip: ((PasteboardModel) -> Void)?
    var onDidClose: (() -> Void)?

    private var previewVC = ClipPreviewController()
    private nonisolated(unsafe) var keyMonitor: Any?

    // MARK: - Init

    override init() {
        super.init()
        behavior = .transient
        animates = true
        mountController()

        installKeyMonitor()
        // delegate 由宿主控制器占用，关闭完成改用通知回收
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleDidClose),
            name: NSPopover.didCloseNotification,
            object: self
        )
    }

    @available(*, unavailable)
    required init?(coder _: NSCoder) {
        fatalError()
    }

    deinit {
        MainActor.assumeIsolated {
            let monitor = keyMonitor
            if let monitor {
                NSEvent.removeMonitor(monitor)
        }
        }
    }

    // MARK: - Public API

    func configure(
        with model: PasteboardModel,
        maxHeight: CGFloat = Const.maxPreviewHeight,
        maxWidth: CGFloat = Const.maxPreviewWidth
    ) {
        let size = previewVC.configure(with: model, maxHeight: maxHeight, maxWidth: maxWidth)
        // 弹窗关闭后复用时，新尺寸可能需要重挂载控制器才会生效
        // 弹窗显示期间直接更新尺寸，保留当前窗口供切卡使用
        if !isShown, contentSize != size {
            contentViewController = nil
            contentViewController = previewVC
        }
        contentSize = size

        previewVC.onContentInteraction = { [weak self] in
            self?.onContentInteraction?()
        }
        previewVC.onDismiss = { [weak self] in
            self?.close()
        }
        previewVC.onPinToChip = { [weak self] model, chipId in
            self?.onPinToChip?(model, chipId)
        }
        previewVC.onUnpin = { [weak self] model in
            self?.onUnpin?(model)
        }
        previewVC.onCreateChip = { [weak self] model in
            self?.onCreateChip?(model)
        }
    }

    func retarget(
        to model: PasteboardModel,
        relativeTo rect: NSRect,
        of anchor: NSView,
        preferredEdge: NSRectEdge,
        maxHeight: CGFloat,
        maxWidth: CGFloat = Const.maxPreviewWidth
    ) {
        let wasAnimated = animates
        animates = false
        defer { animates = wasAnimated }

        configure(with: model, maxHeight: maxHeight, maxWidth: maxWidth)
        show(relativeTo: rect, of: anchor, preferredEdge: preferredEdge)
    }

    func refreshHeader() {
        previewVC.refreshHeader()
    }

    private func mountController() {
        contentViewController = previewVC
        previewVC.onSizeChange = { [weak self] size, animated in
            guard let self, contentSize != size else { return }
            let wasAnimated = animates
            animates = wasAnimated && animated
            contentSize = size
            animates = wasAnimated
        }
        previewVC.onDrag = { [weak self] in self?.detach() }
        _ = previewVC.view
    }

    /// 把现有预览视图整体移入独立窗口，避免重新加载造成闪烁
    private func detach() {
        guard isShown, let window = previewVC.view.window else { return }
        let frame = window.convertToScreen(previewVC.view.convert(previewVC.view.bounds, to: nil))
        let detached = previewVC
        let (pin, unpin, create) = (onPinToChip, onUnpin, onCreateChip)

        let wasAnimated = animates
        animates = false
        previewVC = ClipPreviewController()
        mountController()
        close()
        animates = wasAnimated

        let controller = PreviewWindowController(content: detached, frame: frame)
        controller.bindActions(onPinToChip: pin, onUnpin: unpin, onCreateChip: create)
        controller.drag()
    }

    private func cleanup() {
        previewVC.cleanup()
        previewVC.onContentInteraction = nil
        previewVC.onDismiss = nil
        previewVC.onPinToChip = nil
        previewVC.onUnpin = nil
        previewVC.onCreateChip = nil
        onContentInteraction = nil
        onPinToChip = nil
        onUnpin = nil
        onCreateChip = nil
    }

    @objc private func handleDidClose(_: Notification) {
        cleanup()
        onDidClose?()
    }

    // MARK: - Size Calculation

    private static var contentInsets: CGFloat { ClipPreviewController.contentInset * 2 }

    /// 根据 model 类型计算 Popover 的最佳尺寸，maxHeight/maxWidth 由调用侧传入可用屏幕空间
    static func fitSize(
        for model: PasteboardModel,
        reservedHeight: CGFloat,
        minTextWidth: CGFloat,
        limit: NSSize,
        markdownSource: NSAttributedString?
    ) -> NSSize {
        let maxHeight = min(Const.maxPreviewHeight, limit.height)
        let maxWidth = min(Const.maxPreviewWidth, limit.width)
        let contentMaxH = max(maxHeight - reservedHeight, 0)
        let minWidth = min(Const.minPreviewWidth, maxWidth)

        let width: CGFloat
        let contentHeight: CGFloat
        switch model.type {
        case .link where ClipPreviewContentView.webPreviewURL(for: model) == nil, .string, .rich:
            let textMaxWidth = min(Const.maxTextWidth + contentInsets, maxWidth)
            let textSize = ClipPreviewContentView.fittingTextSize(
                for: model,
                maxSize: NSSize(
                    width: max(textMaxWidth - contentInsets, 0),
                    height: min(Const.maxTextMeasurementHeight, contentMaxH)
                ),
                minWidth: max(max(minTextWidth, minWidth) - contentInsets, 0),
                markdownSource: markdownSource
            )
            width = min(textSize.width + contentInsets, textMaxWidth)
            contentHeight = min(textSize.height, Const.maxTextPreviewHeight)
        case .color:
            width = min(400, maxWidth)
            contentHeight = 270
        case .file, .link:
            width = ratioWidth(contentMaxH: contentMaxH, maxWidth: maxWidth)
            contentHeight = Const.maxContentHeight
        case .image:
            let size = PreviewImageView.displaySize(
                for: model, maxContentW: max(maxWidth - contentInsets, 0), maxContentH: contentMaxH
            )
            width = size.map { min(max($0.width + contentInsets, minWidth), maxWidth) } ?? maxWidth
            contentHeight = size?.height ?? 270
        case .unknown:
            let screenSize = NSScreen.main?.frame.size ?? .zero
            width = min(max(screenSize.width / 4, 380) + 10, maxWidth)
            contentHeight = max(screenSize.height / 4, 240)
        case .none:
            width = minWidth
            contentHeight = 270
        }

        let height = min(max(reservedHeight + contentHeight, Const.minPreviewHeight), maxHeight)
        return NSSize(width: width, height: height)
    }

    /// 内容高度受限时，按默认内容宽高比等比收窄，避免窗口被压成扁长条
    private static func ratioWidth(contentMaxH: CGFloat, maxWidth: CGFloat) -> CGFloat {
        let ratio = (Const.maxPreviewWidth - contentInsets) / Const.maxContentHeight
        let width = ceil(min(contentMaxH, Const.maxContentHeight) * ratio) + contentInsets
        return min(max(width, min(Const.minPreviewWidth, maxWidth)), maxWidth)
    }

    // MARK: - Key Monitor

    private func installKeyMonitor() {
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            // 方向键交给宿主按焦点处理，焦点在预览内时留给网页、文本等内容
            guard let self, isShown, Int(event.keyCode) == kVK_Escape else { return event }
            close()
            return nil
        }
    }
}
