//
//  AppDelegate.swift
//  clipboard
//
//  Created by crown on 2025/9/11
//

import AppKit

@MainActor
final class AppDelegate: NSObject {
    private var setupTask: Task<Void, Never>?
    private var updateTask: Task<Void, Never>?
    private var monitorToken: Any?
}

extension AppDelegate: NSApplicationDelegate {
    func applicationDidFinishLaunching(_: Notification) {
        updateTask = Task {
            await UpdateManager.shared.probeUpdate()
        }
        StatusBarController.shared.setup {
            UpdateManager.shared.checkForUpdates()
        }
        (AppearanceMode(rawValue: PasteUserDefaults.appearance) ?? .system).apply()
        applyDockIconPolicy()
        syncLaunchAtLoginStatus()

        setupTask = Task {
            await setupClipboard()
        }

        Task.detached(priority: .utility) {
            PasteboardWritingItem.clearDragCache()
        }
    }

    func applicationSupportsSecureRestorableState(_: NSApplication) -> Bool {
        true
    }

    func applicationWillTerminate(_: Notification) {
        setupTask?.cancel()
        updateTask?.cancel()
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
        if let event = NSAppleEventManager.shared().currentAppleEvent,
            let senderPID = event.attributeDescriptor(forKeyword: keySenderPIDAttr)?.int32Value,
            NSRunningApplication(processIdentifier: senderPID)?.bundleIdentifier == "com.apple.dt.Xcode"
        {
            return false
        }
        WindowManager.shared.toggleWindow(frame: NSScreen.main?.frame)
        return true
    }

    private func applyDockIconPolicy() {
        let showDockIcon = PasteUserDefaults.showDockIcon
        NSApp.setActivationPolicy(showDockIcon ? .regular : .accessory)
    }

    private func setupClipboard() async {
        let ready = await PasteDataStore.main.setup()
        guard !Task.isCancelled else { return }
        guard ready else {
            NSApp.terminate(nil)
            return
        }

        PasteBoard.main.startListening()
        initLocalEvent()
        HotKeyManager.shared.initialize()
        WelcomeWindowController.shared.showIfNeeded()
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
            let flags = event.modifierFlags.intersection([.command, .option, .control, .shift])
            guard flags == .command else { return event }

            switch event.charactersIgnoringModifiers?.lowercased() {
            case ",", "，":
                SettingWindowController.shared.toggleWindow(page: .general)
            case "q":
                NSApp.terminate(nil)
            case "t":
                guard !event.isARepeat else { return nil }
                if PasteBoard.main.isPaused {
                    PasteBoard.main.resume()
                } else {
                    PasteBoard.main.pause()
                }
            case "n":
                guard !event.isARepeat else { return nil }
                EditWindowController.shared.openNewWindow()
            default:
                return event
            }
            return nil
        }
    }
}
