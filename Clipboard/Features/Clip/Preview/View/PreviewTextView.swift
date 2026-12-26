//
//  PreviewTextView.swift
//  Clipboard
//
//  Created by crown on 2026/12/26
//

import AppKit

final class PreviewTextView: NSTextView {
    /// 系统让首行或末行可见时不含内边距，会滚掉顶部间距
    override func scrollToVisible(_ rect: NSRect) -> Bool {
        super.scrollToVisible(rect.insetBy(dx: 0, dy: -textContainerInset.height))
    }

    /// NSTextView 在拖拽缩放松手时会自行滚动到首行，滚掉顶部内边距
    override func viewDidEndLiveResize() {
        let origin = enclosingScrollView?.contentView.bounds.origin
        super.viewDidEndLiveResize()
        guard let origin, let scrollView = enclosingScrollView else { return }
        scrollView.contentView.scroll(to: origin)
        scrollView.reflectScrolledClipView(scrollView.contentView)
    }
}
