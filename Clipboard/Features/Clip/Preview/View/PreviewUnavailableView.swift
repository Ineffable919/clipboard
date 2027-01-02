//
//  PreviewUnavailableView.swift
//  Clipboard
//
//  Created by crown on 2026/12/15
//
//  未知内容的预览占位：说明内容已保存、可以粘贴
//

import AppKit
import SnapKit

final class PreviewUnavailableView: NSView {
    override init(frame: NSRect) {
        super.init(frame: frame)

        let iconView = NSImageView()
        iconView.image = NSImage(systemSymbolName: "exclamationmark.triangle", accessibilityDescription: nil)
        iconView.imageScaling = .scaleProportionallyUpOrDown
        iconView.contentTintColor = .secondaryLabelColor
        iconView.snp.makeConstraints { make in
            make.size.equalTo(60)
        }

        let titleLabel = NSTextField(labelWithString: String(localized: "previewUnavailable"))
        titleLabel.font = .systemFont(ofSize: NSFont.preferredFont(forTextStyle: .title2).pointSize, weight: .medium)
        titleLabel.textColor = NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            return (isDark ? NSColor.white : .black).withAlphaComponent(0.85)
        }
        titleLabel.alignment = .center

        let detailLabel = NSTextField(wrappingLabelWithString: String(localized: "previewUnavailableDesc"))
        detailLabel.font = .preferredFont(forTextStyle: .body)
        detailLabel.textColor = NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            return isDark ? .white.withAlphaComponent(0.55) : .black.withAlphaComponent(0.5)
        }
        detailLabel.alignment = .center

        let stack = NSStackView(views: [iconView, titleLabel, detailLabel])
        stack.orientation = .vertical
        stack.alignment = .centerX
        stack.spacing = Const.space4
        stack.setCustomSpacing(Const.space16, after: iconView)
        addSubview(stack)
        stack.snp.makeConstraints { make in
            make.centerY.equalToSuperview()
            make.leading.trailing.equalToSuperview().inset(48)
        }
    }

    @available(*, unavailable)
    required init?(coder _: NSCoder) {
        fatalError()
    }
}
