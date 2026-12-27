//
//  DateLabels.swift
//
//  日期怎么写成中文，只在这里写一遍。
//  今日页、石匣、时间线、分享卡片、小组件都共用，避免格式不统一。
//  全部基于 Calendar.autoupdatingCurrent 纯值计算：天然 Sendable、零 DateFormatter 分配、时区变化即时生效。
//

import Foundation

public enum DateLabels {

    /// Gregorian weekday 1...7 对应中文星期（1 = 星期日）。
    private static let weekdayNames = ["星期日", "星期一", "星期二", "星期三", "星期四", "星期五", "星期六"]

    private static func gregorianCalendar() -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = Calendar.autoupdatingCurrent.timeZone
        return calendar
    }

    /// 「12 月 26 日」
    public static func day(_ date: Date) -> String {
        let parts = gregorianCalendar().dateComponents([.month, .day], from: date)
        let month = parts.month ?? 1
        let day = parts.day ?? 1
        return "\(month) 月 \(day) 日"
    }

    /// 「12/26」（底部横向历史条用的紧凑日期）
    public static func compactDay(_ date: Date) -> String {
        let parts = gregorianCalendar().dateComponents([.month, .day], from: date)
        let month = parts.month ?? 1
        let day = parts.day ?? 1
        return "\(month)/\(day)"
    }

    /// 「2026 年 12 月 26 日」（分享卡片印章用）
    public static func fullDay(_ date: Date) -> String {
        let parts = gregorianCalendar().dateComponents([.year, .month, .day], from: date)
        let year = parts.year ?? 0
        let month = parts.month ?? 1
        let day = parts.day ?? 1
        return "\(year) 年 \(month) 月 \(day) 日"
    }

    /// 「12 月 26 日 · 星期六」
    public static func dayWithWeekday(_ date: Date) -> String {
        let parts = gregorianCalendar().dateComponents([.month, .day, .weekday], from: date)
        let month = parts.month ?? 1
        let day = parts.day ?? 1
        let weekdayIndex = max(0, min(weekdayNames.count - 1, (parts.weekday ?? 1) - 1))
        return "\(month) 月 \(day) 日 · \(weekdayNames[weekdayIndex])"
    }

    /// 「08:15」
    public static func time(_ date: Date) -> String {
        let parts = gregorianCalendar().dateComponents([.hour, .minute], from: date)
        let hour = parts.hour ?? 0
        let minute = parts.minute ?? 0
        return String(format: "%02d:%02d", hour, minute)
    }

    /// 时间线里的分组标题：今年的只写「M 月」，往年的写「yyyy 年 M 月」（按月分组，不把整年糊在一起）。
    public static func monthSection(_ date: Date, now: Date = Date()) -> String {
        let calendar = gregorianCalendar()
        let dateParts = calendar.dateComponents([.year, .month], from: date)
        let nowParts = calendar.dateComponents([.year], from: now)
        let year = dateParts.year ?? 0
        let month = dateParts.month ?? 1
        if year == nowParts.year {
            return "\(month) 月"
        }
        return "\(year) 年 \(month) 月"
    }

    /// 「yyyy 年 M 月」
    public static func month(_ date: Date) -> String {
        let parts = gregorianCalendar().dateComponents([.year, .month], from: date)
        let year = parts.year ?? 0
        let month = parts.month ?? 1
        return "\(year) 年 \(month) 月"
    }
}
