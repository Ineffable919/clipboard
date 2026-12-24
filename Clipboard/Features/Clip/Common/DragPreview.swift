//
//  DragPreview.swift
//  Clipboard
//
//  Created by crown on 2026/12/24
//

import AppKit

@MainActor
final class DragPreview: NSObject {
    static let shiftDuration = 0.32
    static let shiftTiming = CAMediaTimingFunction(controlPoints: 0.25, 0.53, 0.32, 1)

    private let previewOpacity: CGFloat = 0.9
    private var destination: (() -> NSView?)?
    private var completion: (() -> Void)?
    var isLanding: Bool { link != nil }
    var isVisible: Bool { preview != nil }
    private var preview: NSWindow?
    private var link: CADisplayLink?
    private var offset = NSPoint.zero
    private var startFrame = NSRect.zero
    private var startTime: CFTimeInterval = 0

    func show(_ image: NSImage, from source: NSView) {
        guard let panel = source.window else { return }
        let frame = panel.convertToScreen(source.convert(source.bounds, to: nil))
        let window = NSWindow(contentRect: frame, styleMask: .borderless, backing: .buffered, defer: false)
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.ignoresMouseEvents = true
        window.isReleasedWhenClosed = false
        window.level = NSWindow.Level(rawValue: panel.level.rawValue + 1)
        window.alphaValue = previewOpacity
        window.contentView = NSImageView(image: image)
        preview = window
        window.orderFrontRegardless()
    }

    func anchor(at screenPoint: NSPoint) {
        guard let frame = preview?.frame else { return }
        offset = NSPoint(x: frame.minX - screenPoint.x, y: frame.minY - screenPoint.y)
    }

    func move(to screenPoint: NSPoint) {
        preview?.setFrameOrigin(NSPoint(x: screenPoint.x + offset.x, y: screenPoint.y + offset.y))
    }

    func land(in list: NSView, destination: @escaping () -> NSView?, completion: @escaping () -> Void) {
        self.destination = destination
        self.completion = completion
        guard let preview, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else {
            reset()
            return
        }
        startFrame = preview.frame
        startTime = CACurrentMediaTime()
        let displayLink = list.displayLink(target: self, selector: #selector(land(_:)))
        link = displayLink
        displayLink.add(to: .main, forMode: .common)
    }

    @objc private func land(_ link: CADisplayLink) {
        let progress = min(1, max(0, (link.targetTimestamp - startTime) / 0.22))
        guard progress < 1, let card = destination?(), let panel = card.window, panel.isVisible else {
            reset()
            return
        }
        let target = panel.convertToScreen(card.convert(card.bounds, to: nil))
        let remaining = pow(1 - progress, 3)
        preview?.setFrameOrigin(NSPoint(
            x: target.minX + (startFrame.minX - target.minX) * remaining,
            y: target.minY + (startFrame.minY - target.minY) * remaining
        ))
        preview?.alphaValue = card.visibleRect.isEmpty ? previewOpacity * remaining : previewOpacity
    }

    func reset() {
        link?.invalidate()
        link = nil
        preview?.orderOut(nil)
        preview = nil
        destination = nil
        let finish = completion
        completion = nil
        finish?()
    }
}
