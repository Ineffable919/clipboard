//
//  LinkPreviewRecord.swift
//  Clipboard
//
//  Created by crown on 2026/12/11
//
//  链接预览的持久化形式，图片为降采样后的编码数据
//

import Foundation

nonisolated struct LinkPreviewRecord: Sendable {
    let uniqueId: String
    let title: String?
    /// 网页预览大图
    let image: Data?
    /// 网站图标
    let icon: Data?
    let imagesLoaded: Bool
}
