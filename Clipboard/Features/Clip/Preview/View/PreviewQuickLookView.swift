//
//  PreviewQuickLookView.swift
//  Clipboard
//
//  Created by crown on 2026/8/26
//
//  Quick Look 文件预览
//

import AppKit
import Quartz
import SnapKit

final class PreviewQuickLookView: NSView, PreviewResettable {
    private let url: URL
    private var quickLookView: QLPreviewView?

    init(filePath: String) {
        url = URL(fileURLWithPath: filePath)
        super.init(frame: .zero)
        wantsLayer = true

        guard let preview = QLPreviewView(frame: .zero, style: .normal) else {
            showFallbackIcon(for: url)
            return
        }

        preview.autoresizingMask = [.width, .height]
        quickLookView = preview

        addSubview(preview)
        preview.snp.makeConstraints { $0.edges.equalToSuperview() }
    }

    @available(*, unavailable)
    required init?(coder _: NSCoder) {
        fatalError()
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        guard window != nil, let quickLookView, quickLookView.previewItem == nil else { return }
        quickLookView.previewItem = url as QLPreviewItem
    }

    func resetPreview() {
        quickLookView?.previewItem = nil
        quickLookView?.removeFromSuperview()
        quickLookView = nil
    }

    private func showFallbackIcon(for url: URL) {
        let icon = NSWorkspace.shared.icon(forFile: url.path())
        let imageView = NSImageView()
        imageView.image = icon
        imageView.imageScaling = .scaleProportionallyUpOrDown
        addSubview(imageView)
        imageView.snp.makeConstraints { make in
            make.center.equalToSuperview()
            make.width.height.equalTo(128)
        }
    }
}
