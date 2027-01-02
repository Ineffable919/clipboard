//
//  ClipGlassStyle.swift
//  Clipboard
//
//  Created by crown on 2026/12/23
//

import AppKit

/// 主窗口与设置预览共用的玻璃背景档位：在系统玻璃之上叠加窗口底色，档位越高越不透明
enum ClipGlassStyle: Int, CaseIterable {
    case system
    case light
    case moderate
    case enhanced

    static let changed = Notification.Name("clipGlassStyleChanged")

    static var current: Self {
        let value = UserDefaults.standard.integer(forKey: PrefKey.clipGlassStyle.rawValue)
        return Self(rawValue: value) ?? .system
    }

    var title: LocalizedStringResource {
        switch self {
        case .system: "glassSystem"
        case .light: "glassLight"
        case .moderate: "glassModerate"
        case .enhanced: "glassEnhanced"
        }
    }

    var opacity: CGFloat {
        switch self {
        case .system: 0
        case .light: 0.25
        case .moderate: 0.5
        case .enhanced: 0.75
        }
    }
}
