//
//  WelcomeSecondaryButtonStyle.swift
//  Clipboard
//
//  Created by crown on 2026/8/19
//

import SwiftUI

#Preview {
    HStack(spacing: 12) {
        Button(String(localized: "previous")) {}
            .buttonStyle(WelcomeSecondaryButtonStyle())
        Button(String(localized: "continue")) {}
            .buttonStyle(WelcomePrimaryButtonStyle())
    }
    .frame(width: 220)
    .padding(24)
    .background(WelcomeStyle.background(for: .light))
}

struct WelcomeSecondaryButtonStyle: ButtonStyle {
    @Environment(\.colorScheme) private var colorScheme

    func makeBody(configuration: Configuration) -> some View {
        let isLight = colorScheme == .light
        let shape = RoundedRectangle(
            cornerRadius: Const.btnRadius,
            style: .continuous
        )

        configuration.label
            .font(.footnote.weight(.medium))
            .foregroundStyle(WelcomeStyle.primaryText(for: colorScheme))
            .frame(maxWidth: .infinity, minHeight: 24)
            .background {
                shape
                    .fill(fill(isLight: isLight, isPressed: configuration.isPressed))
                    .shadow(
                        color: .black.opacity(isLight && !configuration.isPressed ? 0.06 : 0),
                        radius: 1,
                        y: 0.5
                    )
            }
            .overlay {
                shape.strokeBorder(
                    isLight ? Color.black.opacity(0.1) : .white.opacity(0.1),
                    lineWidth: 0.5
                )
            }
            .contentShape(shape)
    }

    private func fill(isLight: Bool, isPressed: Bool) -> Color {
        if isLight {
            isPressed ? Color.black.opacity(0.06) : .white
        } else {
            .white.opacity(isPressed ? 0.16 : 0.1)
        }
    }
}
