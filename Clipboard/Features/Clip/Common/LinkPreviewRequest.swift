//
//  LinkPreviewRequest.swift
//  Clipboard
//
//  Created by crown on 2026/10/13
//

import AppKit

@MainActor
final class LinkPreviewRequest: NSObject {
    private weak var view: NSView?
    private var requestID: UUID?
    private var operation: (@MainActor () async -> Bool)?
    private var failed = false
    private var visibilityObservation: NSKeyValueObservation?
    private var scrollObservation: NSKeyValueObservation?

    init(view: NSView) {
        self.view = view
        super.init()
    }

    deinit {
        MainActor.assumeIsolated {
            cancel()
            NotificationCenter.default.removeObserver(self)
        }
    }

    private var urgent = false

    func load(urgent: Bool = false, _ operation: @escaping @MainActor () async -> Bool) {
        cancel()
        self.urgent = urgent
        self.operation = operation
        updateVisibility()
    }

    func cancel() {
        cancelRequest()
        operation = nil
        failed = false
    }

    private func cancelRequest() {
        if let requestID { LinkPreviewQueue.shared.cancel(requestID) }
        requestID = nil
    }

    func viewDidMoveToWindow() {
        let center = NotificationCenter.default
        center.removeObserver(self)
        visibilityObservation = view?.window?.observe(\.isVisible, options: [.new]) { [weak self] _, _ in
            Task { @MainActor [weak self] in
                self?.updateVisibility()
            }
        }
        scrollObservation = (view?.enclosingScrollView as? AnimatedScrollView)?
            .observe(\.defersLinkPreviews, options: [.new]) { [weak self] _, _ in
                Task { @MainActor [weak self] in
                    self?.updateVisibility()
                }
            }
        if let clipView = view?.enclosingScrollView?.contentView {
            center.addObserver(
                self, selector: #selector(updateVisibility),
                name: NSView.boundsDidChangeNotification, object: clipView)
        }
        updateVisibility()
    }

    private var isVisible: Bool {
        guard let view else { return false }
        return view.window?.isVisible == true && view.bounds.intersects(view.visibleRect)
    }

    private var canStart: Bool {
        isVisible && (view?.enclosingScrollView as? AnimatedScrollView)?.defersLinkPreviews != true
    }

    @objc func updateVisibility() {
        guard isVisible else {
            cancelRequest()
            failed = false
            return
        }
        guard canStart, requestID == nil, !failed, let operation else { return }
        requestID = LinkPreviewQueue.shared.enqueue(urgent: urgent) { [weak self] in
            guard !Task.isCancelled else { return }
            // 排队期间可能开始了键盘滚动，实际执行前再次检查
            guard self?.canStart == true else {
                self?.requestID = nil
                return
            }
            let succeeded = await operation()
            guard !Task.isCancelled else { return }
            if succeeded { self?.operation = nil } else { self?.failed = true }
            self?.requestID = nil
        }
    }
}
