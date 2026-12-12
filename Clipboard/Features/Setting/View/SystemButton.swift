//
//  SystemButton.swift
//  Clipboard
//
//  Created by crown on 2026/1/5
//

import SwiftUI

struct SystemButton: View {
    private let label: Text
    private let size: ControlSize
    let action: () -> Void

    init(title: LocalizedStringResource, size: ControlSize = .regular, action: @escaping () -> Void) {
        label = Text(title)
        self.size = size
        self.action = action
    }

    init(title: String, size: ControlSize = .regular, action: @escaping () -> Void) {
        label = Text(title)
        self.size = size
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            label
        }
        .focusable(false)
        .buttonStyle(.bordered)
        .controlSize(size)
    }
}

#Preview {
    SystemButton(title: .keyboardResetMore) {}
        .padding()
}
