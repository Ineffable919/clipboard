//
//  WelcomeSkipButtonView.swift
//  Clipboard
//
//  Created by crown on 2026/8/22
//

import SwiftUI

#Preview {
    WelcomeSkipButtonView()
        .padding(24)
}

struct WelcomeSkipButtonView: View {
    var body: some View {
        Button(String(localized: "skip")) {
            WelcomeWindowController.shared.skipWelcome()
        }
        .buttonStyle(.plain)
        .font(.callout.weight(.medium))
        .foregroundStyle(.secondary)
        .padding(8)
        .contentShape(Rectangle())
    }
}
