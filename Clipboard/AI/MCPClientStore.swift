//
//  MCPClientStore.swift
//  Clipboard
//
//  Created by crown on 2026/12/17
//

import Foundation

actor MCPClientStore {
    static let shared = MCPClientStore(file: ClipboardPaths.mcpClients)

    private let file: URL
    private var clients: [MCPClient]?
    private var observers: [UUID: AsyncStream<[MCPClient]>.Continuation] = [:]

    init(file: URL) {
        self.file = file
    }

    func record(name: String) throws {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed.utf8.count <= 256,
            trimmed.rangeOfCharacter(from: .controlCharacters) == nil
        else { return }

        // 客户端自报名称仅用于展示与去重
        let displayName = MCPClient.Kind(name: trimmed)?.rawValue ?? trimmed
        var snapshot = try load()
        let now = Date.now
        if let index = snapshot.firstIndex(where: { $0.name.caseInsensitiveCompare(displayName) == .orderedSame }) {
            snapshot[index].lastConnectedAt = now
        } else {
            snapshot.append(MCPClient(id: UUID(), name: displayName, createdAt: now, lastConnectedAt: now))
        }
        try save(snapshot)
    }

    func remove(id: UUID) throws {
        try save(load().filter { $0.id != id })
    }

    func updates() throws -> AsyncStream<[MCPClient]> {
        let snapshot = try load()
        let id = UUID()
        let (stream, continuation) = AsyncStream<[MCPClient]>.makeStream(bufferingPolicy: .bufferingNewest(1))
        continuation.onTermination = { [weak self] _ in
            Task { await self?.unsubscribe(id) }
        }
        observers[id] = continuation
        continuation.yield(snapshot)
        return stream
    }

    private func unsubscribe(_ id: UUID) {
        observers[id] = nil
    }

    private func load() throws -> [MCPClient] {
        if let clients { return clients }
        do {
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            let snapshot = try decoder.decode([MCPClient].self, from: Data(contentsOf: file))
            clients = snapshot
            return snapshot
        } catch CocoaError.fileReadNoSuchFile {
            clients = []
            return []
        }
    }

    private func save(_ snapshot: [MCPClient]) throws {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        try encoder.encode(snapshot).write(to: file, options: .atomic)
        clients = snapshot
        for observer in observers.values {
            observer.yield(snapshot)
        }
    }
}
