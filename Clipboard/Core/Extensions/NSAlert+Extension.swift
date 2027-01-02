//
//  NSAlert+Extension.swift
//  Clipboard
//
//  Created by crown on 2026/5/20
//

import AppKit

extension NSAlert {
    static func appAlert() -> NSAlert {
        let alert = NSAlert()
        alert.icon = NSImage(named: "AppIcon")
        return alert
    }

    /// Shows a warning-style confirm/cancel alert and returns true if the user confirmed
    /// Suppresses window resign-key events while the alert is running
    static func runConfirm(title: String, message: String) -> Bool {
        AppEnvironment.shared.suppressResignKey = true
        defer { AppEnvironment.shared.suppressResignKey = false }
        let alert = appAlert()
        alert.messageText = title
        alert.informativeText = message
        alert.alertStyle = .warning
        alert.addButton(withTitle: String(localized: "commonConfirm"))
        alert.addButton(withTitle: String(localized: "commonCancel"))
        return alert.runModal() == .alertFirstButtonReturn
    }
}
