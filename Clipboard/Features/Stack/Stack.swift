//
//  Stack.swift
//  Clipboard
//
//  Created by crown on 2026/12/19
//

import AppKit

@MainActor
final class Stack {
    typealias Destination = (session: UUID, index: Int?)

    static let shared = Stack()

    private(set) var session: UUID?
    private(set) var items: [PasteboardModel] = []
    private var removed: [[(offset: Int, element: PasteboardModel)]] = []
    private lazy var panel = StackPanel()
    private var reversed = UserDefaults.standard.bool(forKey: "stackReversed")
    var plain = UserDefaults.standard.bool(forKey: "stackPlain") {
        didSet { UserDefaults.standard.set(plain, forKey: "stackPlain") }
    }

    private init() {}

    func activate() {
        open()
        refresh()
        if !PasteBoard.main.isPaused,
           AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary) {
            KeyboardShortcuts.postCommand(KeyCode.keyC)
        }
    }

    private func open() {
        guard session == nil else { return }
        PasteBoard.main.capturePendingChanges()
        session = UUID()
    }

    func close() {
        session = nil
        items.removeAll()
        removed.removeAll()
        StackKeys.setActive(false)
        panel.dismiss()
    }

    func add(_ models: [PasteboardModel], at position: Int? = nil) {
        open()
        let target = min(position ?? (reversed ? items.count : 0), items.count)
        // 撤销时逐批还原旧列表，插入点也要跨过先还原的卡片。
        if position != nil || !reversed {
            var insertion = target
            for index in removed.indices.reversed() {
                for entry in removed[index].indices {
                    if removed[index][entry].offset < insertion {
                        insertion += 1
                    } else {
                        removed[index][entry].offset += models.count
                    }
                }
            }
        }
        items.insert(contentsOf: models, at: target)
        refresh()
    }

    func reverse() {
        reversed.toggle()
        UserDefaults.standard.set(reversed, forKey: "stackReversed")
        items.reverse()
        var count = items.count
        for index in removed.indices.reversed() {
            count += removed[index].count
            removed[index] = removed[index].reversed().map { (count - 1 - $0.offset, $0.element) }
        }
        refresh()
    }

    func move(from source: Int, to destination: Int) {
        guard items.indices.contains(source), (0...items.count).contains(destination) else { return }
        let model = items.remove(at: source)
        items.insert(model, at: destination > source ? destination - 1 : destination)
        refresh()
    }

    func remove(_ models: [PasteboardModel]) {
        let ids = Set(models.map(ObjectIdentifier.init))
        remove(at: items.indices.filter { ids.contains(ObjectIdentifier(items[$0])) })
    }

    func remove(at indices: [Int], consumed: Bool = false) {
        let matches = indices.map { (offset: $0, element: items[$0]) }
        guard !matches.isEmpty else { return }
        removed.append(matches)
        for entry in matches.reversed() { items.remove(at: entry.offset) }
        if consumed && items.isEmpty { close() } else { refresh() }
    }

    func undo() {
        guard let batch = removed.popLast() else { return }
        for entry in batch { items.insert(entry.element, at: min(entry.offset, items.count)) }
        refresh()
    }

    func pasteNext() {
        if !items.isEmpty { paste(at: [0]) }
    }

    func pasteAll() {
        paste(at: Array(items.indices))
    }

    func paste(at indices: [Int]) {
        guard !indices.isEmpty, NSApp.modalWindow == nil else { return }
        let models = indices.map { items[$0] }
        guard AXIsProcessTrusted() else {
            ClipActionService.shared.requestAccessibilityPermission {
                if PasteBoard.main.writeStack(models, plain: plain) {
                    HUDManager.shared.showCopySucceeded()
                }
            }
            return
        }
        guard PasteBoard.main.writeStack(models, plain: plain) else { return }
        guard KeyboardShortcuts.postCommand(KeyCode.keyV) else { return }
        SoundManager.shared.play(.paste)
        remove(at: indices, consumed: true)
    }

    private func refresh() {
        StackKeys.setActive(!items.isEmpty)
        panel.show(items, canUndo: !removed.isEmpty)
    }
}
