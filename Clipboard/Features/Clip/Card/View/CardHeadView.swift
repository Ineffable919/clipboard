//
//  CardHeadView.swift
//  Clipboard
//
//  Created by crown on 2026/4/11
//

import AppKit
import Combine
import SnapKit

final class CardHeadView: NSView {
    private var iconLoadTask: Task<Void, Never>?
    private var colorSubscription: AnyCancellable?
    private var iconSubscription: AnyCancellable?
    private lazy var noteEditor = CardNoteEditor()

    // MARK: - Subviews

    private lazy var backgroundView: NSView = {
        let view = NSView()
        view.wantsLayer = true
        return view
    }()

    private lazy var typeLabel: CardLabelView = {
        let field = CardLabelView()
        field.textColor = .white
        field.font = .systemFont(
            ofSize: NSFont.preferredFont(forTextStyle: .title3).pointSize, weight: .medium
        )
        field.lineBreakMode = .byTruncatingTail
        field.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        return field
    }()

    private lazy var timestampLabel: CardLabelView = {
        let field = CardLabelView()
        field.font = .systemFont(ofSize: NSFont.systemFontSize)
        field.textColor = NSColor.white.withAlphaComponent(0.85)
        field.lineBreakMode = .byTruncatingTail
        return field
    }()

    private lazy var textStack: NSStackView = {
        let stack = NSStackView(views: [typeLabel, timestampLabel])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 2
        stack.distribution = .fill
        return stack
    }()

    private lazy var iconView: NSImageView = {
        let view = NSImageView()
        view.imageScaling = .scaleProportionallyUpOrDown
        view.isHidden = true
        return view
    }()

    // MARK: - Init

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setup()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setup()
    }

    // MARK: - Note

    func isTitle(at windowPoint: NSPoint) -> Bool {
        let frame = typeLabel.convert(typeLabel.bounds, to: nil)
        return frame.insetBy(dx: -Const.space4, dy: -Const.space2).contains(windowPoint)
    }

    func isNoteField(at windowPoint: NSPoint) -> Bool {
        noteEditor.contains(windowPoint)
    }

    func beginNoteEditing(
        for model: PasteboardModel,
        completion: @escaping (_ note: String?, _ commit: Bool) -> Void
    ) {
        let previousTip = typeLabel.truncationToolTip
        typeLabel.truncationToolTip = nil
        withoutAnimation { typeLabel.alphaValue = 0 }
        noteEditor.begin(
            in: backgroundView,
            over: typeLabel,
            before: iconView,
            model: model
        ) { [weak self] note, commit in
            if let self {
                typeLabel.truncationToolTip = commit ? note : previousTip
                withoutAnimation {
                    if commit {
                        typeLabel.stringValue = note ?? model.type.string
                    }
                    typeLabel.alphaValue = 1
                    // 与输入框移除在同一帧完成新标题的绘制
                    backgroundView.layoutSubtreeIfNeeded()
                }
            }
            completion(note, commit)
        }
    }

    /// 标签自管图层，属性变化带隐式动画会导致闪烁
    private func withoutAnimation(_ changes: () -> Void) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        changes()
        CATransaction.commit()
    }

    func endNoteEditing() {
        noteEditor.finish(commit: true)
    }

    // MARK: - Configure

    func configure(with model: PasteboardModel) {
        let isDefault = model.group == -1
        iconSubscription = nil

        let color = AppColorService.shared.color(for: model)
        backgroundView.layer?.backgroundColor = color.cgColor
        colorSubscription = AppColorService.shared.changes.sink { [weak self, weak model] name in
            guard let self, let model, model.appName == name else { return }
            backgroundView.layer?.backgroundColor = AppColorService.shared.color(for: model).cgColor
        }

        typeLabel.stringValue = model.note ?? model.type.string
        typeLabel.truncationToolTip = model.note

        timestampLabel.isHidden = !isDefault
        if isDefault {
            timestampLabel.stringValue = model.timestamp.timeAgo(
                relativeTo: TimeManager.shared.currentTime
            )
        }

        iconView.isHidden = !isDefault
        if isDefault {
            iconSubscription = AppIconCache.shared.changes.sink { [weak self, weak model] id in
                guard let self, let model, model.appID == id else { return }
                iconLoadTask?.cancel()
                iconView.image = AppIconCache.shared.getCachedIcon(forAppID: id)
            }
            iconView.image = AppIconCache.shared.getCachedIcon(forAppID: model.appID, path: model.appPath)
            iconLoadTask?.cancel()
            iconLoadTask = Task { @MainActor [weak self] in
                let icon = await AppIconCache.shared.loadIcon(forAppID: model.appID, path: model.appPath)
                guard !Task.isCancelled else { return }
                self?.iconView.image = icon
            }
        }
    }

    func reset() {
        endNoteEditing()
        typeLabel.truncationToolTip = nil
        colorSubscription = nil
        iconSubscription = nil
        iconLoadTask?.cancel()
        iconLoadTask = nil
        iconView.image = nil
        typeLabel.stringValue = ""
        timestampLabel.stringValue = ""
        backgroundView.layer?.backgroundColor = nil
    }

    func refreshTimestamp(for model: PasteboardModel) {
        guard model.group == -1 else { return }
        timestampLabel.stringValue = model.timestamp.timeAgo(
            relativeTo: TimeManager.shared.currentTime
        )
    }
}

// MARK: - Private

private extension CardHeadView {
    func setup() {
        wantsLayer = true
        layer?.masksToBounds = true
        layer?.backgroundColor = .clear

        addSubview(backgroundView)
        backgroundView.addSubview(textStack)
        backgroundView.addSubview(iconView)

        backgroundView.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }

        iconView.snp.makeConstraints { make in
            make.trailing.equalToSuperview().offset(15)
            make.centerY.equalToSuperview()
            make.width.height.equalTo(Const.iconSize)
        }

        textStack.snp.makeConstraints { make in
            make.leading.equalToSuperview().offset(Const.space10)
            make.trailing.lessThanOrEqualTo(iconView.snp.leading).offset(-Const.space8)
            make.centerY.equalToSuperview()
        }
    }
}
