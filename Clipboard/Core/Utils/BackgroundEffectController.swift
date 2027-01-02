//
//  BackgroundEffectController.swift
//  Clipboard
//
//  Created by crown on 2026/5/8
//
//  使用毛玻璃背景，窗口布局和圆角由调用方决定
//

import AppKit
import SnapKit

@MainActor
final class BackgroundEffectController {
    let effectView: NSVisualEffectView
    let contentContainer: NSView

    private let innerPadding: CGFloat

    init(cornerRadius: CGFloat, innerPadding: CGFloat = 0) {
        self.innerPadding = innerPadding

        contentContainer = NSView()
        effectView = Self.makeBackground(cornerRadius: cornerRadius)
    }

    func install(in host: NSView) {
        host.addSubview(effectView)
        effectView.snp.makeConstraints { make in
            make.leading.equalTo(innerPadding)
            make.trailing.equalTo(-innerPadding)
            make.top.equalToSuperview()
            make.bottom.equalTo(-innerPadding)
        }
        effectView.addSubview(contentContainer)
        contentContainer.snp.makeConstraints { $0.edges.equalToSuperview() }
    }

    static func makeBackground(cornerRadius: CGFloat) -> NSVisualEffectView {
        let effect = NSVisualEffectView()
        effect.state = .active
        effect.blendingMode = .behindWindow
        effect.material = .popover
        effect.wantsLayer = true
        effect.layer?.cornerRadius = cornerRadius
        effect.layer?.masksToBounds = true
        return effect
    }
}
