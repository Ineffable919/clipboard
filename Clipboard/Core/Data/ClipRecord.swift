//
//  ClipRecord.swift
//  Clipboard
//
//  Created by crown on 2026/12/28
//

import Foundation
import SQLite

nonisolated struct ClipRecord: Sendable {
    let id: Int64
    let uniqueId: String
    let type: String
    let data: Data
    let showData: Data?
    let timestamp: Int64
    let sortOrder: Int64
    let appID: Int64
    let searchText: String
    let length: Int
    var group: Int
    let tag: String?
    var hidden: Bool
    let note: String?

    init(row: Row) throws {
        id = try row.get(Col.id)
        uniqueId = try row.get(Col.uniqueId)
        type = try row.get(Col.type)
        data = try row.get(Col.data)
        showData = try row.get(Col.showData)
        timestamp = try row.get(Col.timestamp)
        sortOrder = try row.get(Col.sortOrder)
        appID = try row.get(Col.appID)
        searchText = try row.get(Col.searchText)
        length = try row.get(Col.length)
        group = try row.get(Col.group)
        tag = try row.get(Col.tag)
        hidden = try row.get(Col.hidden) != 0
        note = try row.get(Col.note)
    }

    var setters: [Setter] {
        [
            Col.uniqueId <- uniqueId,
            Col.type <- type,
            Col.data <- data,
            Col.showData <- showData,
            Col.timestamp <- timestamp,
            Col.sortOrder <- sortOrder,
            Col.appID <- appID,
            Col.searchText <- searchText,
            Col.length <- length,
            Col.group <- group,
            Col.tag <- tag,
            Col.hidden <- hidden ? 1 : 0,
            Col.note <- note
        ]
    }
}
