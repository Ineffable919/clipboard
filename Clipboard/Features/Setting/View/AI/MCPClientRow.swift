//
//  MCPClientRow.swift
//  Clipboard
//
//  Created by crown on 2026/12/17
//

import SwiftUI

struct MCPClientRow: View {
    let client: MCPClient
    let showsDivider: Bool
    let onRemove: () -> Void
    @State private var confirmingRemoval = false

    var body: some View {
        VStack(spacing: 0) {
            if showsDivider {
                SettingDivider()
            }
            HStack(spacing: Const.space10) {
                MCPClientIcon(name: client.name)
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: client.name)
                        .lineLimit(1)
                    TimelineView(.everyMinute) { context in
                        let time = client.lastConnectedAt.formatted(.relative(presentation: .numeric))
                        let recent = context.date.timeIntervalSince(client.lastConnectedAt) < 60
                        Text(recent ? "mcpJustConnected" : LocalizedStringResource(
                            "mcpLastConnected", defaultValue: "最近连接 \(time)"
                        ))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer(minLength: Const.space8)
                Menu {
                    Button(role: .destructive) {
                        confirmingRemoval = true
                    } label: {
                        Text("mcpRemoveRecord")
                    }
                } label: {
                    Image(systemName: "ellipsis")
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
                .frame(width: 20)
                .accessibilityLabel(Text("mcpClientOptions"))
            }
            .frame(minHeight: 63)
        }
        .alert(
            Text(LocalizedStringResource("mcpRemoveTitle", defaultValue: "要移除“\(client.name)”的连接记录吗？")),
            isPresented: $confirmingRemoval
        ) {
            Button(role: .destructive, action: onRemove) {
                Text("mcpRemoveRecord")
            }
        } message: {
            Text("mcpRemoveMessage")
        }
    }
}

private struct MCPClientIcon: View {
    let name: String

    var body: some View {
        Group {
            if name == MCPClient.Kind.claudeDesktop.rawValue {
                Image(MCPClient.Kind.claudeDesktop.icon)
                    .renderingMode(.template)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 18, height: 18)
                    .foregroundStyle(.white)
                    .frame(width: 24, height: 24)
                    .background(
                        Color(red: 0.87, green: 0.45, blue: 0.30),
                        in: RoundedRectangle(cornerRadius: 5)
                    )
            } else if let kind = MCPClient.Kind(rawValue: name) {
                Image(kind.icon)
                    .resizable()
                    .scaledToFit()
            } else {
                Image(systemName: "puzzlepiece.extension")
                    .font(.title2)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(width: 28, height: 28)
        .accessibilityHidden(true)
    }
}

#Preview {
    MCPClientRow(
        client: MCPClient(id: UUID(), name: "Claude Desktop", createdAt: .now, lastConnectedAt: .now),
        showsDivider: false
    ) {}
    .settingsStyle()
    .frame(width: 400)
    .padding()
}
