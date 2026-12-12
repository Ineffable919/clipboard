//
//  WelcomeFigmaIconView.swift
//  Clipboard
//
//  Created by crown on 2026/12/12
//

import SwiftUI

struct WelcomeFigmaIconView: View {
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 4)
                .fill(.black)

            VStack(spacing: 0) {
                HStack(spacing: 0) {
                    iconCircle(.red)
                    iconCircle(.orange)
                }

                HStack(spacing: 0) {
                    iconCircle(.purple)
                    iconCircle(.blue)
                }

                HStack(spacing: 0) {
                    iconCircle(.green)
                    Color.clear.frame(width: 4.5, height: 4.5)
                }
            }
        }
    }

    private func iconCircle(_ color: Color) -> some View {
        Circle()
            .fill(color)
            .frame(width: 4.5, height: 4.5)
    }
}
