//
//  MCPClientList.swift
//  Clipboard
//
//  Created by crown on 2026/12/17
//

import SwiftUI

struct MCPClientList: View {
    var store: MCPClientStore = .shared
    @State private var clients: [MCPClient]?
    @State private var loadFailed = false
    @State private var removalFailed = false

    var body: some View {
        VStack(spacing: 0) {
            if let clients, !clients.isEmpty {
                ForEach(clients) { client in
                    MCPClientRow(client: client, showsDivider: client.id != clients.first?.id) {
                        Task {
                            do {
                                try await store.remove(id: client.id)
                            } catch {
                                removalFailed = true
                            }
                        }
                    }
                }
            } else if clients != nil || loadFailed {
                (loadFailed ? Text("mcpRecordsError") : Text("mcpClientsEmpty"))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, minHeight: 52)
            } else {
                ProgressView().controlSize(.small)
                    .frame(maxWidth: .infinity, minHeight: 52)
            }
        }
        .settingsStyle()
        .alert(Text("mcpRemoveError"), isPresented: $removalFailed) {}
        .task {
            do {
                for await snapshot in try await store.updates() {
                    clients = snapshot
                }
            } catch {
                loadFailed = true
                log.error("MCP 连接记录读取失败: \(error.localizedDescription)")
            }
        }
    }
}
