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

    private func requestAccessibilityPermission(
        items: [PasteboardModel],
        isAttribute: Bool = true,
        showTip: Bool = false
    ) {
        requestAccessibilityPermission {
            pasteBoard.pasteMultipleData(items, isAttribute: isAttribute, showTip: showTip, copy: true)
        }
    }

    func requestAccessibilityPermission(onCopy: () -> Void) {
        let permissionText = DirectPastePermissionText.current
        let alert = NSAlert.appAlert()
        alert.messageText = String(localized: permissionText.alertTitle)
        alert.informativeText = String(localized: permissionText.alertMessage)
        alert.alertStyle = .informational
        alert.addButton(withTitle: String(localized: "openSettings"))
        alert.addButton(withTitle: String(localized: "copyLater"))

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
            onCopy()
        default:
            break
        }
    }
}
