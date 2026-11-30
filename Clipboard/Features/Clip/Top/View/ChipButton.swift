//
//  ChipButton.swift
//  Clipboard
//
//  Created by crown on 2026/4/9
//

import AppKit
import SnapKit
import SwiftUI

final class ChipButton: NSView, NSTextFieldDelegate {
    let haloInset: CGFloat = 4

    struct Config {
        let chip: CategoryChip
        var isSelected: Bool
        var dotMode: Bool = false
        var size: Size = .regular
        var style: HeaderStyle = .floating
        var isEditing: Bool = false
        var editingName: String = ""
        var editingColorIndex: Int = 0
        var allowsColorCycling: Bool = false
        var action: () -> Void
        var onEdit: (() -> Void)?
        var onDelete: (() -> Void)?
        var onColorChange: ((Int) -> Void)?
        var onEditingNameChange: ((String) -> Void)?
        var onEditingSubmit: (() -> Void)?
        var onEditingCancel: (() -> Void)?
        var onEditingFocusChange: ((Bool) -> Void)?
        var onDrop: ((PasteboardModel) -> Bool)?
    }

    let backgroundLayer = CALayer()
    let stack = NSStackView()
    let iconImageView = NSImageView()
    let dotContainerView = NSView()
    let dotView = NSView()
    let nameField = ChipTextField()
    lazy var clickGestureRecognizer = HeaderClickGestureRecognizer(
        target: self,
        action: #selector(handleClick)
    )
    lazy var dotClickGestureRecognizer = NSClickGestureRecognizer(
        target: self,
        action: #selector(handleDotClick)
    )
    var nameFieldWidthConstraint: Constraint?

    var config: Config
    var isHovering = false
    var isPressed = false {
        didSet { if isPressed != oldValue { updateAppearance(animated: false) } }
    }
    var isDraggingOver = false
    var didHandleEditingCompletion = false
    var helpTextUpdateTask: Task<Void, Never>?

    var isSelected: Bool {
        get { config.isSelected }
        set {
            config.isSelected = newValue
            updateAppearance(animated: true)
        }
    }

    var onWidthChanged: (() -> Void)?

    // MARK: - Init

    init(config: Config) {
        self.config = config
        super.init(frame: .zero)
        setup()
        updateContent()
        updateAppearance(animated: false)
    }

    @available(*, unavailable)
    required init?(coder _: NSCoder) {
        fatalError()
    }

    // MARK: - Mouse

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window == nil { isPressed = false }
    }

    override func mouseEntered(with _: NSEvent) {
        isHovering = true
        updateAppearance(animated: true)
        updateHelpText()
    }

    override func mouseExited(with _: NSEvent) {
        isHovering = false
        updateAppearance(animated: true)
        helpTextUpdateTask?.cancel()
        helpTextUpdateTask = nil
        toolTip = nil
    }

    override func rightMouseDown(with event: NSEvent) {
        guard !config.dotMode, !config.chip.isSystem, !config.isEditing else {
            super.rightMouseDown(with: event)
            return
        }

        let menu = NSMenu()

        menu.addItem(
            makeMenuItem(
                title: String(localized: .rename), action: #selector(handleEditAction), symbolName: "pencil"
            ))
        menu.addItem(
            makeMenuItem(
                title: String(localized: .delete), action: #selector(handleDeleteAction), symbolName: "trash"
            ))

        menu.addItem(.separator())

        let colorItem = NSMenuItem()
        colorItem.view = ChipColorPaletteMenuView(
            currentColorIndex: config.chip.colorIndex,
            onColorChange: { [weak self, weak menu] index in
                menu?.cancelTracking()
                self?.config.onColorChange?(index)
            }
        )
        menu.addItem(colorItem)

        NSMenu.popUpContextMenu(menu, with: event, for: self)
    }

    func makeMenuItem(title: String, action: Selector, symbolName: String) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
        item.target = self
        item.image = NSImage(systemSymbolName: symbolName, accessibilityDescription: nil)
        return item
    }

    @objc func handleClick() {
        guard !config.isEditing else { return }
        // 双击自定义 chip 进入重命名；首次单击已完成选中
        if let event = NSApp.currentEvent, event.clickCount == 2,
            !config.dotMode, !config.chip.isSystem
        {
            config.onEdit?()
            return
        }
        config.action()
    }

    @objc func handleDotClick() {
        guard canCycleColor else { return }
        let nextIndex =
            (config.editingColorIndex + 1) % CategoryChip.palette.count
        updateDotColor(nextIndex)
        config.onColorChange?(nextIndex)
    }

    func updateDotColor(_ colorIndex: Int) {
        guard config.isEditing else { return }
        config.editingColorIndex = min(
            max(colorIndex, 0),
            CategoryChip.palette.count - 1
        )
        configureDot(colorIndex: config.editingColorIndex)
    }

    @objc func handleEditAction() {
        config.onEdit?()
    }

    @objc func handleDeleteAction() {
        config.onDelete?()
    }

    // MARK: - Drag & Drop

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        updateDropOperation(sender)
    }

    override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation {
        updateDropOperation(sender)
    }

    private func updateDropOperation(_ sender: NSDraggingInfo) -> NSDragOperation {
        var operation: NSDragOperation = []
        if !config.isEditing,
            sender.draggingPasteboard.availableType(from: [.pasteboardModel]) != nil
        {
            let allowedOperations = sender.draggingSourceOperationMask
            operation = allowedOperations.contains(.move) ? .move : allowedOperations.intersection(.copy)
        }

        let acceptsDrop = !operation.isEmpty
        if isDraggingOver != acceptsDrop {
            isDraggingOver = acceptsDrop
            updateAppearance(animated: true)
        }

        return operation
    }

    override func draggingExited(_: NSDraggingInfo?) {
        isDraggingOver = false
        updateAppearance(animated: true)
    }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        isDraggingOver = false
        updateAppearance(animated: true)

        guard !config.isEditing else {
            return false
        }

        let pasteboard = sender.draggingPasteboard

        let decoder = JSONDecoder()
        let models = (pasteboard.pasteboardItems ?? []).compactMap { item in
            item.data(forType: .pasteboardModel).flatMap {
                try? decoder.decode(PasteboardModel.self, from: $0)
            }
        }
        guard let onDrop = config.onDrop, !models.isEmpty else {
            return false
        }

        var accepted = false
        for model in models where onDrop(model) {
            accepted = true
        }
        return accepted
    }

}
