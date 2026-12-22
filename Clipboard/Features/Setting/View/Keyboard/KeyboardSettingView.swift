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
                    Divider()
                    HStack {
                        Text(.activateStack)
                        Spacer()
                        ShortcutRecorder("activate_stack")
                    }
                    .padding(.vertical, Const.space4)
                }
                .settingsStyle()

                VStack(spacing: 0) {
                    PreviousTabView()
                    Divider()
                    NextTabView()
                }
                .settingsStyle()

                VStack(spacing: 0) {
                    QuickPasteModifierView()
                    Divider()
                        .padding(.vertical, Const.space8)
                    PlainTextModifierView()
                }
                .padding(.vertical, Const.space8)
                .settingsStyle()

                HStack {
                    Spacer()
                    SystemButton(
                        title: .keyboardResetKeys
                    ) {
                        resetIsPresented = true
                    }
                    .alert(
                        String(
                            localized: .keyboardResetConfirmMessage
                        ),
                        isPresented: $resetIsPresented
                    ) {
                        Button(.keyboardResetButton) {
                            HotKeyManager.shared.resetToDefaults()
                        }
                        Button(.commonCancel, role: .cancel) {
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
            Text(.keyboardLaunchApp)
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
            Text(.keyboardPreviousTab)
            Spacer()
            ShortcutRecorder("previous_tab")
        }
        .padding(.vertical, Const.space4)
    }
}

struct NextTabView: View {
    var body: some View {
        HStack {
            Text(.keyboardNextTab)
            Spacer()
            ShortcutRecorder("next_tab")
        }
        .padding(.vertical, Const.space4)
    }
}

// MARK: - 快速粘贴修饰键视图

struct QuickPasteModifierView: View {
    @AppStorage(PrefKey.quickPasteModifier.rawValue)
    private var selectedModifier = 0

    private let modifiers = [
        (id: 0, symbol: "⌘", name: "Command"),
        (id: 1, symbol: "⌥", name: "Option"),
        (id: 2, symbol: "⌃", name: "Control")
    ]

    var body: some View {
        HStack {
            Text(.keyboardQuick)
            Spacer()
            HStack(spacing: Const.space4) {
                Picker("", selection: $selectedModifier) {
                    ForEach(modifiers, id: \.id) { modifier in
                        Text("\(modifier.symbol) \(modifier.name)")
                            .tag(modifier.id)
                    }
                }
                .pickerStyle(.menu)
                .buttonStyle(.borderless)

                Text(.keyboardQuickSuffix)
                    .foregroundStyle(.primary)
            }
        }
    }
}

// MARK: - 纯文本粘贴修饰键视图

struct PlainTextModifierView: View {
    @AppStorage(PrefKey.plainTextModifier.rawValue)
    private var selectedModifier = 3

    private let modifiers = [
        (id: 0, symbol: "⌘", name: "Command"),
        (id: 1, symbol: "⌥", name: "Option"),
        (id: 2, symbol: "⌃", name: "Control"),
        (id: 3, symbol: "⇧", name: "Shift")
    ]

    var body: some View {
        HStack {
            Text(.keyboardPastePlain)
            Spacer()
            Picker("", selection: $selectedModifier) {
                ForEach(modifiers, id: \.id) { modifier in
                    Text("\(modifier.symbol) \(modifier.name)")
                        .tag(modifier.id)
                }
            }
            .pickerStyle(.menu)
            .buttonStyle(.borderless)
        }
    }
}

#Preview {
    KeyboardSettingView()
        .frame(width: Const.settingWidth - 150, height: Const.settingHeight)
}
