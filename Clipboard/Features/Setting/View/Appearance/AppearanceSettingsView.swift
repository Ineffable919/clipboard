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
            VStack(alignment: .leading, spacing: Const.space20) {
                section(.appearanceThemeSection) {
                    AppearanceOptionsRow.theme(selection: $appearanceRaw)
                    #if DIRECT_DISTRIBUTION
                    if #available(macOS 26.0, *) {
                        if ClipGlassStyle.available.count > 1 {
                            Divider()
                            GlassStyleRow(displayMode: displayMode)
                        }
                    }
                    #endif
                }

                windowSection

                section(.appearanceIconSection) {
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
            }
            .padding([.horizontal, .bottom], Const.space20)
            .animation(.default, value: displayModeRaw)
        }
        .scrollIndicators(.automatic)
        .onChange(of: appearanceRaw, initial: true) { _, value in
            applyAppearance(AppearanceMode(rawValue: value) ?? .system)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    @ViewBuilder
    private var windowSection: some View {
        if #available(macOS 26.0, *) {
            section(.appearanceWindowSection) {
                DisplayModeRow(displayMode: Binding(
                    get: { displayMode },
                    set: { displayMode = $0 }
                ))

                if displayMode == .floating {
                    Divider()
                    positionRow
                }
            }
        } else if displayMode == .floating {
            section(.appearanceWindowSection) {
                positionRow
            }
        }
    }

    /// 带分区标题的设置卡片，与通用页分区样式一致
    private func section(
        _ title: LocalizedStringResource,
        @ViewBuilder content: () -> some View
    ) -> some View {
        VStack(alignment: .leading, spacing: Const.space12) {
            Text(title)
                .font(.settingSection)
                .fontWeight(.semibold)
                .padding(.leading, Const.space10)

            VStack(spacing: Const.space4) {
                content()
            }
            .settingsStyle()
        }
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
