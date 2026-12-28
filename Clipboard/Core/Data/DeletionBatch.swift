//
//  DeletionBatch.swift
//  Clipboard
//
//  Created by crown on 2026/12/28
//

import Foundation

struct DeletionBatch {
    /// 从“全部”中隐藏的分组卡片
    var hidden: [Int64] = []
    /// 移出分组的卡片及其原分组
    var ungrouped: [(id: Int64, group: Int)] = []
    var purged: Task<[ClipRecord], Never>?

    var isEmpty: Bool {
        hidden.isEmpty && ungrouped.isEmpty && purged == nil
    }
}
