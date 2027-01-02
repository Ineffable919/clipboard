//
//  KeyboardSettingView.swift
//  Clipboard
//
//  Created by crown on 2025/10/28
//

import SwiftUI

// MARK: - 键盘设置视图

struct KeyboardSettingView: View {
    @State private var resetIsPresented = false

    var body: some View {
        ScrollView(.vertical) {
            VStack(spacing: 20) {
                VStack(spacing: 0) {
                    StartupShortcutsView()
                    SettingDivider()
                    HStack {
                        Text("activateStack")
                        Spacer()
                        ShortcutRecorder("activate_stack")
                    }
                    .padding(.vertical, Const.space4)
                }
                .settingsStyle()

                VStack(spacing: 0) {
                    PreviousTabView()
                    SettingDivider()
                    NextTabView()
                }
                .settingsStyle()

                VStack(spacing: 0) {
                    QuickPasteModifierView()
                    SettingDivider()
                        .padding(.vertical, Const.space8)
                    PlainTextModifierView()
                }
                .padding(.vertical, Const.space8)
                .settingsStyle()

                HStack {
                    Spacer()
                    SystemButton(
                        title: "keyboardResetKeys"
                    ) {
                        resetIsPresented = true
                    }
                    .alert(
                        String(
                            localized: "keyboardResetConfirmMessage"
                        ),
                        isPresented: $resetIsPresented
                    ) {
                        Button(String(localized: "keyboardResetButton")) {
                            HotKeyManager.shared.resetToDefaults()
                        }
                        Button(String(localized: "commonCancel"), role: .cancel) {
                            resetIsPresented = false
                        }
                    }
                }
            }
            .padding([.horizontal, .bottom], Const.space20)
        }
        .scrollIndicators(.hidden)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct StartupShortcutsView: View {
    var body: some View {
        HStack {
            Text("keyboardLaunchApp")
            Spacer()
            ShortcutRecorder("app_launch") {
                WindowManager.shared.toggleWindow()
            }
        }
        .padding(.vertical, Const.space4)
    }
}

struct PreviousTabView: View {
    var body: some View {
        HStack {
            Text("keyboardPreviousTab")
            Spacer()
            ShortcutRecorder("previous_tab")
        }
        .padding(.vertical, Const.space4)
    }
}

struct NextTabView: View {
    var body: some View {
        HStack {
            Text("keyboardNextTab")
            Spacer()
            ShortcutRecorder("next_tab")
        }
        .padding(.vertical, Const.space4)
    }
}

// 顺序与偏好设置中保存的修饰键编号一致。
private let modifierTitles: [LocalizedStringResource] = [
    "keyboardModifierCommand", "keyboardModifierOption", "keyboardModifierControl", "keyboardModifierShift"
]

// MARK: - 快速粘贴修饰键视图

struct QuickPasteModifierView: View {
    @AppStorage(PrefKey.quickPasteModifier.rawValue)
    private var selectedModifier = 0

    var body: some View {
        HStack {
            Text("keyboardQuick")
            Spacer()
            SettingMenu(
                label: "keyboardQuick",
                options: Array(0..<3),
                title: { modifierTitles[$0] },
                suffix: "keyboardQuickSuffix",
                selection: $selectedModifier
            )
            .fixedSize()
        }
    }
}

// MARK: - 纯文本粘贴修饰键视图

struct PlainTextModifierView: View {
    @AppStorage(PrefKey.plainTextModifier.rawValue)
    private var selectedModifier = 3

    var body: some View {
        HStack {
            Text("keyboardPastePlain")
            Spacer()
            SettingMenu(
                label: "keyboardPastePlain",
                options: Array(0..<4),
                title: { modifierTitles[$0] },
                selection: $selectedModifier
            )
            .fixedSize()
        }
    }
}

#Preview {
    KeyboardSettingView()
        .frame(width: Const.settingWidth - 150, height: Const.settingHeight)
}
