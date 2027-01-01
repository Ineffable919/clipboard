//
//  CardNoteEditor.swift
//  Clipboard
//
//  Created by crown on 2026/12/29
//

import AppKit
import Combine
import SnapKit

/// 卡片标题上的单行备注输入框，仅在编辑期间加入视图层级
///
/// 不用 NSTextField：字段编辑器的横向滚动由 AppKit 异步调整，光标在两端时会被裁掉，
/// 这里由文本视图加裁剪视图组成，每次变化后同步计算并设置滚动位置
@MainActor
final class CardNoteEditor: NSObject, NSTextViewDelegate {
    private let clipView = NSClipView()
    private let textView = NoteTextView()
    private let undo = UndoManager()
    private var widthConstraint: Constraint?
    private var mouseMonitor: Any?
    private var resignSubscription: AnyCancellable?
    private var completion: ((_ note: String?, _ commit: Bool) -> Void)?
    /// 没有备注时预填的类型名，原样保存视为没有备注
    private var defaultText = ""
    /// 进入编辑的那次点击或其后续连点的时间，用于吞掉同一组连点
    private var lastClickTime: TimeInterval = 0
    private let caretMargin: CGFloat = 3
    private var font = NSFont.preferredFont(forTextStyle: .title3) {
        didSet {
            textView.font = font
            textView.typingAttributes[.font] = font
        }
    }

    override init() {
        super.init()
        setup()
    }

    func begin(
        in container: NSView,
        over label: CardLabelView,
        before icon: NSView,
        model: PasteboardModel,
        completion: @escaping (_ note: String?, _ commit: Bool) -> Void
    ) {
        finish(commit: true)
        self.completion = completion
        if let labelFont = label.font, labelFont != font {
            font = labelFont
        }
        defaultText = model.type.string
        lastClickTime = NSApp.currentEvent?.timestamp ?? 0
        textView.placeholder = model.type.string
        textView.string = model.note ?? defaultText

        container.addSubview(clipView)
        // 与标签同高并顶部对齐，居中对齐会因高度差下沉半像素
        clipView.snp.remakeConstraints { make in
            make.leading.equalTo(label).offset(-caretMargin)
            make.top.height.equalTo(label)
            make.trailing.lessThanOrEqualTo(icon.snp.leading).offset(-Const.space4)
            widthConstraint = make.width.equalTo(0).priority(.high).constraint
        }
        updateWidth()
        container.layoutSubtreeIfNeeded()

        clipView.window?.makeFirstResponder(textView)
        textView.setSelectedRange(NSRange(location: (textView.string as NSString).length, length: 0))
        scrollCaretToVisible()
        observeOutside()
    }

    func finish(commit: Bool) {
        guard let completion else { return }
        self.completion = nil

        var note = Self.normalize(textView.string)
        if note == defaultText { note = nil }
        if let mouseMonitor {
            NSEvent.removeMonitor(mouseMonitor)
        }
        mouseMonitor = nil
        resignSubscription = nil
        undo.removeAllActions()
        clipView.removeFromSuperview()
        completion(note, commit)
    }

    func contains(_ windowPoint: NSPoint) -> Bool {
        completion != nil && clipView.bounds.contains(clipView.convert(windowPoint, from: nil))
    }

    // MARK: - NSTextViewDelegate

    func textDidChange(_: Notification) {
        refit()
    }

    func textViewDidChangeSelection(_: Notification) {
        scrollCaretToVisible()
    }

    func textDidEndEditing(_: Notification) {
        finish(commit: true)
    }

    func undoManager(for _: NSTextView) -> UndoManager? {
        undo
    }

    func textView(
        _ textView: NSTextView,
        shouldChangeTextIn _: NSRange,
        replacementString string: String?
    ) -> Bool {
        guard let string, string.contains(where: \.isNewline) else { return true }
        textView.insertText(Self.singleLine(string), replacementRange: textView.selectedRange())
        return false
    }

    func textView(_: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
        switch commandSelector {
        case #selector(NSResponder.insertNewline(_:)), #selector(NSResponder.insertTab(_:)),
            #selector(NSResponder.insertBacktab(_:)):
            finish(commit: true)
            return true
        case #selector(NSResponder.cancelOperation(_:)):
            finish(commit: false)
            return true
        default:
            return false
        }
    }
}

// MARK: - Private

private extension CardNoteEditor {
    static func singleLine(_ text: String) -> String {
        text.split(whereSeparator: \.isNewline).joined(separator: " ")
    }

    static func normalize(_ text: String) -> String? {
        let note = singleLine(text).trimmingCharacters(in: .whitespaces)
        return note.isEmpty ? nil : note
    }

    func setup() {
        clipView.drawsBackground = false
        clipView.documentView = textView

        textView.delegate = self
        textView.font = font
        textView.textColor = .white
        textView.typingAttributes = [.font: font, .foregroundColor: NSColor.white]
        textView.insertionPointColor = .white
        textView.selectedTextAttributes = [
            .backgroundColor: NSColor.white.withAlphaComponent(0.35),
            .foregroundColor: NSColor.white
        ]
        textView.drawsBackground = false
        textView.isRichText = false
        textView.importsGraphics = false
        textView.allowsUndo = true
        textView.isFieldEditor = true
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.isAutomaticDashSubstitutionEnabled = false
        textView.isAutomaticTextReplacementEnabled = false
        textView.isContinuousSpellCheckingEnabled = false
        textView.textContainerInset = NSSize(width: caretMargin, height: 0)
        textView.isHorizontallyResizable = false
        textView.isVerticallyResizable = false
        textView.textContainer?.lineFragmentPadding = 0
        textView.textContainer?.widthTracksTextView = false
        textView.textContainer?.heightTracksTextView = true
        textView.textContainer?.containerSize = NSSize(
            width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude
        )
        textView.onScrollRequest = { [weak self] in self?.scrollCaretToVisible() }
        textView.onMarkedTextChange = { [weak self] in self?.refit() }
        textView.onScrollWheel = { [weak self] event in self?.scroll(with: event) ?? false }
    }

    func refit() {
        updateWidth()
        clipView.superview?.layoutSubtreeIfNeeded()
        scrollCaretToVisible()
    }

    /// 随内容变宽，到上限后在框内滚动
    func updateWidth() {
        let text = textView.string.isEmpty ? textView.placeholder : textView.string
        let width = (text as NSString).size(withAttributes: [.font: font]).width
        widthConstraint?.update(offset: ceil(width) + caretMargin * 2 + 1)
    }

    /// 同步布局后按光标位置设置滚动偏移，光标两侧至少留出 caretMargin
    func scrollCaretToVisible() {
        guard completion != nil, let layoutManager = textView.layoutManager,
            let container = textView.textContainer
        else { return }
        layoutManager.ensureLayout(for: container)

        let visible = clipView.bounds.size
        let used = ceil(layoutManager.usedRect(for: container).width)
        let docWidth = max(visible.width, used + caretMargin * 2 + 1)
        if textView.frame.size != NSSize(width: docWidth, height: visible.height) {
            textView.setFrameSize(NSSize(width: docWidth, height: visible.height))
        }

        let selection = textView.selectedRange()
        let caretX = caretMargin + caretOffset(at: selection.location + selection.length, used: used)
        var originX = clipView.bounds.origin.x
        if caretX - caretMargin < originX {
            originX = caretX - caretMargin
        } else if caretX + caretMargin + 1 > originX + visible.width {
            originX = caretX + caretMargin + 1 - visible.width
        }
        originX = min(max(0, originX), docWidth - visible.width)
        if clipView.bounds.origin != NSPoint(x: originX, y: 0) {
            clipView.setBoundsOrigin(NSPoint(x: originX, y: 0))
        }
    }

    /// 竖向滚动也映射为横向，返回是否已处理
    func scroll(with event: NSEvent) -> Bool {
        let visibleWidth = clipView.bounds.width
        let maxX = textView.frame.width - visibleWidth
        guard maxX > 0 else { return false }
        let deltaX = event.scrollingDeltaX
        let deltaY = event.scrollingDeltaY
        var delta = abs(deltaX) >= abs(deltaY) ? deltaX : deltaY
        if !event.hasPreciseScrollingDeltas { delta *= 10 }
        let originX = min(max(0, clipView.bounds.origin.x - delta), maxX)
        clipView.setBoundsOrigin(NSPoint(x: originX, y: 0))
        return true
    }

    func caretOffset(at index: Int, used: CGFloat) -> CGFloat {
        guard let layoutManager = textView.layoutManager,
            index < (textView.string as NSString).length
        else { return used }
        let glyph = layoutManager.glyphIndexForCharacter(at: index)
        let line = layoutManager.lineFragmentRect(forGlyphAt: glyph, effectiveRange: nil)
        return line.minX + layoutManager.location(forGlyphAt: glyph).x
    }

    /// 点击输入框以外或窗口失去焦点时保存
    func observeOutside() {
        mouseMonitor = NSEvent.addLocalMonitorForEvents(
            matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]
        ) { [weak self] event in
            guard let self else { return event }
            if event.window !== clipView.window || !contains(event.locationInWindow) {
                finish(commit: true)
                return event
            }
            // 双击进入编辑时，第二下不交给输入框选词，保持光标在末尾
            if event.type == .leftMouseDown, event.clickCount > 1,
                event.timestamp - lastClickTime <= NSEvent.doubleClickInterval
            {
                lastClickTime = event.timestamp
                return nil
            }
            return event
        }
        resignSubscription = NotificationCenter.default
            .publisher(for: NSWindow.didResignKeyNotification, object: clipView.window)
            .sink { [weak self] _ in
                self?.finish(commit: true)
            }
    }
}

// MARK: - Views

private final class NoteTextView: NSTextView {
    var placeholder = "" {
        didSet { needsDisplay = true }
    }

    var onScrollRequest: (() -> Void)?
    var onMarkedTextChange: (() -> Void)?
    var onScrollWheel: ((NSEvent) -> Bool)?

    override func scrollWheel(with event: NSEvent) {
        if onScrollWheel?(event) != true {
            super.scrollWheel(with: event)
        }
    }

    override func setMarkedText(_ string: Any, selectedRange: NSRange, replacementRange: NSRange) {
        super.setMarkedText(string, selectedRange: selectedRange, replacementRange: replacementRange)
        onMarkedTextChange?()
    }

    override func unmarkText() {
        super.unmarkText()
        onMarkedTextChange?()
    }

    // 系统滚动只保证光标贴边可见，统一改用自己的计算
    override func scrollRangeToVisible(_: NSRange) {
        onScrollRequest?()
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        guard string.isEmpty, !hasMarkedText(), let font else { return }
        (placeholder as NSString).draw(
            at: textContainerOrigin,
            withAttributes: [
                .font: font,
                .foregroundColor: NSColor.white.withAlphaComponent(0.6)
            ]
        )
    }
}
