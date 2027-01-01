//
//  AppDelegate.swift
//  clipboard
//
//  Created by crown on 2025/9/11
//

import AppKit
import Combine
import QuartzCore
import Sparkle

@MainActor
class AppDelegate: NSObject {
    static var shared: AppDelegate?

    /// Sparkle
    lazy var updaterController: SPUStandardUpdaterController = .init(
        startingUpdater: true,
        updaterDelegate: self,
        userDriverDelegate: self
    )

    private var monitorToken: Any?
}

extension AppDelegate: NSApplicationDelegate {
    func applicationDidFinishLaunching(_: Notification) {
        Self.shared = self

        _ = updaterController
        probeUpdate()

        setupStatusBar()

        applyAppearanceSettings()

        applyDockIconPolicy()

        Task {
            await initClipboardAsync()
        }

        Task.detached(priority: .utility) {
            PasteboardWritingItem.clearDragCache()
        }
    }

    func applicationSupportsSecureRestorableState(_: NSApplication) -> Bool {
        true
    }

    func applicationWillTerminate(_: Notification) {
        if let token = monitorToken {
            NSEvent.removeMonitor(token)
            monitorToken = nil
        }
        StatusBarController.shared.cleanup()
        AppIconCache.shared.clearCache()
        HotKeyManager.shared.clear()
        MCPServer.shared.stop()
    }

    func applicationShouldHandleReopen(_: NSApplication, hasVisibleWindows _: Bool) -> Bool {
        WindowManager.shared.toggleWindow(frame: NSScreen.main?.frame)
        return true
    }

    private func probeUpdate() {
        let updater = updaterController.updater
        guard updater.automaticallyChecksForUpdates else { return }
        Task {
            // Probe is ignored while Sparkle is still scheduling at launch
            try? await Task.sleep(for: .seconds(5))
            guard !updater.sessionInProgress else { return }
            updater.checkForUpdateInformation()
        }
    }

    private func applyDockIconPolicy() {
        let showDockIcon = PasteUserDefaults.showDockIcon
        NSApp.setActivationPolicy(showDockIcon ? .regular : .accessory)
    }

    private func applyAppearanceSettings() {
        let appearanceMode =
            AppearanceMode(
                rawValue: PasteUserDefaults.appearance
            ) ?? .system

        switch appearanceMode {
        case .system:
            NSApp.appearance = nil
        case .light:
            NSApp.appearance = NSAppearance(named: .aqua)
        case .dark:
            NSApp.appearance = NSAppearance(named: .darkAqua)
        }
    }

    private func setupStatusBar() {
        StatusBarController.shared.setup(
            onCheckUpdateClick: { [weak self] in
                self?.updaterController.checkForUpdates(nil)
            }
        )
    }
}

extension AppDelegate {
    private func initClipboardAsync() async {
        guard await PasteDataStore.main.setup() else { return }

        PasteBoard.main.startListening()

        initLocalEvent()

        HotKeyManager.shared.initialize()

        WelcomeWindowController.shared.showIfNeeded()

        syncLaunchAtLoginStatus()

        MCPServer.shared.sync()
    }

    private func syncLaunchAtLoginStatus() {
        let userDefaultsValue = PasteUserDefaults.onStart
        let actualValue = LaunchAtLoginHelper.shared.isEnabled
        if userDefaultsValue != actualValue {
            LaunchAtLoginHelper.shared.setEnabled(userDefaultsValue)
        }
    }
}

extension AppDelegate {
    private func initLocalEvent() {
        monitorToken = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            if event.modifierFlags.contains(.command) {
                let modifiers = event.charactersIgnoringModifiers
                if modifiers == "," || modifiers == "，" {
                    SettingWindowController.shared.toggleWindow(page: .general)
                    return nil
                }
                if modifiers == "q" || modifiers == "Q" {
                    NSApplication.shared.terminate(nil)
                    return nil
                }
                if modifiers == "t" || modifiers == "T",
                    event.modifierFlags.intersection([.command, .option, .control, .shift]) == .command
                {
                    if PasteBoard.main.isPaused {
                        PasteBoard.main.resume()
                    } else {
                        PasteBoard.main.pause()
                    }
                    return nil
                }
                if modifiers == "n" || modifiers == "N",
                    event.modifierFlags.intersection([.command, .option, .control, .shift]) == .command
                {
                    EditWindowController.shared.openNewWindow()
                    return nil
                }
            }
            return event
        }
    }
}

// MARK: - SPUUpdaterDelegate

extension AppDelegate: SPUUpdaterDelegate, @preconcurrency SPUStandardUserDriverDelegate {
    nonisolated func updater(_: SPUUpdater, didFindValidUpdate item: SUAppcastItem) {
        let version = item.displayVersionString
        let build = item.versionString
        Task { @MainActor in
            UpdateManager.shared.setUpdateAvailable(version: version, build: build)
        }
    }

    nonisolated func updaterDidNotFindUpdate(_: SPUUpdater) {
        Task { @MainActor in
            UpdateManager.shared.clearUpdate()
        }
    }

    nonisolated func updater(
        _: SPUUpdater,
        userDidMake choice: SPUUserUpdateChoice,
        forUpdate _: SUAppcastItem,
        state _: SPUUserUpdateState
    ) {
        if choice == .skip {
            Task { @MainActor in
                UpdateManager.shared.clearUpdate()
            }
        }
    }

    var supportsGentleScheduledUpdateReminders: Bool {
        true
    }

    func standardUserDriverShouldHandleShowingScheduledUpdate(
        _: SUAppcastItem,
        andInImmediateFocus immediateFocus: Bool
    ) -> Bool {
        immediateFocus
    }

    func standardUserDriverWillHandleShowingUpdate(
        _ willHandle: Bool,
        forUpdate update: SUAppcastItem,
        state _: SPUUserUpdateState
    ) {
        guard !willHandle else { return }
        UpdateManager.shared.setUpdateAvailable(
            version: update.displayVersionString, build: update.versionString
        )
    }

    func standardUserDriverDidReceiveUserAttention(forUpdate _: SUAppcastItem) {
        updaterController.checkForUpdates(nil)
    }
}

// MARK: - Notification.Name

extension Notification.Name {
    static let menuBarIconVisibilityChanged = Notification.Name(
        "menuBarIconVisibilityChanged"
    )
}
