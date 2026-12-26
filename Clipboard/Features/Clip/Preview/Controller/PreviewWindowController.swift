//
//  PreviewWindowController.swift
//  Clipboard
//
//  Created by crown on 2026/12/26
//
//  从 Popover 拖出的独立预览窗口
//

import AppKit
import Carbon
import SnapKit

final class PreviewWindowController: NSWindowController, NSWindowDelegate {
    private static var openControllers: Set<PreviewWindowController> = []

    private let previewVC: ClipPreviewController

    init(content: ClipPreviewController, frame: NSRect) {
        previewVC = content
        let minSize = NSSize(width: Const.minPreviewWidth, height: Const.minPreviewHeight)
        let size = NSSize(width: max(frame.width, minSize.width), height: max(frame.height, minSize.height))
        let panel = PreviewPanel(
            contentRect: NSRect(x: frame.minX, y: frame.maxY - size.height, width: size.width, height: size.height),
            styleMask: [.titled, .closable, .resizable, .nonactivatingPanel, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        super.init(window: panel)

        panel.configureCommonSettings()
        panel.title = content.model?.type.string ?? ""
        panel.contentMinSize = minSize
        panel.delegate = self

        let background = NSVisualEffectView()
        background.material = .popover
        background.state = .active
        panel.contentView = background
        background.addSubview(previewVC.view)
        previewVC.view.snp.makeConstraints { $0.edges.equalToSuperview() }
        previewVC.fillWindow()
        previewVC.onSizeChange = nil
        previewVC.onContentInteraction = nil
        previewVC.onDismiss = { [weak panel] in panel?.close() }
        previewVC.onDrag = { [weak panel] in panel?.drag() }

        Self.openControllers.insert(self)
    }

    @available(*, unavailable)
    required init?(coder _: NSCoder) {
        fatalError()
    }

    func bindActions(
        onPinToChip: ((PasteboardModel, Int) -> Void)?,
        onUnpin: ((PasteboardModel) -> Void)?,
        onCreateChip: ((PasteboardModel) -> Void)?
    ) {
        previewVC.onPinToChip = onPinToChip
        previewVC.onUnpin = onUnpin
        previewVC.onCreateChip = { model in
            // 新建标签的输入框在主面板上，需要先唤起
            if !WindowManager.shared.isVisible {
                WindowManager.shared.toggleWindow()
            }
            onCreateChip?(model)
        }
    }

    /// 取得 key 后主面板按失焦逻辑收起，随后窗口跟随鼠标
    func drag() {
        window?.makeKeyAndOrderFront(nil)
        (window as? PreviewPanel)?.drag()
    }

    static func configureWindowSharing() {
        for controller in openControllers {
            (controller.window as? PreviewPanel)?.configureWindowSharing(
                showDuringScreenShare: PasteUserDefaults.showDuringScreenShare
            )
        }
    }

    func windowWillClose(_: Notification) {
        previewVC.cleanup()
        Self.openControllers.remove(self)
    }
}

// MARK: - PreviewPanel

private final class PreviewPanel: ClipWindowView {
    func drag() {
        guard NSEvent.pressedMouseButtons & 1 != 0 else { return }
        let start = NSEvent.mouseLocation
        let origin = frame.origin
        trackEvents(
            matching: [.leftMouseDragged, .leftMouseUp], timeout: NSEvent.foreverDuration, mode: .eventTracking
        ) { event, stop in
            guard let event, event.type == .leftMouseDragged else {
                stop.pointee = true
                return
            }
            let location = NSEvent.mouseLocation
            self.setFrameOrigin(NSPoint(x: origin.x + location.x - start.x, y: origin.y + location.y - start.y))
        }
    }

    override func sendEvent(_ event: NSEvent) {
        // 网页和文本视图会吞掉 Esc，在分发前处理
        if event.type == .keyDown, Int(event.keyCode) == kVK_Escape {
            close()
            return
        }
        super.sendEvent(event)
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if event.modifierFlags.intersection(.deviceIndependentFlagsMask) == .command,
            event.charactersIgnoringModifiers?.lowercased() == "w"
        {
            close()
            return true
        }
        return super.performKeyEquivalent(with: event)
    }
}
