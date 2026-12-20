//
//  KeyboardShortcuts.swift
//  Clip
//
//  Created by crown on 2025/09/12
//

import AppKit
import Carbon
import Foundation

@MainActor
enum KeyboardShortcuts {
    static func postCmdVEvent() {
        postCommand(KeyCode.keyV)
    }

    @discardableResult
    static func postCommand(_ key: CGKeyCode) -> Bool {
        let source = CGEventSource(stateID: .combinedSessionState)

        guard let keyDown = CGEvent(keyboardEventSource: source, virtualKey: key, keyDown: true),
            let keyUp = CGEvent(keyboardEventSource: source, virtualKey: key, keyDown: false)
        else { return false }

        // Send paste directly to the destination so Stack cannot capture its own shortcut.
        keyDown.flags = .maskCommand
        keyUp.flags = .maskCommand
        if key == KeyCode.keyV, !Stack.shared.items.isEmpty {
            guard let target = NSWorkspace.shared.frontmostApplication?.processIdentifier else { return false }
            keyDown.postToPid(target)
            keyUp.postToPid(target)
        } else {
            keyDown.post(tap: .cghidEventTap)
            keyUp.post(tap: .cghidEventTap)
        }
        return true
    }
}
