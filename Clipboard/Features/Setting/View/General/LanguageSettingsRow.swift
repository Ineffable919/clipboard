//
//  LanguageSettingsRow.swift
//  Clipboard
//
//  Created by crown on 2026/12/24
//

import AppKit
import SwiftUI

/// 切换 App 语言，确认后重启生效
struct LanguageSettingsRow: View {
    @AppStorage(PrefKey.appLanguage.rawValue) private var languageRaw: String =
        AppLanguage.system.rawValue
    @State private var pendingLanguage: AppLanguage?

    private var selectedLanguage: AppLanguage {
        AppLanguage(rawValue: languageRaw) ?? .system
    }

    var body: some View {
        SettingRow(title: Text("language"), verticalPadding: Const.space8) {
            SettingMenu(
                label: "language",
                options: AppLanguage.allCases,
                title: \.title,
                selection: Binding(
                    get: { selectedLanguage },
                    set: { newValue in
                        guard newValue != selectedLanguage else { return }
                        pendingLanguage = newValue
                    }
                )
            )
            .fixedSize()
        }
        .alert(
            Text("languageRestartConfirmTitle"),
            isPresented: Binding(
                get: { pendingLanguage != nil },
                set: {
                    if !$0 {
                        pendingLanguage = nil
                    }
                }
            )
        ) {
            Button(String(localized: "commonCancel"), role: .cancel) {
                pendingLanguage = nil
            }
            Button(String(localized: "commonConfirm")) {
                guard let lang = pendingLanguage else { return }
                languageRaw = lang.rawValue
                _ = lang.apply()
                NSApplication.shared.relaunch()
            }
        } message: {
            Text("languageRestartConfirmMessage")
        }
    }
}
