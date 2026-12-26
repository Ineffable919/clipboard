//
//  PreviewTextScrollView.swift
//  Clipboard
//
//  Created by crown on 2026/12/04
//

import AppKit

final class PreviewTextScrollView: NSScrollView {
    private var tracksGesture = false
    /// 独立窗口交给系统缩放以保持阅读位置，Popover 尺寸变化仍回到顶部
    var keepsPosition = false {
        didSet {
            guard keepsPosition, let textView = documentView as? NSTextView else { return }
            textView.minSize = .zero
            textView.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: .greatestFiniteMagnitude)
        }
    }

    func resizeDocument(from oldSize: NSSize) {
        let size = contentSize
        guard !keepsPosition, let textView = documentView as? NSTextView, size.width > 0,
            frame.size != oldSize || textView.frame.width != size.width
        else { return }

        textView.frame = NSRect(x: 0, y: 0, width: size.width, height: max(size.height, 1))
        textView.minSize = NSSize(width: 0, height: size.height)
        textView.maxSize = NSSize(width: size.width, height: .greatestFiniteMagnitude)
        textView.textContainer?.containerSize = NSSize(
            width: max(size.width - textView.textContainerInset.width * 2, 0),
            height: .greatestFiniteMagnitude
        )

        if !isHidden { prepareToScroll() }
        if frame.size != oldSize {
            scrollToTop()
        }
    }

    func scrollToTop() {
        contentView.scroll(to: .zero)
        reflectScrolledClipView(contentView)
    }

    func prepareToScroll() {
        guard let textView = documentView as? NSTextView, let container = textView.textContainer,
            let layout = textView.layoutManager, contentSize.height > 0, container.size.width > 0
        else { return }

        // 提前排版当前视口和下一屏，避免首次滚动时文档仍只有一屏高
        let bounds = NSRect(x: 0, y: 0, width: container.size.width, height: contentSize.height * 2)
        layout.ensureLayout(forBoundingRect: bounds, in: container)
        let height = ceil(layout.usedRect(for: container).maxY) + textView.textContainerInset.height * 2
        if height > textView.frame.height {
            textView.setFrameSize(NSSize(width: textView.frame.width, height: height))
        }
    }

    func resetGesture() {
        tracksGesture = false
    }

    override func scrollWheel(with event: NSEvent) {
        guard acceptsScroll(phase: event.phase, momentum: event.momentumPhase) else { return }
        super.scrollWheel(with: event)
    }

    func acceptsScroll(phase: NSEvent.Phase, momentum: NSEvent.Phase) -> Bool {
        if !momentum.isEmpty {
            guard tracksGesture else { return false }
            if !momentum.isDisjoint(with: [.ended, .cancelled]) { resetGesture() }
            return true
        }

        if phase.isEmpty || phase.contains(.mayBegin) {
            resetGesture()
            return true
        }
        if phase.contains(.began) { tracksGesture = true }

        let accepts = tracksGesture
        if phase.contains(.cancelled) { resetGesture() }
        return accepts
    }
}
