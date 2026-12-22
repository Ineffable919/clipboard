//
//  SettingRow.swift
//  Clipboard
//
//  Created by crown on 2026/12/22
//

import SwiftUI

// MARK: - 设置字体

/// 设置窗口统一字体,调整这里即可全局生效。
extension Font {
    /// 行标题
    static let settingTitle = Font.body
    /// 行描述
    static let settingSubtitle = Font.callout
    /// 分区标题
    static let settingSection = Font.headline
}

// MARK: - 通用设置行

/// 左侧标题(可带描述),右侧自定义控件。
struct SettingRow<Trailing: View>: View {
    let title: Text
    var subtitle: Text?
    var verticalPadding: CGFloat = Const.space12
    @ViewBuilder let trailing: Trailing

    var body: some View {
        HStack(alignment: .center, spacing: Const.space12) {
            VStack(alignment: .leading, spacing: Const.space4) {
                title
                    .font(.settingTitle)
                if let subtitle {
                    subtitle
                        .font(.settingSubtitle)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer()
            trailing
        }
        .padding(.vertical, verticalPadding)
    }
}
