//
//  MCPClient.swift
//  Clipboard
//
//  Created by crown on 2026/12/17
//

import Foundation

nonisolated struct MCPClient: Identifiable, Codable, Equatable, Sendable {
    let id: UUID
    let name: String
    let createdAt: Date
    var lastConnectedAt: Date

    enum Kind: String, Sendable {
        case claudeDesktop = "Claude Desktop"
        case claudeCode = "Claude Code"
        case vscode = "VS Code"
        case codex = "Codex"
        case cursor = "Cursor"

        init?(name: String) {
            switch name.lowercased() {
            case "claude desktop", "claude-desktop", "claude-ai": self = .claudeDesktop
            case "claude code", "claude-code": self = .claudeCode
            case "vs code", "vscode", "visual studio code": self = .vscode
            case "codex", "codex-mcp-client", "codex_cli_rs": self = .codex
            case "cursor", "cursor-vscode": self = .cursor
            default: return nil
            }
        }
    }
}
