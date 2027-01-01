//
//  PreviewResettable.swift
//  Clipboard
//
//  Created by crown on 2026/8/26
//
//  可释放预览资源的统一协议
//

@MainActor
protocol PreviewResettable {
    func resetPreview()
}
