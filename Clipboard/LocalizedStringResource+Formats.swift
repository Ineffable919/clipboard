//
//  LocalizedStringResource+Formats.swift
//  Clipboard
//
//  Created by crown on 2027/1/1
//

import Foundation

// Xcode 16 不会从 Localizable.xcstrings 自动生成符号
extension LocalizedStringResource {
    static func aboutApp(_ arg1: String) -> LocalizedStringResource {
        LocalizedStringResource("aboutApp", defaultValue: "\(arg1)")
    }

    static func aboutCopyrightFormat(_ arg1: Int) -> LocalizedStringResource {
        LocalizedStringResource("aboutCopyrightFormat", defaultValue: "\(arg1, specifier: "%lld")")
    }

    static func backupInvalid(_ arg1: String) -> LocalizedStringResource {
        LocalizedStringResource("backupInvalid", defaultValue: "\(arg1)")
    }

    static func chipHelp(_ arg1: Int, _ arg2: String) -> LocalizedStringResource {
        LocalizedStringResource("chipHelp", defaultValue: "\(arg1, specifier: "%lld")\(arg2)")
    }

    static func chipTabs(_ arg1: String, _ arg2: String) -> LocalizedStringResource {
        LocalizedStringResource("chipTabs", defaultValue: "\(arg1)\(arg2)")
    }

    static func dayAgo(_ arg1: Int) -> LocalizedStringResource {
        LocalizedStringResource("dayAgo", defaultValue: "\(arg1, specifier: "%lld")")
    }

    static func deleteChipMessage(_ arg1: String) -> LocalizedStringResource {
        LocalizedStringResource("deleteChipMessage", defaultValue: "\(arg1)")
    }

    static func deleteChipTitle(_ arg1: String) -> LocalizedStringResource {
        LocalizedStringResource("deleteChipTitle", defaultValue: "\(arg1)")
    }

    static func exportFail(_ arg1: String) -> LocalizedStringResource {
        LocalizedStringResource("exportFail", defaultValue: "\(arg1)")
    }

    static func fileCount(_ arg1: Int) -> LocalizedStringResource {
        LocalizedStringResource("fileCount", defaultValue: "\(arg1, specifier: "%lld")")
    }

    static func historyDays(_ arg1: Int) -> LocalizedStringResource {
        LocalizedStringResource("historyDays", defaultValue: "\(arg1, specifier: "%lld")")
    }

    static func historyMonths(_ arg1: Int) -> LocalizedStringResource {
        LocalizedStringResource("historyMonths", defaultValue: "\(arg1, specifier: "%lld")")
    }

    static func historyWeeks(_ arg1: Int) -> LocalizedStringResource {
        LocalizedStringResource("historyWeeks", defaultValue: "\(arg1, specifier: "%lld")")
    }

    static func hourAgo(_ arg1: Int) -> LocalizedStringResource {
        LocalizedStringResource("hourAgo", defaultValue: "\(arg1, specifier: "%lld")")
    }

    static func importFailDetail(_ arg1: String) -> LocalizedStringResource {
        LocalizedStringResource("importFailDetail", defaultValue: "\(arg1)")
    }

    static func importResult(_ arg1: Int, _ arg2: String) -> LocalizedStringResource {
        LocalizedStringResource("importResult", defaultValue: "\(arg1, specifier: "%lld")\(arg2)")
    }

    static func importSkip(_ arg1: Int) -> LocalizedStringResource {
        LocalizedStringResource("importSkip", defaultValue: "\(arg1, specifier: "%lld")")
    }

    static func itemCount(_ arg1: Int) -> LocalizedStringResource {
        LocalizedStringResource("itemCount", defaultValue: "\(arg1, specifier: "%lld")")
    }

    static func jsonCollapseLine(_ arg1: Int) -> LocalizedStringResource {
        LocalizedStringResource("jsonCollapseLine", defaultValue: "\(arg1, specifier: "%lld")")
    }

    static func jsonDuplicateKey(_ arg1: String) -> LocalizedStringResource {
        LocalizedStringResource("jsonDuplicateKey", defaultValue: "\(arg1)")
    }

    static func jsonExpandLine(_ arg1: Int) -> LocalizedStringResource {
        LocalizedStringResource("jsonExpandLine", defaultValue: "\(arg1, specifier: "%lld")")
    }

    static func jsonIndentSpaces(_ arg1: Int) -> LocalizedStringResource {
        LocalizedStringResource("jsonIndentSpaces", defaultValue: "\(arg1, specifier: "%lld")")
    }

    static func jsonLineColumn(_ arg1: Int, _ arg2: Int) -> LocalizedStringResource {
        LocalizedStringResource("jsonLineColumn", defaultValue: "\(arg1, specifier: "%lld")\(arg2, specifier: "%lld")")
    }

    static func mcpAddFailed(_ arg1: String) -> LocalizedStringResource {
        LocalizedStringResource("mcpAddFailed", defaultValue: "\(arg1)")
    }

    static func mcpAddToFormat(_ arg1: String) -> LocalizedStringResource {
        LocalizedStringResource("mcpAddToFormat", defaultValue: "\(arg1)")
    }

    static func mcpAddedFormat(_ arg1: String) -> LocalizedStringResource {
        LocalizedStringResource("mcpAddedFormat", defaultValue: "\(arg1)")
    }

    static func mcpAppMissing(_ arg1: String) -> LocalizedStringResource {
        LocalizedStringResource("mcpAppMissing", defaultValue: "\(arg1)")
    }

    static func mcpConfigMissing(_ arg1: String) -> LocalizedStringResource {
        LocalizedStringResource("mcpConfigMissing", defaultValue: "\(arg1)")
    }

    static func mcpConnectFormat(_ arg1: String) -> LocalizedStringResource {
        LocalizedStringResource("mcpConnectFormat", defaultValue: "\(arg1)")
    }

    static func mcpLastConnected(_ arg1: String) -> LocalizedStringResource {
        LocalizedStringResource("mcpLastConnected", defaultValue: "\(arg1)")
    }

    static func mcpRemoveTitle(_ arg1: String) -> LocalizedStringResource {
        LocalizedStringResource("mcpRemoveTitle", defaultValue: "\(arg1)")
    }

    static func minuteAgo(_ arg1: Int) -> LocalizedStringResource {
        LocalizedStringResource("minuteAgo", defaultValue: "\(arg1, specifier: "%lld")")
    }

    static func missingColumn(_ arg1: String) -> LocalizedStringResource {
        LocalizedStringResource("missingColumn", defaultValue: "\(arg1)")
    }

    static func monthAgo(_ arg1: Int) -> LocalizedStringResource {
        LocalizedStringResource("monthAgo", defaultValue: "\(arg1, specifier: "%lld")")
    }

    static func openInApp(_ arg1: String) -> LocalizedStringResource {
        LocalizedStringResource("openInApp", defaultValue: "\(arg1)")
    }

    static func openWithApp(_ arg1: String) -> LocalizedStringResource {
        LocalizedStringResource("openWithApp", defaultValue: "\(arg1)")
    }

    static func pasteToApp(_ arg1: String) -> LocalizedStringResource {
        LocalizedStringResource("pasteToApp", defaultValue: "\(arg1)")
    }

    static func pauseUntil(_ arg1: String) -> LocalizedStringResource {
        LocalizedStringResource("pauseUntil", defaultValue: "\(arg1)")
    }

    static func storageItemCountSizeValue(_ arg1: Int, _ arg2: String) -> LocalizedStringResource {
        LocalizedStringResource("storageItemCountSizeValue", defaultValue: "\(arg1, specifier: "%lld")\(arg2)")
    }

    static func textCount(_ arg1: Int) -> LocalizedStringResource {
        LocalizedStringResource("textCount", defaultValue: "\(arg1, specifier: "%lld")")
    }

    static func textStats(_ arg1: Int, _ arg2: Int, _ arg3: Int) -> LocalizedStringResource {
        LocalizedStringResource(
            "textStats", defaultValue: "\(arg1, specifier: "%lld")\(arg2, specifier: "%lld")\(arg3, specifier: "%lld")")
    }

    static func updateAvailable(_ arg1: String) -> LocalizedStringResource {
        LocalizedStringResource("updateAvailable", defaultValue: "\(arg1)")
    }
}
