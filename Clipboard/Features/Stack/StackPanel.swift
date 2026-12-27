//
//  StackPanel.swift
//  Clipboard
//
//  Created by crown on 2026/12/19
//

import AppKit
import SnapKit

final class StackPanel: NSPanel {
    private let scroll = NSScrollView()
    private let list = StackList()
    private let undoButton = TopBarIconButton(
        symbolName: "arrow.uturn.backward", pointSize: 13, style: .mainPanel, diameter: 28
    )
    private let moreButton = TopBarIconButton(symbolName: "ellipsis", pointSize: 13, style: .mainPanel, diameter: 28)
    private var opening: Task<Void, Never>?
    private var canUndo = false
    private let empty = NSTextField(wrappingLabelWithString: String(localized: .stackEmpty))
    private let margin: CGFloat = 24
    private let width: CGFloat = 240
    private let header: CGFloat = 52
    private let inset: CGFloat = 16
    private let stack = Stack.shared

    init() {
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        isReleasedWhenClosed = false
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        hidesOnDeactivate = false
        animationBehavior = .documentWindow
        level = .statusBar
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        isMovableByWindowBackground = true
        let root = makeBackground()
        setupHeader(in: root)
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.scrollerStyle = .overlay
        scroll.autohidesScrollers = true
        scroll.documentView = list
        root.addSubview(scroll)
        scroll.snp.makeConstraints { make in
            make.top.equalTo(header - 6)
            make.horizontalEdges.equalToSuperview()
            make.bottom.equalToSuperview()
        }
        empty.alignment = .center
        empty.textColor = .secondaryLabelColor
        empty.font = .systemFont(ofSize: 13)
        list.addSubview(empty)
        empty.snp.makeConstraints { make in
            make.centerX.equalToSuperview()
            make.centerY.equalTo(list.snp.top).offset(22.5)
            make.width.equalToSuperview()
        }
    }

    private func makeBackground() -> NSView {
        let canvas = NSView()
        contentView = canvas
        let root = NSView()
        let background = NSView()
        canvas.addSubview(background)
        background.snp.makeConstraints { $0.edges.equalToSuperview().inset(margin) }
        background.shadow = NSShadow()
        background.wantsLayer = true
        background.layer?.shadowColor = NSColor.black.cgColor
        background.layer?.shadowOpacity = 0.10
        background.layer?.shadowRadius = 12
        background.layer?.shadowOffset = CGSize(width: 0, height: -4)
        if #available(macOS 26, *) {
            let glass = NSGlassEffectView()
            glass.cornerRadius = 26
            glass.contentView = root
            background.addSubview(glass)
            glass.snp.makeConstraints { $0.edges.equalToSuperview() }
            return root
        }
        let tint = NSBox()
        tint.boxType = .custom
        tint.borderWidth = 0
        tint.fillColor = NSColor(name: nil) { appearance in
            let dark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            let white: CGFloat = dark ? 0.18 : 236 / 255
            return NSColor(srgbRed: white, green: white, blue: white, alpha: 1)
        }
        root.wantsLayer = true
        root.layer?.cornerRadius = 26
        root.layer?.borderWidth = 0.5
        root.layer?.borderColor = NSColor.black.withAlphaComponent(0.085).cgColor
        root.layer?.cornerCurve = .continuous
        root.layer?.masksToBounds = true
        root.addSubview(tint)
        tint.snp.makeConstraints { $0.edges.equalToSuperview() }
        background.addSubview(root)
        root.snp.makeConstraints { $0.edges.equalToSuperview() }
        return root
    }

    private func setupHeader(in root: NSView) {
        let icon = NSImageView()
        icon.image = NSImage(named: "Status")
        icon.alphaValue = 0.86
        icon.imageScaling = .scaleProportionallyUpOrDown
        icon.contentTintColor = .textColor
        let title = NSTextField(labelWithString: String(localized: .stackTitle))
        title.textColor = .textColor
        title.alphaValue = 0.86
        title.font = .systemFont(ofSize: 15, weight: .medium)
        root.addSubview(icon)
        root.addSubview(title)
        icon.snp.makeConstraints { make in
            make.leading.equalTo(inset - 2)
            make.centerY.equalTo(root.snp.top).offset(header / 2)
            make.size.equalTo(19)
        }
        title.snp.makeConstraints { make in
            make.leading.equalTo(icon.snp.trailing).offset(5)
            make.centerY.equalTo(icon)
        }
        func button(_ view: TopBarIconButton, _ label: LocalizedStringResource, _ offset: Int) {
            view.toolTip = String(localized: label)
            view.setAccessibilityElement(true)
            view.setAccessibilityRole(.button)
            view.setAccessibilityLabel(String(localized: label))
            root.addSubview(view)
            view.snp.makeConstraints { make in
                make.trailing.equalTo(-offset)
                make.centerY.equalTo(icon)
            }
        }
        let closeButton = TopBarIconButton(symbolName: "xmark", pointSize: 13, style: .mainPanel, diameter: 28)
        button(undoButton, .stackUndo, 76)
        button(moreButton, .more, 44)
        button(closeButton, .close, 12)
        undoButton.action = { [weak self] in self?.stack.undo() }
        moreButton.action = { [weak self] in self?.options() }
        closeButton.action = { [weak self] in self?.stack.close() }
    }

    func show(_ items: [PasteboardModel], canUndo: Bool) {
        opening?.cancel()
        opening = nil
        self.canUndo = canUndo
        let motion = !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        if !isVisible, motion, !items.isEmpty {
            empty.alphaValue = 1
            resize(contentHeight: list.update([], animated: false), animated: false)
            opening = Task { [weak self] in
                do { try await Task.sleep(for: .milliseconds(20)) } catch { return }
                guard let self else { return }
                self.opening = nil
                self.expand(items)
            }
        } else {
            empty.alphaValue = items.isEmpty ? 1 : 0
            let animated = isVisible && motion
            let height = list.update(items, animated: animated)
            resize(contentHeight: height, animated: animated)
        }
    }

    private func expand(_ items: [PasteboardModel]) {
        let height = list.update(items, animated: false)
        list.scroll(.zero)
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.14
            empty.animator().alphaValue = 0
        }
        resize(contentHeight: height, animated: true, expanding: true)
    }

    func resize(contentHeight: CGFloat, animated: Bool, expanding: Bool = false) {
        let saved = UserDefaults.standard.string(forKey: "stackPosition").map(NSPointFromString)
        let position = isVisible ? NSPoint(x: frame.minX + margin, y: frame.maxY - margin) : saved
        let display = NSScreen.screens.first { $0.frame.contains(position ?? NSEvent.mouseLocation) } ?? NSScreen.main
        guard let screenFrame = display?.visibleFrame else { return }
        let height = min(contentHeight + header + inset, screenFrame.height * 0.70)
        let top = min(position?.y ?? screenFrame.maxY - 32, screenFrame.maxY)
        let preferred = position?.x ?? screenFrame.maxX - width - 32
        let left = max(screenFrame.minX, min(preferred, screenFrame.maxX - width))
        let rect = NSRect(x: left, y: max(top - height, screenFrame.minY), width: width, height: height)
        let windowFrame = rect.insetBy(dx: -margin, dy: -margin)
        if canUndo { undoButton.isHidden = false }
        if animated {
            NSAnimationContext.runAnimationGroup { context in
                if expanding {
                    context.duration = 0.30
                    context.timingFunction = CAMediaTimingFunction(controlPoints: 0.2, 0.65, 0.32, 1)
                } else {
                    StackList.configureMotion(context)
                }
                animator().setFrame(windowFrame, display: true)
                undoButton.animator().alphaValue = canUndo ? 1 : 0
            } completionHandler: { [weak self] in
                Task { @MainActor in
                    guard let self, !self.canUndo else { return }
                    self.undoButton.isHidden = true
                }
            }
        } else {
            setFrame(windowFrame, display: true)
            undoButton.isHidden = !canUndo
            undoButton.alphaValue = canUndo ? 1 : 0
        }
        if expanding {
            list.animateEntrance(visibleHeight: height - header + 6)
        }
        if !isVisible {
            orderFrontRegardless()
        }
    }

    func dismiss() {
        opening?.cancel()
        opening = nil
        let position = NSPoint(x: frame.minX + margin, y: frame.maxY - margin)
        UserDefaults.standard.set(NSStringFromPoint(position), forKey: "stackPosition")
        orderOut(nil)
        list.reset()
    }

    @objc private func reverseItems() { stack.reverse() }
    @objc private func togglePlain() { stack.plain.toggle() }
    @objc private func pasteAll() { stack.pasteAll() }

    private func options() {
        let menu = NSMenu()
        menu.autoenablesItems = false
        let all = menu.addItem(
            withTitle: String(localized: .stackPasteAll), action: #selector(pasteAll), keyEquivalent: "v"
        )
        all.keyEquivalentModifierMask = [.control, .option, .command]
        all.isEnabled = !stack.items.isEmpty
        let reverse = menu.addItem(
            withTitle: String(localized: .stackReverse), action: #selector(reverseItems), keyEquivalent: ""
        )
        reverse.isEnabled = stack.items.count > 1
        menu.addItem(.separator())
        let plain = menu.addItem(
            withTitle: String(localized: .pastePlain), action: #selector(togglePlain), keyEquivalent: ""
        )
        plain.state = stack.plain ? .on : .off
        for item in menu.items where !item.isSeparatorItem { item.target = self }
        moreButton.isActive = true
        let point = NSPoint(x: moreButton.bounds.minX, y: moreButton.bounds.minY - 4)
        menu.popUp(positioning: nil, at: point, in: moreButton)
        moreButton.isActive = false
    }
}
