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
        animateDrawer { [weak self] in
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
            window.setFrame(visibleFrame, display: false)
            window.contentViewController?.view.layoutSubtreeIfNeeded()
        }

        animateDrawer(initiallyHidden: initiallyHidden) { [weak self] in
            self?.suppressSearchFocusRing(false)
        }
        window.makeKeyAndOrderFront(nil)
        if #unavailable(macOS 15.0) {
            NSApp.activate(ignoringOtherApps: true)
        }
    }

    private func animateDrawer(
        initiallyHidden: Bool = false,
        completion: @escaping @MainActor () -> Void
    ) {
        guard let controller = contentViewController as? ClipMainViewController,
            let background = controller.effectView.layer,
            let content = controller.contentView.layer
        else {
            completion()
            return
        }

        suppressSearchFocusRing(true)
        slideAnimationGeneration += 1
        let generation = slideAnimationGeneration
        let key = "drawerSlide"
        let hiddenY = -background.bounds.height
        let startY = initiallyHidden ? hiddenY : (content.presentation()?.transform.m42 ?? 0)

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        // 固定毛玻璃的采样区域，只移动圆角遮罩和内部内容。
        let mask = background.mask ?? CALayer()
        mask.frame = background.bounds
        mask.backgroundColor = NSColor.black.cgColor
        mask.cornerRadius = background.cornerRadius
        background.mask = mask

        CATransaction.setCompletionBlock { [weak self] in
            Task { @MainActor in
                guard let self, generation == self.slideAnimationGeneration else { return }
                completion()
                guard generation == self.slideAnimationGeneration else { return }
                CATransaction.begin()
                CATransaction.setDisableActions(true)
                background.mask = nil
                content.removeAnimation(forKey: key)
                CATransaction.commit()
            }
        }

        let animation = CABasicAnimation(keyPath: "transform.translation.y")
        animation.fromValue = startY
        animation.toValue = targetVisible ? 0 : hiddenY
        animation.duration = targetVisible ? Const.showDuration : Const.hideDuration
        animation.timingFunction = CAMediaTimingFunction(name: .easeOut)
        animation.fillMode = .both
        animation.isRemovedOnCompletion = false
        mask.add(animation, forKey: key)
        content.add(animation, forKey: key)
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
