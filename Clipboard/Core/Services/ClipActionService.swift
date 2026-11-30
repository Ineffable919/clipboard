//
//  ClipActionService.swift
//  Clipboard
//
//  Created by crown on 2025/12/9
//

import AppKit
import Foundation

@MainActor
final class ClipActionService {
    static let shared = ClipActionService()

    private let pasteBoard = PasteBoard.main
    private let userDefaults = PasteUserDefaults.self
    private let dataStore = PasteDataStore.main

    private init() {}

    func paste(
        _ item: PasteboardModel,
        isAttribute: Bool = true,
        checkPermissions: Bool = false,
        showTip: Bool = false
    ) {
        guard userDefaults.pasteDirect, checkPermissions else {
            pasteBoard.pasteMultipleData(
                [item],
                isAttribute: isAttribute,
                showTip: showTip
            )
            WindowManager.shared.toggleWindow()
            return
        }
        let hasPermission = AXIsProcessTrusted()

        if !hasPermission {
            log.debug(
                "Accessibility permission not granted, cannot send keyboard events"
            )
            WindowManager.shared.toggleWindow {
                Task { @MainActor in
                    self.requestAccessibilityPermission(
                        items: [item],
                        isAttribute: isAttribute,
                        showTip: true
                    )
                }
            }
            return
        }
        pasteBoard.pasteMultipleData(
            [item],
            isAttribute: isAttribute
        )
        WindowManager.shared.toggleWindow {
            KeyboardShortcuts.postCmdVEvent()
        }
    }

    func copy(
        _ item: PasteboardModel,
        isAttribute: Bool = true,
        showTip: Bool = false
    ) {
        pasteBoard.pasteMultipleData(
            [item],
            isAttribute: isAttribute,
            showTip: showTip,
            copy: true
        )
        WindowManager.shared.toggleWindow()
    }

    func copyMultiple(_ items: [PasteboardModel], isAttribute: Bool = true) {
        pasteBoard.pasteMultipleData(
            items,
            isAttribute: isAttribute,
            showTip: true,
            copy: true
        )
    }

    func pasteMultiple(
        _ items: [PasteboardModel],
        isAttribute: Bool = true,
        checkPermissions: Bool = false,
        showTip: Bool = false
    ) {
        guard !items.isEmpty else { return }

        if items.count == 1 {
            paste(
                items[0],
                isAttribute: isAttribute,
                checkPermissions: checkPermissions,
                showTip: showTip
            )
            return
        }

        guard userDefaults.pasteDirect, checkPermissions else {
            pasteBoard.pasteMultipleData(items, isAttribute: isAttribute)
            WindowManager.shared.toggleWindow()
            return
        }

        let hasPermission = AXIsProcessTrusted()
        guard hasPermission else {
            log.debug(
                "Accessibility permission not granted, cannot send keyboard events"
            )
            WindowManager.shared.toggleWindow {
                Task { @MainActor in
                    self.requestAccessibilityPermission(
                        items: items,
                        isAttribute: isAttribute,
                        showTip: true
                    )
                }
            }
            return
        }

        pasteBoard.pasteMultipleData(items, isAttribute: isAttribute)
        WindowManager.shared.toggleWindow {
            KeyboardShortcuts.postCmdVEvent()
        }
    }

    func handleDragDelivered(
        _ items: [PasteboardModel],
        operation: NSDragOperation
    ) {
        guard !items.isEmpty, isExternalDrop(operation) else { return }

        for item in items {
            item.updateDate()
            if let itemId = item.id {
                dataStore.updateDbItem(id: itemId, item: item)
            }
        }
        dataStore.moveItemsToFirst(items)
        SoundManager.shared.play(.paste)
    }

    private func isExternalDrop(_ operation: NSDragOperation) -> Bool {
        // 外部拖出仅允许 .copy；再用面板可见范围与落点最顶层窗口归属排除应用内投放（如 ChipButton、搜索框）
        guard operation == .copy else { return false }
        let point = NSEvent.mouseLocation
        let panels: [NSWindowController] = [
            ClipMainWindowController.shared,
            ClipFloatingWindowController.shared
        ]
        if panels.contains(where: {
            $0.isWindowLoaded
                && $0.window?.isVisible == true
                && $0.window?.frame.contains(point) == true
        }) {
            return false
        }
        let windowNumber = NSWindow.windowNumber(
            at: point,
            belowWindowWithWindowNumber: 0
        )
        return NSApp.window(withWindowNumber: windowNumber) == nil
    }

    private func requestAccessibilityPermission(
        items: [PasteboardModel],
        isAttribute: Bool = true,
        showTip: Bool = false
    ) {
        let permissionText = DirectPastePermissionText.current
        let alert = NSAlert.appAlert()
        alert.messageText = String(localized: permissionText.alertTitle)
        alert.informativeText = String(localized: permissionText.alertMessage)
        alert.alertStyle = .informational
        alert.addButton(withTitle: String(localized: .openSettings))
        alert.addButton(withTitle: String(localized: .copyLater))

        let response = alert.runModal()

        switch response {
        case .alertFirstButtonReturn:
            if let url = URL(
                string:
                    "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"
            ) {
                NSWorkspace.shared.open(url)
            }
        case .alertSecondButtonReturn:
            pasteBoard.pasteMultipleData(
                items,
                isAttribute: isAttribute,
                showTip: showTip
            )
        default:
            break
        }
    }
}
