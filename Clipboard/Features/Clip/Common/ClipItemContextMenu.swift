//
//  ClipItemContextMenu.swift
//  Clipboard
//
//  Created by crown on 2026/5/8
//
//  剪贴条目右键菜单
//

import AppKit

private final class ClipShareAction: NSObject {
    private let service: NSSharingService
    private let items: [Any]

    init(service: NSSharingService, items: [Any]) {
        self.service = service
        self.items = items
    }

    @objc func shareNow() {
        service.perform(withItems: items)
    }
}

// MARK: - Actionable Protocol

@objc protocol ClipItemMenuActionable: AnyObject {
    func handleClipPaste()
    func handleClipPastePlain()
    func handleClipCopy()
    func handleCreateStack()
    func handleClipEdit()
    func handleClipDelete()
    func handleClipAssignToChip(_ sender: NSMenuItem)
    func handleClipCreateChip()
    func handleClipUnpin()
    func handleClipPreview()
    func handleClipRevealInFinder()
    func handleClipOpenInBrowser()
    func handleClipOpenWithDefaultApp()
}

// MARK: - Default Menu Builder

extension ClipItemMenuActionable where Self: NSObject {
    func buildClipItemMenu(for model: PasteboardModel, pasteTitle: String) -> NSMenu {
        let menu = NSMenu()

        addOpenItems(to: menu, for: model)
        addPasteItems(to: menu, title: pasteTitle)
        let shortcut = HotKeyManager.shared.getHotKey(key: "activate_stack")?.shortcut
        menu.addItem(
            makeMenuItem(
                title: String(localized: .createStack),
                symbol: "square.stack",
                action: #selector(ClipItemMenuActionable.handleCreateStack),
                keyEquivalent: shortcut?.displayKey.lowercased() ?? "",
                modifiers: shortcut?.modifiers ?? []
            ))

        if model.pasteboardType.isText() {
            menu.addItem(
                makeMenuItem(
                    title: String(localized: .edit),
                    symbol: "pencil",
                    action: #selector(ClipItemMenuActionable.handleClipEdit),
                    keyEquivalent: "e",
                    modifiers: .command
                ))
        }

        menu.addItem(
            makeMenuItem(
                title: String(localized: .delete),
                symbol: "trash",
                action: #selector(ClipItemMenuActionable.handleClipDelete),
                keyEquivalent: "\u{08}"
            ))
        menu.addItem(.separator())
        menu.addItem(makePinMenuItem(for: model))
        menu.addItem(.separator())
        menu.addItem(
            makeMenuItem(
                title: String(localized: .preview),
                symbol: "eye",
                action: #selector(ClipItemMenuActionable.handleClipPreview),
                keyEquivalent: " "
            ))

        if let shareItem = makeShareMenuItem(for: model) {
            menu.addItem(shareItem)
        }

        return menu
    }

    private func addOpenItems(to menu: NSMenu, for model: PasteboardModel) {
        if model.type == .file {
            if let filePath = model.cachedFilePaths?.first {
                let fileURL = URL(fileURLWithPath: filePath)
                let appURL = NSWorkspace.shared.urlForApplication(toOpen: fileURL)
                let appName = appURL.flatMap { bundleDisplayName(for: $0) } ?? "App"
                menu.addItem(
                    makeMenuItem(
                        title: String(localized: .openInApp(appName)),
                        symbol: "arrow.up.right.square",
                        action: #selector(ClipItemMenuActionable.handleClipOpenWithDefaultApp)
                    ))
            }
            menu.addItem(
                makeMenuItem(
                    title: String(localized: .showInFinder),
                    symbol: "finder",
                    action: #selector(ClipItemMenuActionable.handleClipRevealInFinder)
                ))
            menu.addItem(.separator())
        } else if model.type == .link {
            let browserURL = NSWorkspace.shared.urlForApplication(
                toOpen: URL(string: "https://")!
            )
            let browserName = browserURL.flatMap { bundleDisplayName(for: $0) } ?? ""
            if !browserName.isEmpty {
                menu.addItem(
                    makeMenuItem(
                        title: String(localized: .openInApp(browserName)),
                        symbol: "arrow.up.right.square",
                        action: #selector(ClipItemMenuActionable.handleClipOpenInBrowser)
                    ))
                menu.addItem(.separator())
            }
        }

    }

    private func addPasteItems(to menu: NSMenu, title: String) {
        menu.addItem(
            makeMenuItem(
                title: title,
                symbol: "doc.on.clipboard",
                action: #selector(ClipItemMenuActionable.handleClipPaste),
                keyEquivalent: "\r"
            ))
        menu.addItem(
            makeMenuItem(
                title: String(localized: .pastePlain),
                symbol: "text.justify.leading",
                action: #selector(ClipItemMenuActionable.handleClipPastePlain),
                keyEquivalent: "\r",
                modifiers: .shift
            ))
        menu.addItem(
            makeMenuItem(
                title: String(localized: .copy),
                symbol: "doc.on.doc",
                action: #selector(ClipItemMenuActionable.handleClipCopy),
                keyEquivalent: "c",
                modifiers: .command
            ))
        menu.addItem(.separator())

    }

    // MARK: - Item Factories

    private func makeShareMenuItem(for model: PasteboardModel) -> NSMenuItem? {
        let items = model.shareableItems
        guard !items.isEmpty else { return nil }
        let services = NSSharingService.sharingServices(forItems: items)
        guard !services.isEmpty else { return nil }

        let parent = NSMenuItem(title: String(localized: .share), action: nil, keyEquivalent: "")
        if #available(macOS 26.0, *) {
            parent.image = NSImage(systemSymbolName: "square.and.arrow.up", accessibilityDescription: nil)
        }

        let submenu = NSMenu()
        for service in services {
            let action = ClipShareAction(service: service, items: items)
            let item = NSMenuItem(
                title: service.menuItemTitle, action: #selector(ClipShareAction.shareNow), keyEquivalent: ""
            )
            item.image = service.image
            if #available(macOS 27.0, *) {
                item.preferredImageVisibility = .visible
            }
            item.target = action
            item.representedObject = action
            submenu.addItem(item)
        }
        parent.submenu = submenu
        return parent
    }

    private func bundleDisplayName(for appURL: URL) -> String? {
        let bundle = Bundle(url: appURL)
        return bundle?.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String
            ?? bundle?.object(forInfoDictionaryKey: "CFBundleName") as? String
    }

    private func makeMenuItem(
        title: String,
        symbol: String?,
        action: Selector,
        keyEquivalent: String = "",
        modifiers: NSEvent.ModifierFlags = []
    ) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: keyEquivalent)
        item.keyEquivalentModifierMask = modifiers
        item.target = self
        if let symbol {
            if #available(macOS 26.0, *) {
                item.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
            }
        }
        return item
    }

    private func makePinMenuItem(for model: PasteboardModel) -> NSMenuItem {
        let parent = NSMenuItem(title: String(localized: .pin), action: nil, keyEquivalent: "")
        if #available(macOS 26.0, *) {
            parent.image = NSImage(systemSymbolName: "pin", accessibilityDescription: nil)
        }

        let submenu = NSMenu()
        let userChips = CategoryChipStore.shared.chips.filter { !$0.isSystem }

        for chip in userChips {
            let chipItem = NSMenuItem(
                title: chip.name,
                action: #selector(ClipItemMenuActionable.handleClipAssignToChip(_:)),
                keyEquivalent: ""
            )
            chipItem.target = self
            chipItem.tag = chip.id
            chipItem.state = model.group == chip.id ? .on : .off
            chipItem.image = clipChipDotImage(colorIndex: chip.colorIndex)
            if #available(macOS 27.0, *) {
                chipItem.preferredImageVisibility = .visible
            }
            submenu.addItem(chipItem)
        }

        let createTagItem = NSMenuItem(
            title: String(localized: .createTag),
            action: #selector(ClipItemMenuActionable.handleClipCreateChip),
            keyEquivalent: ""
        )
        createTagItem.target = self

        if userChips.isEmpty {
            submenu.addItem(createTagItem)
        } else {
            submenu.addItem(.separator())
            if model.group != -1 {
                let unpinItem = NSMenuItem(
                    title: String(localized: .unpin),
                    action: #selector(ClipItemMenuActionable.handleClipUnpin),
                    keyEquivalent: ""
                )
                unpinItem.target = self
                submenu.addItem(unpinItem)
            }
            submenu.addItem(createTagItem)
        }

        parent.submenu = submenu
        return parent
    }
}

// MARK: - Shared Helpers

func clipChipDotImage(colorIndex: Int) -> NSImage {
    CategoryDotRenderer.image(
        colorIndex: colorIndex,
        canvasSize: CategoryDotRenderer.diameter
    )
}
