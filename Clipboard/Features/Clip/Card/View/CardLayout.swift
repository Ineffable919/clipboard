//
//  CardLayout.swift
//  Clipboard
//
//  Created by crown on 2026/9/5
//

import AppKit

final class CardLayout: NSCollectionViewFlowLayout {
    override func layoutAttributesForDropTarget(
        at point: NSPoint
    ) -> NSCollectionViewLayoutAttributes? {
        guard let attributes = super.layoutAttributesForDropTarget(at: point)
        else { return nil }
        guard attributes.representedElementCategory == .interItemGap else {
            return attributes
        }
        // 保留原生落点索引与语义，将系统间隙提示器置零隐藏，避免 macOS 27 以下忽略 alpha 绘制默认位置线
        if let indexPath = attributes.indexPath {
            return layoutAttributesForInterItemGap(before: indexPath)
        }
        attributes.frame = .zero
        attributes.alpha = 0
        attributes.isHidden = true
        return attributes
    }

    override func layoutAttributesForInterItemGap(
        before indexPath: IndexPath
    ) -> NSCollectionViewLayoutAttributes? {
        let attributes = NSCollectionViewLayoutAttributes(
            forInterItemGapBefore: indexPath
        )
        attributes.frame = .zero
        attributes.alpha = 0
        attributes.isHidden = true
        return attributes
    }

    /// 计算自定义拖拽插入线的位置，与系统间隙提示器解耦
    func dropLineFrame(before indexPath: IndexPath) -> NSRect? {
        guard let collectionView, indexPath.section == 0, collectionView.numberOfSections > 0 else {
            return nil
        }
        let count = collectionView.numberOfItems(inSection: 0)
        guard count > 0, (0...count).contains(indexPath.item) else {
            return nil
        }

        let itemIndex = min(indexPath.item, count - 1)
        guard
            let frame = layoutAttributesForItem(
                at: IndexPath(item: itemIndex, section: 0)
            )?.frame
        else {
            return nil
        }

        let centerX: CGFloat
        if indexPath.item == 0 {
            centerX = frame.minX - sectionInset.left / 2
        } else if indexPath.item == count {
            centerX = frame.maxX + sectionInset.right / 2
        } else {
            let previousPath = IndexPath(item: indexPath.item - 1, section: 0)
            guard
                let previousFrame = layoutAttributesForItem(at: previousPath)?
                    .frame
            else { return nil }
            centerX = (previousFrame.maxX + frame.minX) / 2
        }

        return NSRect(
            x: centerX - 2,
            y: frame.minY,
            width: 4,
            height: frame.height
        )
    }
}
