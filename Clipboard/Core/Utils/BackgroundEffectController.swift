//
//  BackgroundEffectController.swift
//  Clipboard
//
//  Created by crown on 2026/5/8
//
//  主窗口材质切换时复用已有的内容视图
//

import AppKit
import Combine
import SnapKit

@MainActor
final class BackgroundEffectController {
    private var effectView: NSView
    let contentContainer = NSView()

    private let cornerRadius: CGFloat
    private let innerPadding: CGFloat
    private var materialSubscription: AnyCancellable?
    private weak var tintView: GlassTintView?

    init(cornerRadius: CGFloat, innerPadding: CGFloat = 0) {
        self.cornerRadius = cornerRadius
        self.innerPadding = innerPadding
        let standard = UserDefaults.standard.useStandardMaterial
        effectView = Self.makeEffect(cornerRadius: cornerRadius, standard: standard)
        contentContainer.wantsLayer = true
        if #available(macOS 26.0, *) {
            contentContainer.layer?.cornerRadius = cornerRadius
            materialSubscription = UserDefaults.standard.publisher(for: \.useStandardMaterial)
                .removeDuplicates()
                .receive(on: RunLoop.main)
                .sink { [weak self] standard in
                    self?.changeMaterial(standard: standard)
                }
        }
        contentContainer.layer?.masksToBounds = true
    }

    func install(in host: NSView) {
        host.addSubview(effectView, positioned: .below, relativeTo: nil)
        effectView.snp.makeConstraints { make in
            make.leading.equalTo(innerPadding)
            make.trailing.equalTo(-innerPadding)
            make.top.equalToSuperview()
            make.bottom.equalTo(-innerPadding)
        }
        if #available(macOS 26.0, *), let glass = effectView as? NSGlassEffectView {
            glass.contentView = contentContainer
            let tint = GlassTintView()
            tintView = tint
            contentContainer.addSubview(tint, positioned: .below, relativeTo: nil)
            tint.snp.makeConstraints { $0.edges.equalToSuperview() }
        } else {
            effectView.addSubview(contentContainer)
            contentContainer.snp.makeConstraints { $0.edges.equalToSuperview() }
        }
    }

    @available(macOS 26.0, *)
    private func changeMaterial(standard: Bool) {
        guard standard != (effectView is NSVisualEffectView), let host = effectView.superview else { return }
        if let glass = effectView as? NSGlassEffectView {
            glass.contentView = nil
            tintView?.removeFromSuperview()
        } else {
            contentContainer.snp.removeConstraints()
            contentContainer.removeFromSuperview()
        }
        effectView.removeFromSuperview()
        effectView = Self.makeEffect(cornerRadius: cornerRadius, standard: standard)
        install(in: host)
        host.layoutSubtreeIfNeeded()
    }

    private static func makeEffect(cornerRadius: CGFloat, standard: Bool) -> NSView {
        if #available(macOS 26.0, *), !standard {
            let glass = NSGlassEffectView()
            glass.cornerRadius = cornerRadius
            return glass
        }

        let visualEffect = NSVisualEffectView()
        visualEffect.wantsLayer = true
        visualEffect.state = .active
        visualEffect.blendingMode = .behindWindow
        visualEffect.material = .popover
        if #available(macOS 26.0, *) {
            visualEffect.layer?.cornerRadius = cornerRadius
            visualEffect.layer?.masksToBounds = true
        }
        return visualEffect
    }
}
