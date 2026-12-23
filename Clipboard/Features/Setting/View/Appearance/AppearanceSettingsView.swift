//
//  AppearanceSettingsView.swift
//  Clipboard
//
//  Created by crown on 2025/12/05
//

import AppKit
import SwiftUI

struct AppearanceSettingsView: View {
    @AppStorage(PrefKey.appearance.rawValue) private var appearanceRaw = AppearanceMode.system.rawValue

    @AppStorage(PrefKey.displayMode.rawValue) private var displayModeRaw: Int = 0
    @AppStorage(PrefKey.windowPosition.rawValue) private var windowPositionRaw: Int = 0

    @AppStorage(PrefKey.showMenuBarIcon.rawValue)
    private var showMenuBarIcon = true

    @AppStorage(PrefKey.showDockIcon.rawValue)
    private var showDockIcon = true

    @State private var dockIconTask: Task<Void, Never>?

    private var displayMode: DisplayMode {
        get { .init(rawValue: displayModeRaw) ?? .drawer }
        nonmutating set { displayModeRaw = newValue.rawValue }
    }

    private var windowPosition: WindowPositionMode {
        get { .init(rawValue: windowPositionRaw) ?? .center }
        nonmutating set { windowPositionRaw = newValue.rawValue }
    }

    var body: some View {
        ScrollView(.vertical) {
            VStack(alignment: .leading, spacing: Const.space16) {
                VStack(spacing: Const.space4) {
                    AppearanceOptionsRow.theme(selection: $appearanceRaw)
                        .frame(height: 92)

                    Divider()
                    LanguageSettingsRow()
                }
                .settingsStyle()

                if #available(macOS 26.0, *) {
                    VStack(spacing: Const.space4) {
                        DisplayModeRow(displayMode: Binding(
                            get: { displayMode },
                            set: { displayMode = $0 }
                        ))

                        if displayMode == .floating {
                            Divider()
                            positionRow
                        }

                        #if DIRECT_DISTRIBUTION
                        if ClipGlassStyle.available.count > 1 {
                            Divider()
                            AppearanceOptionsRow.glass()
                                .frame(height: 92)
                        }
                        #endif
                    }
                    .settingsStyle()
                } else if displayMode == .floating {
                    positionRow.settingsStyle()
                }

                VStack(spacing: Const.space4) {
                    SettingToggleRow(
                        title: .generalMenuBarIcon,
                        isOn: $showMenuBarIcon
                    )
                    .onChange(of: showMenuBarIcon) { _, newValue in
                        NotificationCenter.default.post(
                            name: .menuBarIconVisibilityChanged,
                            object: newValue
                        )
                    }

                    Divider()

                    SettingToggleRow(
                        title: .generalDockIcon,
                        isOn: $showDockIcon
                    )
                    .onChange(of: showDockIcon) { _, newValue in
                        scheduleDockIconUpdate(visible: newValue)
                    }
                }
                .settingsStyle()
            }
            .padding([.horizontal, .bottom], Const.space20)
        }
        .scrollIndicators(.automatic)
        .onChange(of: appearanceRaw, initial: true) { _, value in
            applyAppearance(AppearanceMode(rawValue: value) ?? .system)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var positionRow: some View {
        WindowPositionRow(windowPosition: Binding(
            get: { windowPosition },
            set: { windowPosition = $0 }
        ))
    }

    private func applyAppearance(_ mode: AppearanceMode) {
        Task { @MainActor in
            let targetAppearance: NSAppearance? =
                switch mode {
                case .system:
                    nil
                case .light:
                    NSAppearance(named: .aqua)
                case .dark:
                    NSAppearance(named: .darkAqua)
                }

            if NSApp.appearance != targetAppearance {
                NSApp.appearance = targetAppearance
            }
        }
    }

    // MARK: - Dock 图标显隐

    private func scheduleDockIconUpdate(visible: Bool) {
        dockIconTask?.cancel()
        dockIconTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(350))
            guard !Task.isCancelled else { return }

            let target: NSApplication.ActivationPolicy =
                visible ? .regular : .accessory
            guard NSApp.activationPolicy() != target else { return }

            NSApp.setActivationPolicy(target)
            if visible {
                NSApp.activate()
            }
        }
    }
}

// MARK: - 语言

private struct LanguageSettingsRow: View {
    @AppStorage(PrefKey.appLanguage.rawValue) private var languageRaw: String =
        AppLanguage.system.rawValue
    @State private var pendingLanguage: AppLanguage?

    private var selectedLanguage: AppLanguage {
        AppLanguage(rawValue: languageRaw) ?? .system
    }

    var body: some View {
        SettingRow(title: Text(.language), verticalPadding: Const.space8) {
            SettingMenu(
                label: .language,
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
            Text(.languageRestartConfirmTitle),
            isPresented: Binding(
                get: { pendingLanguage != nil },
                set: {
                    if !$0 {
                        pendingLanguage = nil
                    }
                }
            )
        ) {
            Button(.commonCancel, role: .cancel) {
                pendingLanguage = nil
            }
            Button(.commonConfirm) {
                guard let lang = pendingLanguage else { return }
                languageRaw = lang.rawValue
                _ = lang.apply()
                NSApplication.shared.relaunch()
            }
        } message: {
            Text(.languageRestartConfirmMessage)
        }
    }
}

// MARK: - 显示模式行

@available(macOS 26.0, *)
private struct DisplayModeRow: View {
    @Binding var displayMode: DisplayMode

    var body: some View {
        SettingRow(title: Text(.appearanceDisplayLabel), verticalPadding: Const.space8) {
            DisplayModePicker(selection: $displayMode)
                .accessibilityLabel(Text(.appearanceDisplayLabel))
                .fixedSize()
        }
    }
}

// MARK: - 窗口位置行

struct WindowPositionRow: View {
    @Binding var windowPosition: WindowPositionMode

    var body: some View {
        SettingRow(title: Text(.appearancePositionLabel), verticalPadding: Const.space8) {
            SettingMenu(
                label: .appearancePositionLabel,
                options: WindowPositionMode.allCases,
                title: \.title,
                selection: $windowPosition
            )
            .fixedSize()
        }
    }
}

#Preview {
    AppearanceSettingsView()
        .frame(width: Const.settingWidth - 150, height: Const.settingHeight)
}
