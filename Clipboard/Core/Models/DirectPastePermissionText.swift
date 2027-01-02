//
//  DirectPastePermissionText.swift
//  Clipboard
//
//  Created by crown on 2026/11/18
//

import Foundation

struct DirectPastePermissionText {
    let button: LocalizedStringResource
    let title: LocalizedStringResource
    let alertTitle: LocalizedStringResource
    let alertMessage: LocalizedStringResource

    /// macOS 27.3+
    static let directPaste = Self(
        button: "directPastePermissionButton",
        title: "directPastePermissionTitle",
        alertTitle: "directPastePermissionRequired",
        alertMessage: "directPastePermissionMessage"
    )

    /// macOS 27.0 ..< 27.3
    static let deviceControl = Self(
        button: "generalAllowDeviceControlAndDataAccess",
        title: "deviceControlAndDataAccessTitle",
        alertTitle: "deviceControlAndDataAccessRequired",
        alertMessage: "deviceControlAndDataAccessMessage"
    )

    /// macOS 27.0 之前
    static let accessibility = Self(
        button: "generalEnableAccess",
        title: "privacyAccessPermissionTitle",
        alertTitle: "accessTitle",
        alertMessage: "accessMessage"
    )

    static var current: Self {
        if #available(macOS 27.3, *) { return .directPaste }
        if #available(macOS 27.0, *) { return .deviceControl }
        return .accessibility
    }
}
