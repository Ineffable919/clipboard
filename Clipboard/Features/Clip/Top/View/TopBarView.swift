//
//  TopBarView.swift
//  Clipboard
//
//  Created by crown on 2026/4/9
//

import AppKit
import Combine
import SnapKit

final class TopBarView: NSView {
    private let chipRowHeight: CGFloat = 44
    let pauseBtn = TopBarIconButton(symbolName: "pause.circle", style: .mainPanel)
    let undoBtn = TopBarIconButton(symbolName: "arrow.uturn.backward", style: .mainPanel)
    let leadingControls = NSStackView()
    private let settingBtn = TopBarIconButton(symbolName: "ellipsis", style: .mainPanel)

    let defaultRow = NSStackView()
    let searchIconBtn = TopBarIconButton(symbolName: "magnifyingglass", style: .mainPanel)
    let chipScrollView = ChipScrollView()
    let addChipBtn = TopBarIconButton(symbolName: "plus", style: .mainPanel)

    // MARK: - 搜索模式行

    let searchRow = NSStackView()
    let searchField = SearchField()
    let dotChipScrollView = ChipScrollView()

    // MARK: - Popover

    var filterPopover: FilterPopover?
    /// 已完全关闭、可直接复用的弹窗；内容视图常驻各自窗口，避免每次开关重建窗口与约束
    var idlePopovers: [FilterPopover] = []
    enum CloseTarget {
        case search
        case clickedView
    }

    var closeTarget: CloseTarget?
    var popoverMouseMonitor: Any?

    // MARK: - Callbacks

    var onFocusRegionChange: ((FocusRegion) -> Void)?

    // MARK: - State

    private(set) var isSearching = false
    private(set) var topVM: TopBarViewModel?
    var cancellables = Set<AnyCancellable>()
    private var searchFieldWidth = Const.searchFieldMinWidth
    private var searchFieldWidthConstraint: Constraint?
    var modeAnimationGeneration = 0
    var modeShowsSearch = false
    var modeChipLayers: [ModeChipLayer] = []
    var modeClips: [ModeClip] = []
    var modeHiddenViews: [NSView] = []

    lazy var chipController = TopBarChipController(
        topVM: topVM,
        chipScrollView: chipScrollView,
        dotChipScrollView: dotChipScrollView
    )

    // MARK: - Init

    override init(frame: NSRect) {
        super.init(frame: frame)
        setup()
    }

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        if searchField.layer?.animation(forKey: "modeWidth") != nil { applyMode() }
        updateSearchFieldWidth()
        updateChipWidths()
    }

    @available(*, unavailable)
    required init?(coder _: NSCoder) {
        fatalError()
    }

    // MARK: - Public API

    func configure(topVM: TopBarViewModel) {
        self.topVM = topVM

        SourceAppCache.shared.changes.sink { [weak self] in
            guard let self, isSearching, !searchField.text.isEmpty else { return }
            searchField.showSuggestions()
        }.store(in: &cancellables)

        chipController.updateViewModel(topVM)
        chipController.onReloadNeeded = { [weak self] in
            self?.chipController.reloadChips()
        }
        chipController.onFocusRegionChange = { [weak self] region in
            self?.onFocusRegionChange?(region)
        }
        chipController.onDeactivateSearch = { [weak self] selectChip in
            self?.deactivateSearch(beforeTransition: selectChip)
        }
        reloadChips()
        setupTokenSync()
    }

    // MARK: - Setup

    private func setup() {
        wantsLayer = true
        translatesAutoresizingMaskIntoConstraints = false

        setupDefaultRow()
        setupSearchRow()
        setupSettingBtn()
        setupPauseBtn()
        setupLeadingControls()
        layoutRows()
        updateChipWidths()
        applyMode()
        observeUpdateBadge()
    }

    private func setupDefaultRow() {
        defaultRow.wantsLayer = true
        defaultRow.orientation = .horizontal
        defaultRow.spacing = Const.space12
        defaultRow.alignment = .centerY
        defaultRow.distribution = .fill
        defaultRow.setHuggingPriority(.required, for: .horizontal)
        defaultRow.setClippingResistancePriority(.defaultLow, for: .horizontal)
        addSubview(defaultRow)

        searchIconBtn.action = { [weak self] in self?.activateSearch() }
        searchIconBtn.toolTip = String(localized: "searchShortcutTooltip")
        addChipBtn.action = { [weak self] in
            self?.chipController.startCreatingChip()
        }

        chipScrollView.setContentHuggingPriority(.required, for: .horizontal)
        chipScrollView.setContentCompressionResistancePriority(
            .defaultLow,
            for: .horizontal
        )

        defaultRow.addArrangedSubview(searchIconBtn)
        defaultRow.addArrangedSubview(chipScrollView)
        defaultRow.addArrangedSubview(addChipBtn)
    }

    private func setupSearchRow() {
        searchRow.wantsLayer = true
        searchRow.clipsToBounds = false
        searchRow.orientation = .horizontal
        searchRow.spacing = Const.space8
        searchRow.alignment = .centerY
        searchRow.setClippingResistancePriority(.defaultLow, for: .horizontal)
        addSubview(searchRow)

        searchField.placeholderString = String(localized: "search")
        searchField.snp.makeConstraints { make in
            searchFieldWidthConstraint = make.width.equalTo(searchFieldWidth).constraint
            make.height.equalTo(32)
        }

        searchField.onResignFirstResponder = { [weak self] in
            guard let self, let topVM else { return }

            if filterPopover?.isShown == true {
                return
            }

            if isSearching, !topVM.hasInput {
                deactivateSearch()
            }
        }

        searchField.onQueryChanged = { [weak self] query in
            self?.topVM?.applyInputQuery(query)
        }

        searchField.onSuggestionsNeeded = { [weak self] query in
            try await self?.buildSuggestions(query: query) ?? []
        }

        searchField.onSuggestionSelected = { [weak self] item in
            self?.handleSuggestionSelected(item)
        }

        searchField.onFilterButtonTapped = { [weak self] in
            self?.togglePopover()
        }

        dotChipScrollView.setContentHuggingPriority(.required, for: .horizontal)
        dotChipScrollView.setContentCompressionResistancePriority(
            .defaultLow,
            for: .horizontal
        )

        searchRow.addArrangedSubview(searchField)
        searchRow.addArrangedSubview(dotChipScrollView)
    }

    private func setupSettingBtn() {
        settingBtn.action = { [weak self] in self?.showSettingsMenu() }
        addSubview(settingBtn)
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        let result = super.hitTest(point)
        if result === settingBtn || result?.isDescendant(of: settingBtn) == true { return result }
        if result === pauseBtn || result?.isDescendant(of: pauseBtn) == true { return result }
        if result === undoBtn || result?.isDescendant(of: undoBtn) == true { return result }
        return modeHitTest(point, fallback: result)
    }

    // MARK: - Update Badge

    private func observeUpdateBadge() {
        withObservationTracking {
            settingBtn.showBadge = UpdateManager.shared.hasUpdate
        } onChange: { [weak self] in
            Task { @MainActor [weak self] in
                self?.observeUpdateBadge()
            }
        }
    }

    // MARK: - Settings Menu

    private func showSettingsMenu() {
        let builder = TopBarMenuBuilder(target: self, topVM: topVM)
        let menu = builder.buildSettingsMenu()
        if let event = NSApp.currentEvent {
            NSMenu.popUpContextMenu(menu, with: event, for: settingBtn)
        }
    }

    // MARK: - Layout

    private func layoutRows() {
        leadingControls.snp.makeConstraints { make in
            make.leading.equalToSuperview().offset(Const.space16)
            make.centerY.equalToSuperview()
        }

        settingBtn.snp.makeConstraints { make in
            make.trailing.equalToSuperview().offset(-Const.space16)
            make.centerY.equalToSuperview()
        }

        defaultRow.snp.makeConstraints { make in
            make.centerX.equalToSuperview()
            make.leading.greaterThanOrEqualTo(leadingControls.snp.trailing).offset(Const.space12)
            make.trailing.lessThanOrEqualTo(settingBtn.snp.leading).offset(
                -Const.space12
            )
            make.top.equalToSuperview().offset(Const.space12)
        }

        searchField.snp.makeConstraints { make in
            make.centerX.equalTo(snp.centerX)
        }

        searchRow.snp.makeConstraints { make in
            make.trailing.equalTo(settingBtn.snp.leading).offset(-Const.space12)
            make.top.equalToSuperview().offset(Const.space10)
        }
    }

    private func updateSearchFieldWidth() {
        guard let screenWidth = window?.frame.width, screenWidth > 0 else { return }

        let width = min(
            max(
                screenWidth * Const.searchFieldScreenWidthRatio,
                Const.searchFieldMinWidth
            ),
            Const.searchFieldMaxWidth
        )
        guard width != searchFieldWidth else { return }

        searchFieldWidth = width
        searchFieldWidthConstraint?.update(offset: width)
        updateChipWidths()
    }

    // MARK: - 模式切换

    func activateSearch() {
        guard !isSearching else { return }
        updateSearchFieldWidth()
        isSearching = true
        applyMode(animated: true)
        prepareFilterPopover()
        if !searchField.isFirstResponder {
            window?.makeFirstResponder(searchField.tokenTextView)
        }
        onFocusRegionChange?(.search)
    }

    func activateSearch(with character: String) {
        activateSearch()
        if !searchField.isFirstResponder {
            window?.makeFirstResponder(searchField.tokenTextView)
        }
        searchField.appendText(character)
    }

    func deactivateSearch(beforeTransition: () -> Void = {}) {
        guard isSearching else { return beforeTransition() }
        isSearching = false
        if searchField.isFirstResponder { window?.makeFirstResponder(nil) }
        searchField.hideSuggestions()
        searchField.clearAllContent()
        topVM?.clearInput()
        beforeTransition()
        applyMode(animated: true)
    }

}

extension TopBarView {
    func updateChipWidths() {
        let rightInset = Const.space16 + settingBtn.fittingSize.width + Const.space12
        let leftInset = Const.space16 + leadingControls.fittingSize.width + Const.space12
        let controlsWidth =
            searchIconBtn.fittingSize.width + addChipBtn.fittingSize.width
            + 2 * Const.space12
        // 默认行居中，可用宽度取决于较宽的一侧
        let sideInset = max(leftInset, rightInset)
        chipScrollView.maximumWidth = max(0, bounds.width - 2 * sideInset - controlsWidth)
        dotChipScrollView.maximumWidth = max(
            0,
            (bounds.width - searchFieldWidth) / 2 - rightInset - Const.space8
        )
    }
}
