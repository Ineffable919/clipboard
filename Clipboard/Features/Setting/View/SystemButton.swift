//
//  SystemButton.swift
//  Clipboard
//
//  Created by crown on 2026/1/5
//

import SwiftUI

struct SystemButton: View {
    let title: LocalizedStringResource
    var size: ControlSize = .regular
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
        }
        .focusable(false)
        .buttonStyle(.bordered)
        .controlSize(size)
    }
}

#Preview {
    SystemButton(title: "keyboardResetMore") {}
        .padding()
}
