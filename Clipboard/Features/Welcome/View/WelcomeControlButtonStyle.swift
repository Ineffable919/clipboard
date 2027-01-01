//
//  WelcomeControlButtonStyle.swift
//  Clipboard
//
//  Created by crown on 2026/9/29
//

import SwiftUI

struct WelcomeControlButtonStyle: ButtonStyle {
    @Environment(\.colorScheme) private var colorScheme

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(.primary)
            .padding(.horizontal, 8)
            .frame(maxWidth: .infinity, minHeight: 24)
            .background(
                (colorScheme == .dark ? Color.white : .black)
                    .opacity(configuration.isPressed ? 0.14 : 0.08),
                in: .rect(cornerRadius: 6)
            )
    }
}

#Preview {
    Button(String(localized: DirectPastePermissionText.current.button)) {}
        .buttonStyle(WelcomeControlButtonStyle())
        .lineLimit(1)
        .fixedSize(horizontal: true, vertical: false)
        .padding(24)
}
