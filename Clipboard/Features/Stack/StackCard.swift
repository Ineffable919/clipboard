//
//  StackCard.swift
//  Clipboard
//
//  Created by crown on 2026/12/19
//

import AppKit
import CoreImage
import SnapKit
import UniformTypeIdentifiers

final class StackCard: NSView {
    private(set) var cardHeight: CGFloat = 40
    let model: PasteboardModel
    private var pressLocation: NSPoint?
    private weak var thumbnailStrip: NSBox?
    private let removeButton = TopBarIconButton(
        symbolName: "xmark", pointSize: 9, style: .mainPanel, diameter: 18, weight: .bold
    )
    private let stack = Stack.shared
    private var removalID: UUID?
    var isRemoving: Bool { removalID != nil }
    override var mouseDownCanMoveWindow: Bool { false }

    init(model: PasteboardModel) {
        self.model = model
        super.init(frame: .zero)
        wantsLayer = true
        if #available(macOS 26, *) {
            layer?.cornerRadius = 16
        } else {
            layer?.cornerRadius = 10
        }
        layer?.cornerCurve = .continuous
        clipsToBounds = false
        setupContent()
        removeButton.setAccessibilityElement(true)
        removeButton.setAccessibilityRole(.button)
        removeButton.setAccessibilityLabel(String(localized: "delete"))
        removeButton.layer?.cornerRadius = 9
        removeButton.layer?.masksToBounds = true
        removeButton.layer?.borderWidth = 0.5
        removeButton.layer?.borderColor = NSColor.black.withAlphaComponent(0.12).cgColor
        removeButton.action = { [weak self] in self?.removeItem() }
        removeButton.isHidden = true
        addSubview(removeButton)
        removeButton.snp.makeConstraints { make in
            make.top.trailing.equalToSuperview().inset(-4)
        }
        addTrackingArea(
            NSTrackingArea(
                rect: .zero, options: [.activeAlways, .mouseEnteredAndExited, .inVisibleRect], owner: self
            ))
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override func updateLayer() {
        removeButton.layer?.backgroundColor = NSColor.textBackgroundColor.cgColor
        let background = model.type == .rich ? model.richBackground(on: .textBackgroundColor) : nil
        layer?.backgroundColor = (background ?? .textBackgroundColor).cgColor
    }

    override var wantsUpdateLayer: Bool { true }

    private var previewText: String {
        // 历史卡片的 300 字预览可能在 Stack 最后一行中途结束。
        guard model.pasteboardType == .string else { return model.attributeString.string }
        let data = model.data
        var end = min(data.count, 4096)
        while end > 0, end < data.count, data[end] & 0xC0 == 0x80 { end -= 1 }
        return String(bytes: data.prefix(end), encoding: .utf8) ?? model.attributeString.string
    }

    private func setupContent() {
        let label = NSTextField(wrappingLabelWithString: previewText)
        label.maximumNumberOfLines = 13
        label.lineBreakStrategy = .standard
        label.lineBreakMode = .byWordWrapping
        label.font = .systemFont(ofSize: 13)
        label.textColor = .textColor
        if model.type != .rich {
            label.alphaValue = 0.86
        }
        let icon = NSImageView()
        icon.imageScaling = .scaleProportionallyUpOrDown
        icon.contentTintColor = .secondaryLabelColor
        var iconSize: CGFloat = 16
        let symbol = NSImage.SymbolConfiguration(pointSize: 13, weight: .medium)
        switch model.type {
        case .color:
            label.stringValue = model.colorDisplayText
        case .rich:
            label.attributedStringValue = model.displayRichText(model.attributeString)
        case .image:
            label.stringValue = String(localized: "image")
            iconSize = 40
            icon.contentTintColor = nil
            Task { [weak icon, model] in
                guard let thumbnail = await model.loadThumbnail() else { return }
                icon?.image = Self.squareThumbnail(thumbnail)
            }
        case .file:
            label.stringValue = filePreview(model.introString())
            setFileIcon(icon, symbol: symbol)
        case .link:
            let raw = model.attributeString.string.trimmingCharacters(in: .whitespacesAndNewlines)
            label.stringValue = raw.asCompleteURL().map(CardLinkPreviewContentView.displayURL) ?? raw
            icon.image = NSImage(systemSymbolName: "link", accessibilityDescription: nil)?
                .withSymbolConfiguration(symbol)
            loadLinkIcon(icon)
        case .unknown:
            if let archive = PasteboardArchive(data: model.data),
                let entry = archive.items.first?.first(where: { UTType($0.type)?.conforms(to: .image) == true }),
                let image = NSImage(data: entry.data)
            {
                label.stringValue = String(localized: "image")
                icon.contentTintColor = nil
                iconSize = 40
                icon.image = Self.squareThumbnail(image)
            } else {
                label.stringValue = model.introString()
            }
        default: break
        }
        layout(label, icon: icon, iconSize: iconSize)
    }

    private func setFileIcon(_ icon: NSImageView, symbol: NSImage.SymbolConfiguration) {
        if let paths = model.cachedFilePaths, paths.count == 1, let path = paths.first {
            icon.contentTintColor = nil
            icon.image = NSWorkspace.shared.icon(forFile: path)
        } else {
            icon.image = NSImage(systemSymbolName: "doc", accessibilityDescription: String(localized: "file"))?
                .withSymbolConfiguration(symbol)
        }
    }

    private func loadLinkIcon(_ icon: NSImageView) {
        guard PasteUserDefaults.enableLinkPreview else { return }
        Task { [weak icon, id = model.uniqueId] in
            var metadata = LinkPreviewStore.cached(id)
            if metadata == nil { metadata = await LinkPreviewStore.stored(id) }
            guard let image = metadata?.iconImage else { return }
            icon?.contentTintColor = nil
            icon?.image = NSImage(cgImage: image, size: .zero)
        }
    }

    private func layout(_ label: NSTextField, icon: NSImageView, iconSize: CGFloat) {
        let hasStrip = model.type == .color || model.type == .image || icon.image != nil
        if hasStrip {
            let strip = NSBox()
            strip.boxType = .custom
            strip.borderWidth = 0
            strip.wantsLayer = true
            strip.layer?.cornerRadius = layer?.cornerRadius ?? 0
            strip.layer?.cornerCurve = .continuous
            strip.layer?.maskedCorners = [.layerMaxXMaxYCorner, .layerMaxXMinYCorner]
            strip.layer?.masksToBounds = true
            strip.fillColor =
                model.type == .color
                ? model.colors().0
                : NSColor(name: nil) { appearance in
                    let dark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                    return (dark ? NSColor.white : .black).withAlphaComponent(0.03)
                }
            addSubview(strip)
            thumbnailStrip = strip
            strip.addSubview(icon)
            strip.snp.makeConstraints { make in
                make.verticalEdges.trailing.equalToSuperview()
                make.width.equalTo(40)
            }
            icon.snp.makeConstraints { make in
                make.center.equalToSuperview()
                make.size.equalTo(iconSize)
            }
        }
        label.preferredMaxLayoutWidth = hasStrip ? 144 : 180
        let height = label.intrinsicContentSize.height
        if model.type == .rich {
            cardHeight = min(208, max(40, 24 + height.rounded(.up)))
        } else {
            let lines = max(1, (height / 16).rounded())
            cardHeight = min(208, 24 + 16 * lines + (lines > 1 ? 0.5 : 0))
        }
        addSubview(label)
        label.snp.makeConstraints { make in
            make.leading.equalTo(12)
            make.trailing.equalTo(hasStrip ? -52 : -16)
            make.top.equalTo(12)
        }
        if cardHeight == 208 {
            let mask = CAGradientLayer()
            mask.frame = CGRect(x: 0, y: 0, width: label.preferredMaxLayoutWidth, height: 196)
            mask.colors = [NSColor.black.cgColor, NSColor.clear.cgColor]
            mask.startPoint = CGPoint(x: 0.5, y: 0.8)
            mask.endPoint = CGPoint(x: 0.5, y: 0.99)
            label.wantsLayer = true
            label.layer?.mask = mask
        }
    }

    func fadeOut() {
        layer?.removeAnimation(forKey: "stackEntrance")
        let id = UUID()
        removalID = id
        removeButton.isHidden = true
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.16
            animator().alphaValue = 0
        } completionHandler: { [weak self] in
            Task { @MainActor in
                guard let self, self.removalID == id else { return }
                self.removeFromSuperview()
            }
        }
    }

    func fadeIn(animated: Bool) {
        removalID = nil
        if animated {
            animator().alphaValue = 1
        } else {
            alphaValue = 1
        }
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        guard !isRemoving else { return nil }
        if !removeButton.isHidden, removeButton.frame.contains(convert(point, from: superview)) {
            return removeButton
        }
        return super.hitTest(point) == nil ? nil : self
    }

    override func mouseEntered(with event: NSEvent) { removeButton.isHidden = false }
    override func mouseExited(with event: NSEvent) { removeButton.isHidden = true }

    override func mouseDown(with event: NSEvent) {
        pressLocation = event.locationInWindow
        if event.clickCount == 2 { pasteItem() }
    }

    override func menu(for event: NSEvent) -> NSMenu? {
        let menu = NSMenu()
        let app = NSWorkspace.shared.frontmostApplication?.localizedName
        let title = app.map { String(localized: "pasteToApp", defaultValue: "粘贴到 \($0)") } ?? String(localized: "paste")
        menu.addItem(withTitle: title, action: #selector(pasteItem), keyEquivalent: "").target = self
        menu.addItem(
            withTitle: String(localized: "delete"), action: #selector(removeItem), keyEquivalent: ""
        ).target = self
        return menu
    }

    @objc private func removeItem() {
        if let index = (superview as? StackList)?.index(of: self) { stack.remove(at: [index]) }
    }

    @objc private func pasteItem() {
        if let index = (superview as? StackList)?.index(of: self) { stack.paste(at: [index]) }
    }

    override func mouseDragged(with event: NSEvent) {
        guard let pressLocation, let list = superview as? StackList else { return }
        let point = event.locationInWindow
        guard hypot(point.x - pressLocation.x, point.y - pressLocation.y) >= 3 else { return }
        self.pressLocation = nil
        list.dragging.begin(self, event: event)
    }
}

extension StackCard {
    func dragImage() -> NSImage? {
        guard let layer, let bitmap = bitmapImageRepForCachingDisplay(in: bounds) else { return nil }
        let wasHidden = removeButton.isHidden
        let shadowOpacity = layer.shadowOpacity
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        removeButton.isHidden = true
        layer.shadowOpacity = 0
        let radius = layer.cornerRadius
        let stripLayer = thumbnailStrip?.layer
        layer.cornerRadius = 0
        stripLayer?.cornerRadius = 0
        cacheDisplay(in: bounds, to: bitmap)
        layer.cornerRadius = radius
        stripLayer?.cornerRadius = radius
        layer.shadowOpacity = shadowOpacity
        removeButton.isHidden = wasHidden
        CATransaction.commit()
        if let mask = roundedMask(pixels: NSSize(width: bitmap.pixelsWide, height: bitmap.pixelsHigh), radius: radius),
            let context = NSGraphicsContext(bitmapImageRep: bitmap)?.cgContext
        {
            context.setBlendMode(.destinationIn)
            context.draw(mask, in: bounds)
        }
        let image = NSImage(size: bounds.size)
        image.addRepresentation(bitmap)
        return image
    }

    private func roundedMask(pixels: NSSize, radius: CGFloat) -> CGImage? {
        guard bounds.width > 0,
            let context = CGContext(
                data: nil, width: Int(pixels.width), height: Int(pixels.height),
                bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            )
        else { return nil }
        let scale = pixels.width / bounds.width
        context.scaleBy(x: scale, y: scale)
        let shape = CALayer()
        shape.frame = bounds
        shape.cornerRadius = radius
        shape.cornerCurve = .continuous
        shape.backgroundColor = NSColor.black.cgColor
        shape.render(in: context)
        return context.makeImage()
    }
}

private extension StackCard {
    static func squareThumbnail(_ image: NSImage) -> NSImage {
        guard let bitmap = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return image }
        let side = min(bitmap.width, bitmap.height)
        let crop = CGRect(x: (bitmap.width - side) / 2, y: (bitmap.height - side) / 2, width: side, height: side)
        guard let square = bitmap.cropping(to: crop) else { return image }
        return NSImage(cgImage: square, size: .zero)
    }

    // 在可容纳的相邻两行之间平衡目录名，保留完整的路径分量。
    func filePreview(_ path: String) -> String {
        let font = NSFont.systemFont(ofSize: 13)
        func width(_ value: String) -> CGFloat {
            (value as NSString).size(withAttributes: [.font: font]).width
        }
        let limit: CGFloat = 144
        var lines: [String] = []
        var line = ""
        for part in path.split(separator: "/", omittingEmptySubsequences: false) {
            let component = String(part) + (part.endIndex == path.endIndex ? "" : "/")
            if !line.isEmpty, width(line + component) > limit {
                lines.append(line)
                line = ""
            }
            line += component
        }
        lines.append(line)
        for index in lines.indices.dropFirst().dropLast().reversed() {
            let previous = lines[index - 1]
            guard let slash = previous.dropLast().lastIndex(of: "/"), slash != previous.startIndex else { continue }
            let split = previous.index(after: slash)
            let next = String(previous[split...]) + lines[index]
            if width(next) < min(limit, width(previous)) {
                lines[index - 1] = String(previous[..<split])
                lines[index] = next
            }
        }
        return lines.joined(separator: "\n")
    }
}

extension StackCard {
    func animateEntrance() {
        guard let layer else { return }
        func spring(_ key: String, from: Any, to target: Any) -> CASpringAnimation {
            let animation = CASpringAnimation(keyPath: key)
            let frequency = 2 * Double.pi / 0.45
            animation.mass = 1
            animation.stiffness = frequency * frequency
            animation.damping = 2 * frequency
            animation.fromValue = from
            animation.toValue = target
            animation.duration = animation.settlingDuration
            return animation
        }

        let offset = 6 - bounds.height * 0.03
        let start = CATransform3DMakeTranslation(0, layer.isGeometryFlipped ? offset : -offset, 0)
        let transform = CATransform3DScale(start, 0.94, 0.94, 1)
        let group = CAAnimationGroup()
        var effects = [
            spring("transform", from: transform, to: CATransform3DIdentity),
            spring("opacity", from: 0, to: 1)
        ]
        if let blur = CIFilter(name: "CIGaussianBlur", parameters: [kCIInputRadiusKey: 4]),
            let clear = CIFilter(name: "CIGaussianBlur", parameters: [kCIInputRadiusKey: 0])
        {
            effects.append(spring("filters", from: [blur], to: [clear]))
        }
        group.animations = effects
        group.duration = effects[0].duration
        layer.add(group, forKey: "stackEntrance")
    }
}
