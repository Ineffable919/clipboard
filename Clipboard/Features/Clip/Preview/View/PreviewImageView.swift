//
//  PreviewImageView.swift
//  Clipboard
//
//  Created by crown on 2026/8/26
//
//  图片及实况文本预览
//

import AppKit
import SnapKit

final class PreviewImageView: NSView, PreviewResettable {
    private let liveTextView: PreviewLiveTextView

    static func displaySize(
        for model: PasteboardModel,
        maxContentW: CGFloat,
        maxContentH: CGFloat
    ) -> CGSize? {
        guard let size = model.cachedImageSize, size.width > 0, size.height > 0 else { return nil }
        let scale = min(maxContentW / size.width, maxContentH / size.height, 1.0)
        return CGSize(
            width: min(ceil(size.width * scale), maxContentW),
            height: min(ceil(size.height * scale), maxContentH)
        )
    }

    init(
        model: PasteboardModel,
        maxContentW: CGFloat,
        maxContentH: CGFloat
    ) {
        let displaySize = Self.displaySize(for: model, maxContentW: maxContentW, maxContentH: maxContentH)
        // 按显示尺寸降采样，避免每次打开都解码原图
        let scale = NSScreen.screens.map(\.backingScaleFactor).max() ?? 2
        let side = displaySize.map { max($0.width, $0.height) } ?? Const.maxPreviewWidth
        liveTextView = PreviewLiveTextView(model: model, maxPixelSize: Int((side * scale).rounded(.up)))
        super.init(frame: .zero)
        setupViews()

        if let displaySize {
            liveTextView.snp.makeConstraints { make in
                make.center.equalToSuperview()
                make.width.equalTo(displaySize.width)
                make.height.equalTo(displaySize.height)
                make.leading.greaterThanOrEqualToSuperview()
                make.trailing.lessThanOrEqualToSuperview()
                make.top.greaterThanOrEqualToSuperview()
                make.bottom.lessThanOrEqualToSuperview()
            }
        } else {
            liveTextView.snp.makeConstraints { $0.edges.equalToSuperview() }
        }
    }

    @available(*, unavailable)
    required init?(coder _: NSCoder) {
        fatalError()
    }

    private func setupViews() {
        wantsLayer = true

        let checker = CheckerboardView()
        addSubview(checker)
        checker.snp.makeConstraints { $0.edges.equalToSuperview() }

        addSubview(liveTextView)
    }

    /// 跟随窗口缩放，按屏幕尺寸重新解码避免放大后模糊
    func fillWindow() {
        liveTextView.snp.remakeConstraints { $0.edges.equalToSuperview() }
        let screenSide = NSScreen.screens
            .map { max($0.frame.width, $0.frame.height) * $0.backingScaleFactor }
            .max() ?? Const.maxPreviewWidth * 2
        liveTextView.load(maxPixelSize: Int(screenSide.rounded(.up)))
    }

    func resetPreview() {
        liveTextView.resetPreview()
    }
}
