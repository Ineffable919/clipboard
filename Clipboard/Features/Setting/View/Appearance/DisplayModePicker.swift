//  DisplayModePicker.swift
//  Clipboard
//
//  Created by crown on 2026/12/23
//

import AppKit
import SwiftUI

/// 使用系统复选框呈现互斥的显示模式，始终保留一个选项。
@available(macOS 26.0, *)
struct DisplayModePicker: NSViewRepresentable {
    @Binding var selection: DisplayMode

    func makeNSView(context: Context) -> NSStackView {
        let stack = NSStackView()
        stack.orientation = .horizontal
        stack.alignment = .centerY
        stack.spacing = 16
        context.coordinator.stack = stack

        for mode in DisplayMode.allCases {
            let button = NSButton(
                checkboxWithTitle: String(localized: mode.title),
                target: context.coordinator,
                action: #selector(Coordinator.selectMode(_:))
            )
            button.tag = mode.rawValue
            stack.addArrangedSubview(button)
        }
        return stack
    }

    func updateNSView(_ stack: NSStackView, context: Context) {
        context.coordinator.selection = $selection
        context.coordinator.syncButtons()
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(selection: $selection)
    }

    @MainActor
    final class Coordinator {
        var selection: Binding<DisplayMode>
        weak var stack: NSStackView?

        init(selection: Binding<DisplayMode>) {
            self.selection = selection
        }

        @objc func selectMode(_ sender: NSButton) {
            guard let mode = DisplayMode(rawValue: sender.tag) else { return }
            if mode != selection.wrappedValue {
                selection.wrappedValue = mode
            }
            syncButtons()
        }

        func syncButtons() {
            guard let stack else { return }
            for case let button as NSButton in stack.arrangedSubviews {
                button.state = button.tag == selection.wrappedValue.rawValue ? .on : .off
            }
        }
    }
}
