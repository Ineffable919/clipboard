//
//  ClipMainWindowController.swift
//  clip
//
//  Created by crown on 2025/7/23
//

import AppKit
import Combine

final class ClipMainWindowController: NSWindowController {
    static let shared = ClipMainWindowController()

    private var targetVisible = false

    private var slideAnimationGeneration = 0

    var isVisible: Bool {
        targetVisible
    }

    private let dataStore = PasteDataStore.main

    init() {
        let initialWidth = NSScreen.main?.frame.width ?? Const.defaultHeight
        let panel = ClipWindowView(
            contentRect: NSRect(
                x: 0,
                y: 0,
                width: initialWidth,
                height: Const.defaultHeight
            ),
            styleMask: [
                .borderless, .nonactivatingPanel
            ],
            backing: .buffered,
            defer: false
        )
        panel.contentViewController = ClipMainViewController()
        super.init(window: panel)
        setupWindow()
    }

    @available(*, unavailable)
    required init?(coder _: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func setupWindow() {
        guard let win = window as? ClipWindowView else { return }

        win.delegate = self

        win.hasShadow = false
        win.configureCommonSettings()

        win.collectionBehavior = [.canJoinAllSpaces, .stationary]
    }

    func resetState() {
        (contentViewController as? ClipMainViewController)?.resetState()
    }

    func configureWindowSharing() {
        guard let win = window as? ClipWindowView else { return }
        win.configureWindowSharing(
            showDuringScreenShare: PasteUserDefaults.showDuringScreenShare
        )
    }

    func toggleWindow(
        _ frame: NSRect? = nil,
        _ completionHandler: (@MainActor () -> Void)? = nil
    ) {
        if targetVisible {
            dismiss(completionHandler)
        } else {
            show(in: frame)
        }
    }
}

extension ClipMainWindowController {
    func dismiss(_ completionHandler: (@MainActor () -> Void)? = nil) {
        guard targetVisible, let window, window.isVisible else { return }
        targetVisible = false
        animateContent(visible: false) { [weak self] in
            self?.window?.setIsVisible(false)
            if #unavailable(macOS 15.0) {
                AppEnvironment.shared.previousApp?.activate(options: [])
            }
            self?.window?.orderOut(nil)
            PasteDataStore.main.clearDeletionHistory()
            completionHandler?()
        }
    }

    func show(in frame: NSRect?) {
        guard let window else { return }
        targetVisible = true
        let initiallyHidden = !window.isVisible

        if initiallyHidden {
            let screenFrame = frame ?? NSScreen.main?.frame ?? .zero
            AppEnvironment.shared.previousApp =
                NSWorkspace.shared.frontmostApplication
            let visibleFrame = NSRect(
                x: screenFrame.minX,
                y: screenFrame.minY,
                width: screenFrame.width,
                height: Const.defaultHeight
            )
            window.contentViewController?.view.setFrameOrigin(.zero)
            window.setFrame(visibleFrame, display: false)
            window.contentViewController?.view.layoutSubtreeIfNeeded()
        }

        animateContent(visible: true, initiallyHidden: initiallyHidden) { [weak self] in
            self?.suppressSearchFocusRing(false)
        }
        window.makeKeyAndOrderFront(nil)
        if #unavailable(macOS 15.0) {
            NSApp.activate(ignoringOtherApps: true)
        }
    }

    private func animateContent(
        visible: Bool,
        initiallyHidden: Bool = false,
        completion: @escaping @MainActor () -> Void
    ) {
        guard let controller = contentViewController as? ClipMainViewController else {
            completion()
            return
        }
        let view = controller.contentView
        guard let layer = view.layer, let rootLayer = controller.view.layer else {
            completion()
            return
        }
        suppressSearchFocusRing(true)
        slideAnimationGeneration += 1
        let generation = slideAnimationGeneration
        let key = "drawerSlide"
        let startY =
            initiallyHidden
            ? -view.bounds.height : (layer.presentation()?.transform.m42 ?? 0)

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        // 遮罩挂在根视图上，切换材质时仍与内容同步滑动
        if rootLayer.mask == nil {
            let mask = CALayer()
            mask.backgroundColor = NSColor.black.cgColor
            rootLayer.mask = mask
        }
        rootLayer.mask?.frame = view.convert(view.bounds, to: controller.view)
        rootLayer.mask?.cornerRadius = layer.cornerRadius
        CATransaction.setCompletionBlock { [weak self] in
            Task { @MainActor in
                guard let self, generation == self.slideAnimationGeneration else { return }
                completion()
                // Popover 关闭时窗口可能仍在合成，保留退场末帧直到下次显示
                guard visible, generation == self.slideAnimationGeneration else { return }
                CATransaction.begin()
                CATransaction.setDisableActions(true)
                rootLayer.mask = nil
                layer.removeAnimation(forKey: key)
                CATransaction.commit()
            }
        }

        // 仅动画呈现位置，避免文字因实际坐标移出窗口而被裁剪
        let animation = CABasicAnimation(keyPath: "transform.translation.y")
        animation.fromValue = startY
        animation.toValue = visible ? 0 : -view.bounds.height
        animation.duration = visible ? Const.showDuration : Const.hideDuration
        animation.timingFunction = CAMediaTimingFunction(name: .easeOut)
        animation.fillMode = visible ? .both : .forwards
        animation.isRemovedOnCompletion = false
        rootLayer.mask?.add(animation, forKey: key)
        layer.add(animation, forKey: key)
        CATransaction.commit()
    }

    private func suppressSearchFocusRing(_ suppressed: Bool) {
        (contentViewController as? ClipMainViewController)?
            .setSearchFocusRingSuppressed(suppressed)
    }
}

extension ClipMainWindowController: NSWindowDelegate {
    func windowDidResignKey(_: Notification) {
        guard !AppEnvironment.shared.suppressResignKey else { return }
        dismiss()
    }
}
