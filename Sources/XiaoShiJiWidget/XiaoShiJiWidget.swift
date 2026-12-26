//
//  XiaoShiJiWidget.swift
//
//  桌面小组件：只显示今天这一句（不点开也能看到）。
//  与 App 共用 Sources/Shared 里的语录库、每日映射、偏好与主题，文字与浅/深色外观保持一致。
//

import WidgetKit
import SwiftUI

// MARK: - 时间线条目

struct WisdomEntry: TimelineEntry {
    let date: Date
    let text: String
    let themeTitle: String
    let dayLabel: String
    let surface: PaperSurface
}

// MARK: - 时间线

struct WisdomProvider: TimelineProvider {

    func placeholder(in context: Context) -> WisdomEntry {
        let first = WisdomLibrary.all.first ?? .placeholder
        return WisdomEntry(
            date: Date(),
            text: first.text,
            themeTitle: first.theme.title,
            dayLabel: "今天",
            surface: .system
        )
    }

    func getSnapshot(in context: Context, completion: @escaping (WisdomEntry) -> Void) {
        completion(entry(for: Date()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<WisdomEntry>) -> Void) {
        // 一次排 7 天作为离线缓冲，但刷新策略设为次日零点后更新，
        // 这样既能及时感知时区/主题变化，离线或系统限流时也能按日自动切换。
        let now = Date()
        let daily = DailyWisdom(calendar: .autoupdatingCurrent)
        let surface = PreferencesStore.snapshot().surface
        let upcoming = daily.upcoming(from: now, days: 7)
        let entries = upcoming.map { item in
            WisdomEntry(
                date: item.date,
                text: item.wisdom.text,
                themeTitle: item.wisdom.theme.title,
                dayLabel: DateLabels.day(item.date),
                surface: surface
            )
        }
        let nextRefresh = entries.dropFirst().first?.date ?? now.addingTimeInterval(60 * 60 * 24)
        let timeline = Timeline(entries: entries, policy: .after(nextRefresh))
        completion(timeline)
    }

    private func entry(for date: Date) -> WisdomEntry {
        let daily = DailyWisdom(calendar: .autoupdatingCurrent)
        let surface = PreferencesStore.snapshot().surface
        let wisdom = daily.wisdom(on: date)
        return WisdomEntry(
            date: date,
            text: wisdom.text,
            themeTitle: wisdom.theme.title,
            dayLabel: DateLabels.day(date),
            surface: surface
        )
    }
}

// MARK: - 小组件视图

struct XiaoShiJiWidgetEntryView: View {

    var entry: WisdomEntry
    @Environment(\.widgetFamily) private var family
    @Environment(\.colorScheme) private var systemColorScheme

    private var effectiveColorScheme: ColorScheme {
        switch entry.surface {
        case .paper: return .light
        case .cave: return .dark
        case .system: return systemColorScheme
        }
    }

    private var palette: SurfacePalette {
        SurfacePalette(colorScheme: effectiveColorScheme)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Circle()
                    .fill(palette.seal)
                    .frame(width: 7, height: 7)
                    .accessibilityHidden(true)
                Text(entry.themeTitle)
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(palette.soft)
                Spacer()
                Text(entry.dayLabel)
                    .font(.caption2)
                    .foregroundStyle(palette.soft)
                    .monospacedDigit()
            }

            Text(entry.text)
                .font(textFont)
                .foregroundStyle(palette.ink)
                .lineSpacing(4)
                .minimumScaleFactor(0.75)
                .frame(maxWidth: .infinity, alignment: .leading)

            Spacer(minLength: 0)
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .containerBackground(palette.background, for: .widget)
        .widgetURL(URL(string: "xiaoshiji://today"))
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(entry.dayLabel)，\(entry.themeTitle)：\(entry.text)")
    }

    private var textFont: Font {
        switch family {
        case .systemSmall: return .system(.subheadline, design: .serif, weight: .medium)
        case .systemMedium: return .system(.headline, design: .serif, weight: .medium)
        default: return .system(.callout, design: .serif, weight: .medium)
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
        .contentMarginsDisabled()
    }
}

#Preview(as: .systemSmall) {
    XiaoShiJiWidget()
} timeline: {
    WisdomEntry(date: Date(), text: "先做五分钟，做不下去再说。", themeTitle: "动手", dayLabel: "今天", surface: .system)
    WisdomEntry(date: Date(), text: "着急的时候，先喝口水，不急这三十秒。", themeTitle: "心气", dayLabel: "今天", surface: .system)
}
