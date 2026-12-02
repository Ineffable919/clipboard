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
    private var dragActivation: Task<Void, Never>?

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
    func activateAfterDrag(at point: NSPoint) {
        guard targetVisible, let window, window.isVisible, window.frame.contains(point) else { return }
        dragActivation = Task { [weak self] in
            try? await Task.sleep(for: .seconds(1))
            guard let self, !Task.isCancelled, targetVisible, self.window?.isVisible == true else { return }
            dragActivation = nil
            NSApp.activate()
        }
    }

    func cancelDragActivation() {
        dragActivation?.cancel()
        dragActivation = nil
    }

    func dismiss(_ completionHandler: (@MainActor () -> Void)? = nil) {
        guard targetVisible, let window, window.isVisible else { return }
        targetVisible = false
        cancelDragActivation()
        animateContent(visible: false) { [weak self] in
            self?.window?.setIsVisible(false)
            self?.restorePreviousAppIfNeeded()
            self?.window?.orderOut(nil)
            completionHandler?()
        }
    }

    private func restorePreviousAppIfNeeded() {
        let hasOtherKeyOwnWindow = NSApp.windows.contains {
            $0 !== window && $0.isVisible && $0.isKeyWindow
        }
        guard NSApp.isActive, !hasOtherKeyOwnWindow,
            let app = AppEnvironment.shared.previousApp,
            app.bundleIdentifier != Bundle.main.bundleIdentifier
        else { return }
        NSApp.yieldActivation(to: app)
        app.activate(options: [])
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
            NSApp.activate(ignoringOtherApps: true)
        }
        window.makeKeyAndOrderFront(nil)
    }

    private func animateContent(
        visible: Bool,
        initiallyHidden: Bool = false,
        completion: @escaping @MainActor () -> Void
    ) {
        guard let view = window?.contentViewController?.view,
            let layer = view.layer
        else {
            // 无法动画时仍要完成收尾，避免窗口状态与 targetVisible 不一致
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
        layer.removeAnimation(forKey: key)
        CATransaction.setCompletionBlock { [weak self] in
            Task { @MainActor in
                guard let self, generation == self.slideAnimationGeneration
                else { return }
                if visible {
                    self.window?.contentViewController?.view.layer?
                        .removeAnimation(forKey: key)
                }
                completion()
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
        if targetVisible, NSEvent.pressedMouseButtons & 1 != 0 {
            StatusBarController.shared.notePanelHiddenByPress()
        }
        dismiss()
    }
}
