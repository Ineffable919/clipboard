//
//  StackKeys.swift
//  Clipboard
//
//  Created by crown on 2026/12/19
//

import AppKit

@MainActor
enum StackKeys {
    private static let pasteKey = "stack_next"

    static func handle(_ event: NSEvent) -> Bool {
        guard let binding = HotKeyManager.shared.getHotKey(key: "activate_stack"), binding.isEnabled,
            binding.shortcut.keyCode == event.keyCode,
            binding.shortcut.modifiers == event.modifierFlags.intersection([.shift, .control, .option, .command])
        else { return false }
        activate()
        return true
    }

    static func activate(clicked: PasteboardModel? = nil) {
        let manager = WindowManager.shared
        guard manager.isVisible || clicked != nil else {
            Stack.shared.activate()
            return
        }
        let controller = manager.window?.contentViewController
        var items = (controller as? ClipMainViewController)?.selectedModels
            ?? (controller as? ClipFloatingViewController)?.floatingContentView.historyView.selectedModels
            ?? []
        if let clicked, !items.contains(where: { $0 === clicked || ($0.id != nil && $0.id == clicked.id) }) {
            items = [clicked]
        }
        manager.dismiss()
        Stack.shared.add(items)
    }

    static func setActive(_ active: Bool) {
        let manager = HotKeyManager.shared
        guard active else {
            manager.unregisterSystemHotKey(key: pasteKey)
            manager.handlers[pasteKey] = nil
            return
        }
        guard manager.registrationsByKey[pasteKey] == nil else { return }
        let binding = HotKeyInfo(
            key: pasteKey,
            shortcut: KeyboardShortcut(
                modifiersRawValue: NSEvent.ModifierFlags.command.rawValue,
                keyCode: KeyCode.keyV,
                displayKey: "V"
            )
        )
        let handler = { Stack.shared.pasteNext() }
        manager.handlers[pasteKey] = handler
        manager.registerSystemHotKey(info: binding, handler: handler)
    }
}
