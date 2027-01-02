//
//  EditContentView+Actions.swift
//  Clipboard
//
//  Created by crown on 2026/10/6
//

import AppKit

extension EditContentView {
    // MARK: - JSON Actions

    func setLoading(_ loading: Bool) {
        loadingView.isHidden = !loading
        if loading {
            loadingIndicator.startAnimation(nil)
        } else {
            loadingIndicator.stopAnimation(nil)
        }
    }

    func performJSONAction(_ action: JSONToolAction) {
        guard isLoaded, !jsonEditor.isBusy else { return }
        let target = jsonEditor.transformTarget()
        let replacesDocument =
            target.range.location == 0
            && target.range.length == (jsonEditor.currentText as NSString).length
        let width = jsonEditor.preparationWidth
        let knownValidity = replacesDocument ? jsonEditor.knownValidity : nil
        transformTask?.cancel()
        jsonAnalysisTask?.cancel()
        jsonEditor.isBusy = true

        transformTask = Task { @MainActor [weak self] in
            let worker = Task.detached(priority: .userInitiated) {
                do {
                    return try Result<(JSONDocument, Bool), JSONTransformError>.success(
                        JSONDocument.transform(
                            target.text, action: action, entireDocument: replacesDocument,
                            knownValidity: knownValidity, width: width
                        )
                    )
                } catch let error as JSONTransformError {
                    return .failure(error)
                } catch {
                    return .failure(.invalidJSON)
                }
            }
            let result = await withTaskCancellationHandler {
                await worker.value
            } onCancel: {
                worker.cancel()
            }

            guard let self, !Task.isCancelled else { return }
            defer { jsonEditor.isBusy = false }

            switch result {
            case .success((let document, let hasChanges)):
                let changed =
                    hasChanges
                    && jsonEditor.replaceText(
                        document.text, in: target.range, document: document.index,
                        previousText: target.text, preparedText: document.preparedText,
                        knownValidity: document.isValid
                    )
                if !changed {
                    refreshJSONStatistics(knownValidity: replacesDocument ? document.isValid : jsonEditor.knownValidity)
                }
                jsonEditor.scrollToTop()
            case .failure(let error): showJSONError(error)
            }
        }
    }

    private func refreshJSONStatistics(knownValidity: Bool?) {
        if statistics == nil {
            scheduleJSONAnalysis(immediately: true, knownValidity: knownValidity)
        }
        if let validity = jsonEditor.knownValidity {
            statisticsBar.setJSONValid(validity)
        }
    }

    func showJSONError(_ error: JSONTransformError) {
        switch error {
        case .duplicateKey(let key):
            statisticsBar.setError(String(localized: "jsonDuplicateKey", defaultValue: "键命名后出现重复键：\(key)"))
        case .invalidJSON:
            statisticsBar.setError(String(localized: "jsonTransformFailed"))
        case .cancelled:
            scheduleJSONAnalysis(immediately: true, knownValidity: jsonEditor.knownValidity)
        }
    }
}
