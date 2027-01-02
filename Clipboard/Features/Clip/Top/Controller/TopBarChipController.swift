//
//  TopBarChipController.swift
//  Clipboard
//
//  Created by crown on 2026/4/27
//

import AppKit

@MainActor
final class TopBarChipController {
    // MARK: - Dependencies

    private weak var topVM: TopBarViewModel?
    private weak var chipScrollView: ChipScrollView?
    private weak var dotChipScrollView: ChipScrollView?

    // MARK: - Callbacks

    var onReloadNeeded: (() -> Void)?
    var onFocusRegionChange: ((FocusRegion) -> Void)?
    var onDeactivateSearch: ((() -> Void) -> Void)?

    // MARK: - Init

    init(
        topVM: TopBarViewModel?,
        chipScrollView: ChipScrollView,
        dotChipScrollView: ChipScrollView
    ) {
        self.topVM = topVM
        self.chipScrollView = chipScrollView
        self.dotChipScrollView = dotChipScrollView
    }

    func updateViewModel(_ topVM: TopBarViewModel) {
        self.topVM = topVM
    }

    // MARK: - Chip Reload

    func reloadChips() {
        guard let topVM else { return }

        let chips = topVM.chips()
        let currentId = topVM.getSelectChipId()

        chipScrollView?.reload(
            chips: chips,
            selectedId: currentId,
            dotMode: false,
            creatingChip: topVM.editingNewChip,
            makeConfig: makeChipButtonConfig
        )
        chipScrollView?.onSelectionChanged = { [weak self] id in
            self?.handleChipSelection(id: id)
        }

        dotChipScrollView?.reload(
            chips: chips,
            selectedId: currentId,
            dotMode: true,
            makeConfig: makeChipButtonConfig
        )
        dotChipScrollView?.onSelectionChanged = { [weak self] id in
            self?.handleChipSelection(id: id)
        }

        if topVM.editingNewChip {
            appendNewChipPlaceholder()
        }
    }

    func updateChipSelection() {
        guard let topVM else { return }
        let currentId = topVM.getSelectChipId()
        chipScrollView?.selectedChipId = currentId
        dotChipScrollView?.selectedChipId = currentId
    }

    // MARK: - New Chip Creation

    func startCreatingChip(pinModel: PasteboardModel? = nil) {
        guard let topVM else { return }
        if topVM.editingNewChip {
            commitNewChip()
        }
        if let editingId = topVM.editingChipId {
            commitChipEditing(for: editingId)
        }
        topVM.editingNewChip = true
        topVM.newChipName = String(localized: "untitled")
        topVM.pendingPinModel = pinModel
        appendNewChipPlaceholder()
    }

    private func appendNewChipPlaceholder() {
        guard let topVM else { return }

        let placeholder = CategoryChip(
            id: Int.min,
            name: topVM.newChipName,
            colorIndex: topVM.newChipColorIndex,
            isSystem: false
        )

        let config = ChipButton.Config(
            chip: placeholder,
            isSelected: true,
            dotMode: false,
            style: .mainPanel,
            isEditing: true,
            editingName: topVM.newChipName,
            editingColorIndex: topVM.newChipColorIndex,
            allowsColorCycling: true,
            action: {},
            onEdit: nil,
            onDelete: nil,
            onColorChange: { [weak self] colorIndex in
                self?.topVM?.newChipColorIndex = colorIndex
            },
            onEditingNameChange: { [weak self] text in
                self?.topVM?.newChipName = text
            },
            onEditingSubmit: { [weak self] in
                self?.commitNewChip()
            },
            onEditingCancel: { [weak self] in
                self?.cancelNewChip()
            },
            onEditingFocusChange: { [weak self] focused in
                self?.onFocusRegionChange?(focused ? .chipEditing : .collection)
            }
        )

        chipScrollView?.appendNewChipButton(config: config)
    }

    private func commitNewChip() {
        guard let topVM, topVM.editingNewChip else { return }
        topVM.editingNewChip = false
        topVM.commitNewChipOrCancel(commitIfNonEmpty: true)
        onReloadNeeded?()
        onFocusRegionChange?(.collection)
    }

    private func cancelNewChip() {
        guard let topVM, topVM.editingNewChip else { return }
        topVM.editingNewChip = false
        topVM.commitNewChipOrCancel(commitIfNonEmpty: false)
        onReloadNeeded?()
        onFocusRegionChange?(.collection)
    }

    func handleChipSelection(id: Int) {
        if let topVM {
            if topVM.editingNewChip {
                commitNewChip()
            } else if let editingId = topVM.editingChipId {
                commitChipEditing(for: editingId)
            }
        }
        let selectChip = {
            self.topVM?.setSelectChipId(chip: id)
            self.chipScrollView?.selectedChipId = id
            self.dotChipScrollView?.selectedChipId = id
            self.onReloadNeeded?()
        }
        if let onDeactivateSearch {
            onDeactivateSearch(selectChip)
        } else {
            selectChip()
        }
        onFocusRegionChange?(.collection)
    }

    // MARK: - Chip Editing

    private func startEditingChip(_ chip: CategoryChip) {
        guard !chip.isSystem else { return }
        topVM?.startEditingChip(chip)
        onReloadNeeded?()
    }

    func commitChipEditing(for chipId: Int) {
        guard topVM?.editingChipId == chipId else { return }
        topVM?.commitEditingChip()
        onReloadNeeded?()
    }

    func cancelChipEditing(for chipId: Int) {
        guard topVM?.editingChipId == chipId else { return }
        topVM?.cancelEditingChip()
        onReloadNeeded?()
    }

    private func updateChipColor(_ chip: CategoryChip, colorIndex: Int) {
        topVM?.updateChip(chip, colorIndex: colorIndex)
        onReloadNeeded?()
    }

    private func handleEditingChipFocusChange(for chipId: Int, focused: Bool) {
        guard topVM?.editingChipId == chipId else { return }
        onFocusRegionChange?(focused ? .chipEditing : .collection)
    }

    func commitKeyboardEditing() {
        if let topVM, topVM.editingNewChip {
            commitNewChip()
        } else if let chipId = topVM?.editingChipId {
            commitChipEditing(for: chipId)
        }
    }

    func cancelKeyboardEditing() {
        if let topVM, topVM.editingNewChip {
            cancelNewChip()
        } else if let chipId = topVM?.editingChipId {
            cancelChipEditing(for: chipId)
        }
    }

    // MARK: - Chip Deletion

    private func confirmDeleteChip(_ chip: CategoryChip) {
        guard !chip.isSystem else { return }

        Task { @MainActor [weak self] in
            guard let self else { return }
            let count = await PasteDataStore.main.getCountByGroup(groupId: chip.id)
            if count == 0 {
                topVM?.removeChip(chip)
                onReloadNeeded?()
                return
            }

            guard
                NSAlert.runConfirm(
                    title: String(localized: "deleteChipTitle", defaultValue: "删除『\(chip.name)』？"),
                    message: String(localized: "deleteChipMessage", defaultValue: "删除『\(chip.name)』及其所属内容将无法恢复。")
                )
            else { return }
            topVM?.removeChip(chip)
            onReloadNeeded?()
        }
    }

    // MARK: - Drag & Drop

    private func handleCardsDroppedOnChip(models: [PasteboardModel], chip: CategoryChip) -> Bool {
        topVM?.assignModelsToChip(models, chipId: chip.id, promoteToFirst: chip.isSystem) ?? false
    }

    // MARK: - Config Builder

    func makeChipButtonConfig(
        chip: CategoryChip,
        isSelected: Bool,
        dotMode: Bool
    ) -> ChipButton.Config {
        let isEditing = !dotMode && topVM?.editingChipId == chip.id

        return .init(
            chip: chip,
            isSelected: isSelected,
            dotMode: dotMode,
            style: .mainPanel,
            isEditing: isEditing,
            editingName: isEditing
                ? (topVM?.editingChipName ?? chip.name) : chip.name,
            editingColorIndex: isEditing
                ? (topVM?.editingChipColorIndex ?? chip.colorIndex)
                : chip.colorIndex,
            action: { [weak self] in
                self?.handleChipSelection(id: chip.id)
            },
            onEdit: { [weak self] in
                self?.startEditingChip(chip)
            },
            onDelete: { [weak self] in
                self?.confirmDeleteChip(chip)
            },
            onColorChange: { [weak self] colorIndex in
                self?.updateChipColor(chip, colorIndex: colorIndex)
            },
            onEditingNameChange: { [weak self] text in
                self?.topVM?.editingChipName = text
            },
            onEditingSubmit: { [weak self] in
                self?.commitChipEditing(for: chip.id)
            },
            onEditingCancel: { [weak self] in
                self?.cancelChipEditing(for: chip.id)
            },
            onEditingFocusChange: { [weak self] focused in
                self?.handleEditingChipFocusChange(
                    for: chip.id,
                    focused: focused
                )
            },
            onDrop: { [weak self] models in
                self?.handleCardsDroppedOnChip(models: models, chip: chip) ?? false
            }
        )
    }
}
