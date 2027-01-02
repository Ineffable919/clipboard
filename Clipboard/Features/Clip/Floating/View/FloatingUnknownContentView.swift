//
//  FloatingUnknownContentView.swift
//  Clipboard
//
//  Created by crown on 2026/12/15
//
//  悬浮列表中的未知内容行：提示图标加“预览不可用”
//

import AppKit
import SnapKit

final class FloatingUnknownContentView: NSView {
    init(displayMode: FloatingDisplayMode) {
        super.init(frame: .zero)

        let iconView = NSImageView()
        iconView.image = NSImage(systemSymbolName: "exclamationmark.triangle", accessibilityDescription: nil)
        iconView.contentTintColor = .tertiaryLabelColor
        addSubview(iconView)
        iconView.snp.makeConstraints { make in
            make.leading.equalToSuperview()
            make.centerY.equalToSuperview()
        }

        let label = NSTextField(labelWithString: String(localized: "previewUnavailable"))
        label.font = .systemFont(ofSize: displayMode.plainTextFontSize)
        label.textColor = .secondaryLabelColor
        label.lineBreakMode = .byTruncatingTail
        addSubview(label)
        label.snp.makeConstraints { make in
            make.leading.equalTo(iconView.snp.trailing).offset(Const.space6)
            make.trailing.lessThanOrEqualToSuperview()
            make.centerY.equalToSuperview()
        }
    }

    @available(*, unavailable)
    required init?(coder _: NSCoder) {
        fatalError()
    }
}
