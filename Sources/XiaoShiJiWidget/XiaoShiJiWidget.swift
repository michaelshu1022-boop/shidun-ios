//
//  XiaoShiJiWidget.swift
//
//  桌面小组件：只显示今天这一句（不点开也能看到）。
//  与 App 共用 Sources/Shared 里的语录库与每日映射，所以文字永远一致。
//

import WidgetKit
import SwiftUI

// MARK: - 时间线条目

struct WisdomEntry: TimelineEntry {
    let date: Date
    let text: String
    let themeTitle: String
    let dayLabel: String
}

// MARK: - 时间线

struct WisdomProvider: TimelineProvider {

    private let daily = DailyWisdom()

    func placeholder(in context: Context) -> WisdomEntry {
        WisdomEntry(
            date: Date(),
            text: WisdomLibrary.all.first?.text ?? Wisdom.placeholder.text,
            themeTitle: "动手",
            dayLabel: "今天"
        )
    }

    func getSnapshot(in context: Context, completion: @escaping (WisdomEntry) -> Void) {
        completion(entry(for: Date()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<WisdomEntry>) -> Void) {
        // 一次排 7 天：每天零点自动换成「那一天」的那一句，不需要 App 醒着。
        let upcoming = daily.upcoming(from: Date(), days: 7)
        let entries = upcoming.map { item in
            WisdomEntry(
                date: item.date,
                text: item.wisdom.text,
                themeTitle: item.wisdom.theme.title,
                dayLabel: Self.dayLabel(for: item.date)
            )
        }
        let timeline = Timeline(entries: entries, policy: .atEnd)
        completion(timeline)
    }

    private func entry(for date: Date) -> WisdomEntry {
        let wisdom = daily.wisdom(on: date)
        return WisdomEntry(
            date: date,
            text: wisdom.text,
            themeTitle: wisdom.theme.title,
            dayLabel: Self.dayLabel(for: date)
        )
    }

    private static func dayLabel(for date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "M 月 d 日"
        return formatter.string(from: date)
    }
}

// MARK: - 小组件视图

struct XiaoShiJiWidgetEntryView: View {

    var entry: WisdomEntry
    @Environment(\.widgetFamily) private var family

    private static let paper = Color(red: 0xF7 / 255.0, green: 0xF2 / 255.0, blue: 0xE7 / 255.0)
    private static let ink = Color(red: 0x2F / 255.0, green: 0x2B / 255.0, blue: 0x26 / 255.0)
    private static let stone = Color(red: 0x8E / 255.0, green: 0x92 / 255.0, blue: 0x99 / 255.0)
    private static let seal = Color(red: 0xC9 / 255.0, green: 0x52 / 255.0, blue: 0x2C / 255.0)

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Circle()
                    .fill(Self.seal)
                    .frame(width: 7, height: 7)
                Text(entry.themeTitle)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Self.stone)
                Spacer()
                Text(entry.dayLabel)
                    .font(.system(size: 11, weight: .regular))
                    .foregroundStyle(Self.stone)
            }

            Text(entry.text)
                .font(textFont)
                .foregroundStyle(Self.ink)
                .lineSpacing(4)
                .minimumScaleFactor(0.75)
                .frame(maxWidth: .infinity, alignment: .leading)

            Spacer(minLength: 0)
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .containerBackground(Self.paper, for: .widget)
    }

    private var textFont: Font {
        switch family {
        case .systemSmall: return .system(size: 15, weight: .medium, design: .serif)
        case .systemMedium: return .system(size: 18, weight: .medium, design: .serif)
        default: return .system(size: 16, weight: .medium, design: .serif)
        }
    }
}

// MARK: - Widget

struct XiaoShiJiWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "XiaoShiJiWidget", provider: WisdomProvider()) { entry in
            XiaoShiJiWidgetEntryView(entry: entry)
        }
        .configurationDisplayName("今日小石")
        .description("桌面看一眼今天这一句。")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

#Preview(as: .systemSmall) {
    XiaoShiJiWidget()
} timeline: {
    WisdomEntry(date: Date(), text: "先做五分钟，做不下去再说。", themeTitle: "动手", dayLabel: "今天")
    WisdomEntry(date: Date(), text: "着急的时候，先喝口水，不急这三十秒。", themeTitle: "心气", dayLabel: "今天")
}
