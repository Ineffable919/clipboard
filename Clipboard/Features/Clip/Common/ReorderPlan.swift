//
//  ReorderPlan.swift
//  Clipboard
//
//  Created by crown on 2026/12/24
//

import AppKit

@MainActor
enum ReorderPlan {
    static func neighbors(
        in items: [PasteboardModel], moving draggedIDs: [Int64], at index: Int
    ) -> (before: Int64?, after: Int64?)? {
        let ids = items.compactMap(\.id)
        guard !draggedIDs.isEmpty, ids.count == items.count, (0...ids.count).contains(index) else { return nil }
        let moved = Set(draggedIDs)
        guard moved.isSubset(of: ids) else { return nil }
        let before = ids.dropFirst(index).first { !moved.contains($0) }
        let after = ids.prefix(index).last { !moved.contains($0) }
        guard before != nil || after != nil else { return nil }
        var expected = ids.filter { !moved.contains($0) }
        let destination = before.flatMap { expected.firstIndex(of: $0) } ?? expected.count
        expected.insert(contentsOf: draggedIDs, at: destination)
        return expected == ids ? nil : (before, after)
    }
}
