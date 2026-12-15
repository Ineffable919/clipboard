//
//  CardUnknownContentView.swift
//  Clipboard
//
//  Created by crown on 2026/12/15
//
//  未知内容卡片：只显示占位图标，说明文字由底部栏展示
//

import AppKit
import SnapKit

final class CardUnknownContentView: NSView, PassthroughMouseEvents {
    private let iconView: NSImageView = {
        let view = NSImageView()
        view.image = NSImage(systemSymbolName: "exclamationmark.triangle", accessibilityDescription: nil)
        view.symbolConfiguration = .init(pointSize: 40, weight: .regular)
        view.contentTintColor = .tertiaryLabelColor
        return view
    }()

    override init(frame: NSRect) {
        super.init(frame: frame)
        addSubview(iconView)
        // 底部栏覆盖在内容区下方，图标在可见区域内居中
        iconView.snp.makeConstraints { make in
            make.centerX.equalToSuperview()
            make.centerY.equalToSuperview().offset(-Const.bottomSize / 2 + Const.space8)
        }
    }

    @available(*, unavailable)
    required init?(coder _: NSCoder) {
        fatalError()
    }
}
