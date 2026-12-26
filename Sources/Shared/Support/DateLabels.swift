//
//  DateLabels.swift
//
//  日期怎么写成中文，只在这里写一遍。
//  今日页、石匣、时间线都用同一个 formatter，避免「12 月 26 日」和「12月26日」混着出现。
//

import Foundation

public enum DateLabels {

    private static let zhLocale = Locale(identifier: "zh_CN")

    private static func formatter(_ format: String) -> DateFormatter {
        let f = DateFormatter()
        f.locale = zhLocale
        f.dateFormat = format
        return f
    }

    private static let dayFormatter = formatter("M 月 d 日")
    private static let dayWeekdayFormatter = formatter("M 月 d 日 · EEEE")
    private static let timeFormatter = formatter("HH:mm")
    private static let monthFormatter = formatter("yyyy 年 M 月")
    private static let yearFormatter = formatter("yyyy 年")

    /// 「12 月 26 日」
    public static func day(_ date: Date) -> String {
        dayFormatter.string(from: date)
    }

    /// 「12 月 26 日 · 星期六」
    public static func dayWithWeekday(_ date: Date) -> String {
        dayWeekdayFormatter.string(from: date)
    }

    /// 「08:15」
    public static func time(_ date: Date) -> String {
        timeFormatter.string(from: date)
    }

    /// 时间线里的分组标题：今年的只写月，往年的带年份。
    public static func monthSection(_ date: Date, now: Date = Date()) -> String {
        let calendar = Calendar.current
        let sameYear = calendar.component(.year, from: date) == calendar.component(.year, from: now)
        return sameYear ? formatter("M 月").string(from: date) : yearFormatter.string(from: date)
    }

    /// 时间线的摘要：「M 月」带年时写成「yyyy 年 M 月」——工具方法，留给下一节点的统计用。
    public static func month(_ date: Date) -> String {
        monthFormatter.string(from: date)
    }
}
