//
//  ClipGlassStyle.swift
//  Clipboard
//
//  Created by crown on 2026/12/23
//

import AppKit

/// 主窗口与设置预览共用的玻璃样式。原始值对应系统变体，不依赖菜单顺序
@available(macOS 26.0, *)
enum ClipGlassStyle: Int, CaseIterable {
    case system = 0
    case moderate = 18
    case enhanced = 16

    static let changed = Notification.Name("clipGlassStyleChanged")

    // 在独立视图上确认系统支持的变体，避免对默认窗口进行试写
    private static let defaultVariant = DefaultGlassVariant(NSGlassEffectView())?.intValue

    static let available: [Self] = {
        #if DIRECT_DISTRIBUTION
        let probe = NSGlassEffectView()
        guard let defaultVariant else { return [.system] }
        return allCases.filter { style in
            style == .system || (SetGlassVariant(probe, style.rawValue) && SetGlassVariant(probe, defaultVariant))
        }
        #else
        return [.system]
        #endif
    }()

    static var current: Self {
        let value = UserDefaults.standard.integer(forKey: PrefKey.clipGlassStyle.rawValue)
        guard value != 0, let style = Self(rawValue: value), available.contains(style) else { return .system }
        return style
    }

    var title: LocalizedStringResource {
        switch self {
        case .system: .glassSystem
        case .moderate: .glassModerate
        case .enhanced: .glassEnhanced
        }
    }

    func apply(to view: NSGlassEffectView) {
        #if DIRECT_DISTRIBUTION
        guard let original = Self.defaultVariant else { return }
        if !SetGlassVariant(view, self == .system ? original : rawValue) {
            view.style = .regular
        }
        #endif
    }
}
