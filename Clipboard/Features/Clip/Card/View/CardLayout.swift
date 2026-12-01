//
//  CardLayout.swift
//  Clipboard
//
//  Created by crown on 2026/9/5
//

import AppKit

final class CardLayout: NSCollectionViewFlowLayout {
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
