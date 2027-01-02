//
//  PasteTargetModeRow.swift
//  Clipboard
//
//  Created by crown on 2026/3/21
//

import SwiftUI

/// 粘贴目标模式（单选）
enum PasteTargetMode: Int, CaseIterable {
    case toApp = 0
    case toClipboard = 1

    var title: LocalizedStringResource {
        switch self {
        case .toApp: "pasteTargetToApp"
        case .toClipboard: "pasteTargetToClipboard"
        }
    }

    var description: LocalizedStringResource {
        switch self {
        case .toApp: "pasteTargetToAppDesc"
        case .toClipboard: "pasteTargetToClipboardDesc"
        }
    }
}

// MARK: - 粘贴目标模式行（单选）

struct PasteTargetModeRow: View {
    let mode: PasteTargetMode
    let isSelected: Bool
    let onSelect: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: Const.space12) {
            Image(systemName: isSelected ? "record.circle.fill" : "circle.fill")
                .foregroundStyle(isSelected ? Color.accentColor : Color.primary.opacity(0.08))
                .font(.system(size: Const.space16))
                .onTapGesture {
                    onSelect()
                }

            VStack(alignment: .leading, spacing: Const.space4) {
                Text(mode.title)
                Text(mode.description)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer()
        }
        .padding(.vertical, Const.space4)
        .contentShape(Rectangle())
        .onTapGesture {
            onSelect()
        }
    }
}
