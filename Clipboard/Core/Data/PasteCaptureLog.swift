//
//  PasteCaptureLog.swift
//  Clipboard
//
//  Created by Codex on 2026/12/4
//

nonisolated enum PasteCaptureLog {
    static let change = TaskLocal<Int?>(wrappedValue: nil)

    static var prefix: String {
        guard let count = change.get() else { return "" }
        return "剪贴板 changeCount=\(count)，"
    }

    static func info(
        _ message: @autoclosure () -> String, file: String = #file, function: String = #function, line: Int = #line
    ) {
        guard let count = change.get() else { return }
        log.info("剪贴板 changeCount=\(count)，\(message())", file: file, function: function, line: line)
    }

    static func warn(
        _ message: @autoclosure () -> String, file: String = #file, function: String = #function, line: Int = #line
    ) {
        guard let count = change.get() else { return }
        log.warn("剪贴板 changeCount=\(count)，\(message())", file: file, function: function, line: line)
    }
}
