//
//  PrefKey.swift
//  Clipboard
//
//  Created by crown on 2025/9/16
//

import AppKit
import Foundation
import SwiftUI

enum PrefKey: String, CaseIterable {
    /// 开机自启
    case onStart
    /// 直接粘贴
    case pasteDirect
    /// 粘贴为纯文本
    case pasteOnlyText
    /// 音效开关
    case soundEnabled
    /// 历史容量时间
    case historyTime
    /// 本地APP颜色表
    case appColorData
    /// 上次清理时间
    case lastClearDate
    /// 忽略的应用程序信息
    case ignoredApps
    /// 用户自定义分类
    case userCategoryChip
    /// 删除确认
    case delConfirm
    /// 屏幕共享期间显示
    case showDuringScreenShare
    /// 生成链接预览
    case enableLinkPreview
    /// 忽略机密内容
    case ignoreSensitiveContent
    /// 忽略瞬时内容
    case ignoreEphemeralContent
    /// 快速粘贴修饰键
    case quickPasteModifier
    /// 纯文本粘贴修饰键
    case plainTextModifier
    /// 外观设置
    case appearance
    case clipGlassStyle
    /// 快捷键
    case globalHotKeys
    /// 粘贴时去掉末尾换行符
    case removeTailingNewline
    /// 显示模式（抽屉式/窗口式）
    case displayMode
    /// 浮窗卡片显示模式（标准/简洁）
    case floatMode
    /// 窗口位置模式（中心/鼠标/上次位置）
    case windowPosition
    /// 上次窗口位置和大小
    case lastWindowFrame
    /// 显示状态栏图标
    case showMenuBarIcon
    /// 显示 Dock 图标
    case showDockIcon
    /// 应用语言
    case appLanguage
    /// 已完成首次启动欢迎页
    case welcomeDone
    /// MCP 本地服务端口
    case mcpPort
}

/// 应用语言
enum AppLanguage: String, CaseIterable, Identifiable {
    case system
    case zhHans = "zh-Hans"
    case english = "en"

    var id: String {
        rawValue
    }

    var title: LocalizedStringResource {
        switch self {
        case .system: "appearanceModeSystem"
        case .zhHans: "languageOptionChinese"
        case .english: "languageOptionEnglish"
        }
    }

    func apply() -> Bool {
        if self == .system {
            UserDefaults.standard.removeObject(forKey: "AppleLanguages")
        } else {
            UserDefaults.standard.set([rawValue], forKey: "AppleLanguages")
        }
        UserDefaults.standard.synchronize()
        return true
    }
}

enum AppearanceMode: Int, CaseIterable {
    case system = 0
    case light = 1
    case dark = 2

    @MainActor
    func apply() {
        let appearance: NSAppearance? =
            switch self {
            case .system: nil
            case .light: NSAppearance(named: .aqua)
            case .dark: NSAppearance(named: .darkAqua)
            }
        if NSApp.appearance != appearance {
            NSApp.appearance = appearance
        }
    }

    var title: LocalizedStringResource {
        switch self {
        case .system: "appearanceModeSystem"
        case .light: "appearanceModeLight"
        case .dark: "appearanceModeDark"
        }
    }
}

/// 历史时间单位
enum HistoryTimeUnit: Equatable {
    case days(Int)  // 1-6 天
    case weeks(Int)  // 1-3 周
    case months(Int)  // 1-11 月
    case year  // 1 年
    case forever  // 永久

    var rawValue: Int {
        switch self {
        case .days(let count):
            count  // 1-6
        case .weeks(let count):
            6 + count  // 7-9
        case .months(let count):
            9 + count  // 10-20
        case .year:
            21
        case .forever:
            22
        }
    }

    init(rawValue: Int) {
        switch rawValue {
        case 1...6:
            self = .days(rawValue)
        case 7...9:
            self = .weeks(rawValue - 6)
        case 10...20:
            self = .months(rawValue - 9)
        case 21:
            self = .year
        default:
            self = .forever
        }
    }

    /// 与历史清理共用日历计算，永久保留不产生截止时间
    func cutoffTimestamp(at date: Date = .now, calendar: Calendar = .current) -> Int64? {
        let components: DateComponents
        switch self {
        case .days(let count):
            components = DateComponents(day: -count)
        case .weeks(let count):
            components = DateComponents(day: -count * 7)
        case .months(let count):
            components = DateComponents(month: -count)
        case .year:
            components = DateComponents(year: -1)
        case .forever:
            return nil
        }
        return calendar.date(byAdding: components, to: date).map { Int64($0.timeIntervalSince1970) }
    }

    var displayText: LocalizedStringResource {
        switch self {
        case .days(let count):
            LocalizedStringResource("historyDays", defaultValue: "\(count)天")
        case .weeks(let count):
            LocalizedStringResource("historyWeeks", defaultValue: "\(count)周")
        case .months(let count):
            LocalizedStringResource("historyMonths", defaultValue: "\(count)个月")
        case .year:
            "historyYear"
        case .forever:
            "historyForever"
        }
    }
}

/// 显示模式
enum DisplayMode: Int, CaseIterable {
    case drawer = 0
    case floating = 1

    var title: LocalizedStringResource {
        switch self {
        case .drawer: "appearanceDisplayDrawer"
        case .floating: "appearanceDisplayWindow"
        }
    }
}

/// 窗口位置模式
enum WindowPositionMode: Int, CaseIterable {
    case center = 0
    case mouse = 1
    case lastPosition = 2

    var title: LocalizedStringResource {
        switch self {
        case .center: "appearancePositionCenter"
        case .mouse: "appearancePositionMouse"
        case .lastPosition: "appearancePositionLast"
        }
    }
}
