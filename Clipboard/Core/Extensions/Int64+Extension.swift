//
//  Int64+Extension.swift
//  Clipboard
//
//  Created by crown on 2025/9/23
//

import AppKit

extension Int64 {
    var timeAgo: String {
        timeAgo(relativeTo: Date())
    }

    func timeAgo(relativeTo currentDate: Date) -> String {
        let diffDate = NSCalendar.current.dateComponents(
            [.month, .day, .hour, .minute],
            from: Date(timeIntervalSince1970: TimeInterval(self)),
            to: currentDate
        )
        let seconds = currentDate.timeIntervalSince(
            Date(timeIntervalSince1970: TimeInterval(self))
        )
        if seconds >= 30, seconds < 60 {
            return String(localized: "recentHalfMinute")
        }
        if let month = diffDate.month, month > 0 {
            return String(localized: "monthAgo", defaultValue: "\(month)月前")
        } else if let day = diffDate.day, day > 0 {
            return String(localized: "dayAgo", defaultValue: "\(day)天前")
        } else if let hour = diffDate.hour, hour > 0 {
            return String(localized: "hourAgo", defaultValue: "\(hour)小时前")
        } else if let minute = diffDate.minute, minute > 0 {
            return String(localized: "minuteAgo", defaultValue: "\(minute)分钟前")
        } else {
            return String(localized: "currentTime")
        }
    }

    func date() -> String {
        let date = Date(timeIntervalSince1970: TimeInterval(self))
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd"
        formatter.timeZone = TimeZone.current
        return formatter.string(from: date)
    }
}
