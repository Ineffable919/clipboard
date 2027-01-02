//
//  ClipGlassStyle.swift
//  Clipboard
//
//  Created by crown on 2026/12/23
//

import AppKit

/// 保留旧版 0…3 的存储范围，让原来的四档直接对应连续滑轨上的位置。
struct ClipGlassStyle: Equatable {
    static let changed = Notification.Name("clipGlassStyleChanged")
    static let maximum = 3.0

    let value: Double

    static var current: Self {
        let value = UserDefaults.standard.double(forKey: PrefKey.clipGlassStyle.rawValue)
        return Self(value: min(maximum, max(0, value)))
    }

    var opacity: CGFloat { value * 0.25 }

    var title: String {
        (value / Self.maximum).formatted(.percent.precision(.fractionLength(0)))
    }
}
