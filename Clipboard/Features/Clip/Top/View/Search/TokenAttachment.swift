//
//  TokenAttachment.swift
//  Clipboard
//
//  Created by crown on 2026/4/23
//
//  Token 附件，用于在搜索框中渲染筛选标签
//

import AppKit

@MainActor
final class TokenAttachment: NSTextAttachment {
    let tag: InputTag

    // MARK: - Layout Constants

    nonisolated static let lineHeight: CGFloat = 20

    static func alignedBaseline(for font: NSFont) -> CGFloat {
        let textLineHeight = font.ascender + abs(font.descender)
        let topPadding = (lineHeight - textLineHeight) / 2
        return (topPadding + font.ascender).rounded()
    }

    var isSelected: Bool = false {
        didSet { (attachmentCell as? TokenAttachmentCell)?.isSelected = isSelected }
    }

    init(tag: InputTag) {
        self.tag = tag
        super.init(data: nil, ofType: nil)
        attachmentCell = TokenAttachmentCell(tag: tag)
    }

    override nonisolated init(data _: Data?, ofType _: String?) {
        fatalError("Use init(tag:) instead")
    }

    @available(*, unavailable)
    required nonisolated init?(coder _: NSCoder) {
        nil
    }
}

// MARK: - TokenAttachmentCell

private final class TokenAttachmentCell: NSTextAttachmentCell {
    private let inputTag: InputTag
    var isSelected: Bool = false

    private let hPad: CGFloat = 6
    private let gap: CGFloat = 2
    private let iconSize: CGFloat = 12

    /// Slightly more visible than quaternaryLabelColor, adapts to light/dark
    private static let bgColor = NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            ? NSColor(white: 1, alpha: 0.15)
            : NSColor(white: 0, alpha: 0.1)
    }

    init(tag: InputTag) {
        inputTag = tag
        super.init(textCell: "")
    }

    @available(*, unavailable)
    required init(coder _: NSCoder) {
        fatalError("Use init(tag:) instead")
    }

    // MARK: - Sizing

    private func chipFont() -> NSFont {
        .preferredFont(forTextStyle: .body)
    }

    private nonisolated func labelSize() -> NSSize {
        MainActor.assumeIsolated {
            let attrs: [NSAttributedString.Key: Any] = [.font: chipFont()]
            return (inputTag.label as NSString).size(withAttributes: attrs)
        }
    }

    override nonisolated func cellSize() -> NSSize {
        MainActor.assumeIsolated {
            let textSize = labelSize()
            var width = hPad * 2 + textSize.width
            if inputTag.icon != nil {
                width += iconSize + gap
            }
            return NSSize(width: ceil(width), height: TokenAttachment.lineHeight)
        }
    }

    // MARK: - Baseline

    override nonisolated func cellBaselineOffset() -> NSPoint {
        MainActor.assumeIsolated {
            let font = chipFont()
            let baselineOffset = TokenAttachment.alignedBaseline(for: font)
            let originY = baselineOffset - TokenAttachment.lineHeight
            return NSPoint(x: 0, y: originY)
        }
    }

    // MARK: - Drawing

    override func draw(withFrame cellFrame: NSRect, in _: NSView?) {
        let background = NSBezierPath(
            roundedRect: cellFrame,
            xRadius: cellFrame.height / 2,
            yRadius: cellFrame.height / 2
        )
        Self.bgColor.setFill()
        background.fill()

        if #unavailable(macOS 26), isSelected {
            NSColor.selectedTextBackgroundColor.withAlphaComponent(0.4).setFill()
            background.fill()
        }

        var originX = cellFrame.minX + hPad

        if let icon = inputTag.icon {
            let iconRect = NSRect(
                x: originX,
                y: cellFrame.midY - iconSize / 2,
                width: iconSize,
                height: iconSize
            )
            let displayIcon: NSImage =
                if icon.isTemplate,
                    let colored = icon.withSymbolConfiguration(
                        .init(paletteColors: [.labelColor])
                    )
                {
                    colored
                } else {
                    icon
                }
            displayIcon.draw(in: iconRect)
            originX += iconSize + gap
        }

        let font = chipFont()
        let textAttrs: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: NSColor.labelColor
        ]
        let textOrigin = NSPoint(
            x: originX,
            y: cellFrame.midY - font.ascender + font.capHeight / 2
        )
        (inputTag.label as NSString).draw(at: textOrigin, withAttributes: textAttrs)
    }
}

// MARK: - Helper

extension NSAttributedString {
    @MainActor static func makeToken(for tag: InputTag) -> NSAttributedString {
        let attachment = TokenAttachment(tag: tag)
        return NSAttributedString(attachment: attachment)
    }
}
