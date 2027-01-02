//
//  WelcomePermissionPageView.swift
//  Clipboard
//
//  Created by crown on 2026/8/19
//

import AppKit
import SwiftUI

#Preview {
    WelcomePermissionPageView(viewModel: WelcomeViewModel(currentPage: .permission))
        .frame(width: WelcomeStyle.windowWidth, height: WelcomeStyle.windowHeight - WelcomeStyle.footerHeight)
}

struct WelcomePermissionPageView: View {
    let viewModel: WelcomeViewModel
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        HStack(alignment: .center, spacing: 32) {
            VStack(alignment: .leading, spacing: 22) {
                WelcomePageTitleView(
                    title: "permissionTitle",
                    subtitle: "permissionSub"
                )

                Label(String(localized: "permissionKeyboardPrivacy"), systemImage: "lock")
                    .font(.footnote)
                    .foregroundStyle(
                        WelcomeStyle.secondaryText(for: colorScheme)
                    )
            }
            .frame(width: 232, alignment: .leading)

            WelcomePermissionCardView(viewModel: viewModel)
                .frame(width: 360)
        }
        .padding(.horizontal, WelcomeStyle.horizontalPadding)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onAppear {
            viewModel.refreshAccessibilityPermission()
        }
        .onReceive(
            NotificationCenter.default.publisher(
                for: NSApplication.didBecomeActiveNotification
            )
        ) { _ in
            viewModel.refreshAccessibilityPermission()
        }
    }
}
