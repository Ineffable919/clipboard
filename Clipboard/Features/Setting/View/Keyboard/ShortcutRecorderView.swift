//
//  ShortcutRecorderView.swift
//  Clipboard
//
//  Created by crown on 2025/11/23
//

import SwiftUI

// MARK: - 通用快捷键录入组件

struct ShortcutRecorder: View {
    private let hotKeyId: String
    private let onShortcutChanged: (() -> Void)?
    private let width: CGFloat
    private let minHeight: CGFloat
    private let transparent: Bool

    @State private var shortcut: KeyboardShortcut
    @State private var displayText: String
    @State private var isRecording: Bool = false
    @State private var viewFrame: CGRect = .zero
    @State private var mouseMonitor: Any?
    @State private var keyMonitor: Any?

    @Binding var value: KeyboardShortcut
    @Environment(\.colorScheme) var colorScheme

    init(
        _ key: String,
        binding: Binding<KeyboardShortcut>? = nil,
        width: CGFloat = 120.0,
        minHeight: CGFloat = 25.0,
        transparent: Bool = false,
        onShortcutChanged: (() -> Void)? = nil
    ) {
        hotKeyId = key
        self.width = width
        self.minHeight = minHeight
        self.transparent = transparent
        self.onShortcutChanged = onShortcutChanged

        let saved =
            HotKeyManager.shared.getHotKey(key: key)?.shortcut ?? .empty

        _shortcut = State(initialValue: saved)
        _displayText = State(initialValue: saved.displayString)
        _value =
            binding
            ?? Binding(
                get: { saved },
                set: { _ in }
            )
    }

    var body: some View {
        ZStack(alignment: .trailing) {
            Text(displayText)
                .font(.system(size: 13))
                .foregroundStyle(textColor)
                .frame(maxWidth: .infinity, alignment: .center)

            if !shortcut.isEmpty, !isRecording {
                Button {
                    shortcut = KeyboardShortcut.empty
                    displayText = String(
                        localized: "keyboardShortcutHint"
                    )
                    save()
                } label: {
                    Image(systemName: "xmark")
                        .resizable()
                        .foregroundStyle(.primary)
                        .frame(width: Const.space8, height: Const.space8)
                        .padding(.trailing, Const.space8)
                }
                .buttonStyle(.plain)
            }
        }
        .frame(width: width)
        .frame(minHeight: minHeight)
        .padding(.vertical, Const.space2)
        .background(
            RoundedRectangle(cornerRadius: Const.settingsRadius)
                .fill(
                    transparent
                        ? .clear
                        : colorScheme == .dark ? Const.darkBackground : .white
                )
                .overlay(
                    RoundedRectangle(cornerRadius: Const.settingsRadius)
                        .strokeBorder(borderColor, lineWidth: borderSize)
                )
        )
        .contentShape(Rectangle())
        .onTapGesture {
            startRecording()
        }
        .background(
            GeometryReader { geo in
                Color.clear
                    .onAppear {
                        viewFrame = geo.frame(in: .global)
                    }
                    .onChange(of: geo.frame(in: .global)) { _, newFrame in
                        viewFrame = newFrame
                    }
            }
        )
        .onAppear {
            value = shortcut
            if shortcut.isEmpty {
                displayText = String(
                    localized: "keyboardShortcutHint"
                )
            }
        }
        .onDisappear {
            stopRecording()
        }
        .onChange(of: shortcut) { _, _ in
            value = shortcut
        }
        .onChange(of: HotKeyManager.shared.getHotKey(key: hotKeyId)?.shortcut ?? .empty) { _, stored in
            // 外部修改(如重置默认)后同步本地状态
            guard stored != shortcut else { return }
            shortcut = stored
            stopRecording()
        }
        .onChange(of: value) { _, newValue in
            guard newValue != shortcut else { return }
            shortcut = newValue
            displayText =
                newValue.isEmpty
                ? String(localized: "keyboardShortcutHint")
                : newValue.displayString
        }
    }

    private var textColor: Color {
        shortcut.isEmpty ? .secondary : .primary
    }

    private var borderColor: Color {
        isRecording
            ? Color(.keyboardFocusIndicatorColor)
            : Color(.separatorColor)
    }

    private var borderSize: CGFloat {
        isRecording ? 3.0 : 1.0
    }

    // MARK: - 录入状态管理

    private func startRecording() {
        isRecording = true
        displayText = String(localized: "keyboardShortcutTip")
        installEventHandle()
    }

    private func stopRecording() {
        isRecording = false
        if shortcut.isEmpty {
            displayText = String(localized: "keyboardShortcutHint")
        } else {
            displayText = shortcut.displayString
        }
        uninstallEventHandle()
    }

}

extension ShortcutRecorder {
    // MARK: - EventHandle

    private func installEventHandle() {
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            handleKeyEvent(event)
        }

        mouseMonitor = NSEvent.addLocalMonitorForEvents(
            matching: .leftMouseDown
        ) { event in
            handleMouseEvent(event)
        }
    }

    private func uninstallEventHandle() {
        if let monitor = keyMonitor {
            NSEvent.removeMonitor(monitor)
            keyMonitor = nil
        }
        if let monitor = mouseMonitor {
            NSEvent.removeMonitor(monitor)
            mouseMonitor = nil
        }
    }

    private func handleMouseEvent(_ event: NSEvent) -> NSEvent? {
        guard isRecording else { return event }
        guard let window = event.window,
            window.isKeyWindow
        else {
            return event
        }

        let windowLocation = event.locationInWindow
        let flippedY = window.frame.height - windowLocation.y
        let flippedLocation = CGPoint(x: windowLocation.x, y: flippedY)

        if !viewFrame.contains(flippedLocation) {
            stopRecording()
        }

        return event
    }

    private func handleKeyEvent(_ event: NSEvent) -> NSEvent? {
        guard event.window?.isKeyWindow == true else {
            return event
        }
        guard isRecording else { return event }

        let keyCode = event.keyCode

        if keyCode == KeyCode.escape {
            stopRecording()
            return nil
        }

        let modifiers = event.modifierFlags.intersection([
            .command, .option, .control, .shift
        ])

        let functionKeyCodes: Set<UInt16> = [
            0x7A, 0x78, 0x63, 0x76, 0x60, 0x61,
            0x62, 0x64, 0x65, 0x6D, 0x67, 0x6F
        ]
        let isFunctionKey = functionKeyCodes.contains(keyCode)

        if modifiers.isEmpty, !isFunctionKey {
            return event
        }

        let displayKey = displayKey(for: event)

        guard !displayKey.isEmpty else {
            return event
        }

        shortcut = KeyboardShortcut(
            modifiersRawValue: modifiers.rawValue,
            keyCode: keyCode,
            displayKey: displayKey
        )

        stopRecording()
        save()
        return nil
    }

    private func displayKey(for event: NSEvent) -> String {
        let keyCode = event.keyCode
        let specialMap: [UInt16: String] = [
            KeyCode.delete: "⌫",
            0x75: "⌦",
            KeyCode.return: "↩",
            KeyCode.keypadEnter: "⌅",
            KeyCode.space: "Space",
            KeyCode.tab: "⇥",
            KeyCode.leftArrow: "←",
            KeyCode.rightArrow: "→",
            KeyCode.downArrow: "↓",
            KeyCode.upArrow: "↑",
            0x7A: "F1", 0x78: "F2", 0x63: "F3", 0x76: "F4", 0x60: "F5",
            0x61: "F6", 0x62: "F7", 0x64: "F8", 0x65: "F9", 0x6D: "F10",
            0x67: "F11", 0x6F: "F12"
        ]

        if let special = specialMap[keyCode] {
            return special
        }
        if let eventChars = event.charactersIgnoringModifiers,
            !eventChars.isEmpty,
            eventChars.unicodeScalars.allSatisfy({ $0.value >= 32 })
        {
            return eventChars.uppercased()
        }
        return keyCodeToDisplayString(keyCode)
    }

    private func keyCodeToDisplayString(_ keyCode: UInt16) -> String {
        let keyCodeMap: [UInt16: String] = [
            KeyCode.keyA: "A", KeyCode.keyB: "B", KeyCode.keyC: "C", KeyCode.keyD: "D",
            KeyCode.keyE: "E", KeyCode.keyF: "F", KeyCode.keyG: "G", KeyCode.keyH: "H",
            KeyCode.keyI: "I", KeyCode.keyJ: "J", KeyCode.keyK: "K", KeyCode.keyL: "L",
            KeyCode.keyM: "M", KeyCode.keyN: "N", KeyCode.keyO: "O", KeyCode.keyP: "P",
            KeyCode.keyQ: "Q", KeyCode.keyR: "R", KeyCode.keyS: "S", KeyCode.keyT: "T",
            KeyCode.keyU: "U", KeyCode.keyV: "V", KeyCode.keyW: "W", KeyCode.keyX: "X",
            KeyCode.keyY: "Y", KeyCode.keyZ: "Z",
            KeyCode.zero: "0", KeyCode.one: "1", KeyCode.two: "2",
            KeyCode.three: "3", KeyCode.four: "4", KeyCode.five: "5",
            KeyCode.six: "6", KeyCode.seven: "7", KeyCode.eight: "8",
            KeyCode.nine: "9",
            KeyCode.minus: "-", KeyCode.equal: "=",
            KeyCode.leftBracket: "[", KeyCode.rightBracket: "]",
            KeyCode.backslash: "\\", KeyCode.semicolon: ";",
            KeyCode.quote: "'", KeyCode.comma: ",",
            KeyCode.period: ".", KeyCode.slash: "/", KeyCode.grave: "`"
        ]
        return keyCodeMap[keyCode] ?? ""
    }

    private func save() {
        if shortcut.isEmpty {
            if hotKeyId == "activate_stack" {
                HotKeyManager.shared.updateHotKey(key: hotKeyId, shortcut: .empty, isEnabled: false)
            } else {
                HotKeyManager.shared.deleteHotKey(key: hotKeyId)
            }
        } else {
            if HotKeyManager.shared.getHotKey(key: hotKeyId) != nil {
                HotKeyManager.shared.updateHotKey(
                    key: hotKeyId,
                    shortcut: shortcut,
                    isEnabled: true
                )
            } else {
                HotKeyManager.shared.addHotKey(
                    key: hotKeyId,
                    shortcut: shortcut,
                    isGlobal: hotKeyId == "app_launch" || hotKeyId == "activate_stack"
                )
            }
            onShortcutChanged?()
        }
    }
}

// MARK: - Preview

#Preview("Shortcut Recorder") {
    VStack(spacing: 20) {
        VStack(alignment: .leading, spacing: 8) {
            Text("previewEmpty")
                .font(.caption)
                .foregroundStyle(.secondary)
            ShortcutRecorder("preview_empty")
        }

        VStack(alignment: .leading, spacing: 8) {
            Text("previewPreset")
                .font(.caption)
                .foregroundStyle(.secondary)
            ShortcutRecorder(
                "app_launch"
            )
        }
    }
    .padding(30)
    .frame(width: 400)
}
