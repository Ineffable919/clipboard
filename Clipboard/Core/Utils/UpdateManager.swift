//
//  UpdateManager.swift
//  Clipboard
//
//  Created by crown on 2025/12/30
//

import AppKit
import Sparkle

@MainActor
@Observable
final class UpdateManager: NSObject {
    static let shared = UpdateManager()

    private(set) var availableVersion: String?

    var hasUpdate: Bool { availableVersion != nil }

    @ObservationIgnored private lazy var updaterController = SPUStandardUpdaterController(
        startingUpdater: true,
        updaterDelegate: self,
        userDriverDelegate: self
    )

    var updater: SPUUpdater { updaterController.updater }

    private override init() {
        super.init()
    }

    func checkForUpdates() {
        updaterController.checkForUpdates(nil)
    }

    func probeUpdate() async {
        guard updater.automaticallyChecksForUpdates else { return }
        // Sparkle may ignore probes while scheduling its first check.
        do {
            try await Task.sleep(for: .seconds(5))
        } catch {
            return
        }
        guard updater.automaticallyChecksForUpdates, !updater.sessionInProgress else { return }
        updater.checkForUpdateInformation()
    }

    func setUpdateAvailable(version: String, build: String) {
        availableVersion = version == build ? version : "\(version)(\(build))"
    }

    func clearUpdate() {
        availableVersion = nil
    }

    func makeMenuItem(target: AnyObject?, action: Selector) -> NSMenuItem? {
        guard let availableVersion else { return nil }
        let item = NSMenuItem(
            title: String(localized: "updateAvailable", defaultValue: "发现新版本 \(availableVersion)…"),
            action: action,
            keyEquivalent: ""
        )
        item.target = target
        if #available(macOS 26.0, *),
            let image = NSImage(systemSymbolName: "arrow.up.circle.dotted", accessibilityDescription: nil)
        {
            item.image = image.withSymbolConfiguration(.init(pointSize: 16, weight: .semibold))
        }
        return item
    }
}

// MARK: - SPUUpdaterDelegate

extension UpdateManager: SPUUpdaterDelegate, @preconcurrency SPUStandardUserDriverDelegate {
    nonisolated func updater(_: SPUUpdater, didFindValidUpdate item: SUAppcastItem) {
        let version = item.displayVersionString
        let build = item.versionString
        Task { @MainActor in
            UpdateManager.shared.setUpdateAvailable(version: version, build: build)
        }
    }

    nonisolated func updaterDidNotFindUpdate(_: SPUUpdater) {
        Task { @MainActor in
            UpdateManager.shared.clearUpdate()
        }
    }

    nonisolated func updater(
        _: SPUUpdater,
        userDidMake choice: SPUUserUpdateChoice,
        forUpdate _: SUAppcastItem,
        state _: SPUUserUpdateState
    ) {
        if choice == .skip {
            Task { @MainActor in
                UpdateManager.shared.clearUpdate()
            }
        }
    }

    var supportsGentleScheduledUpdateReminders: Bool {
        true
    }

    func standardUserDriverShouldHandleShowingScheduledUpdate(
        _: SUAppcastItem,
        andInImmediateFocus immediateFocus: Bool
    ) -> Bool {
        immediateFocus
    }

    func standardUserDriverWillHandleShowingUpdate(
        _ willHandle: Bool,
        forUpdate update: SUAppcastItem,
        state _: SPUUserUpdateState
    ) {
        guard !willHandle else { return }
        UpdateManager.shared.setUpdateAvailable(
            version: update.displayVersionString, build: update.versionString
        )
    }

    func standardUserDriverDidReceiveUserAttention(forUpdate _: SUAppcastItem) {
        checkForUpdates()
    }
}
