//
//  XiaoShiJiWidget.swift
//
//  桌面小组件：只显示今天这一句（不点开也能看到）。
//  与 App 共用 Sources/Shared 里的语录库、每日映射、偏好与主题，
//  文字、暖白纸张与手绘线条都和主 App 一致。
//
//  这里不引入 PencilKit、主 App 的视图或 UIKit 之外的额外依赖；
//  「阿砾」只留一个轻量的单线轮廓（`WidgetAliyi`，就画在本文件里），
//  因为它只需要「趴在纸角上的一小块石头」那么多，不用整套画法。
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

// MARK: - 小组件里的阿砾（自包含，只一笔轮廓）

/// 桌面上的阿砾：一块歪歪的石头，两只点眼睛，一道小嘴。
/// 不跑动画、不带状态——小组件只画一帧。
struct WidgetAliyi: View {

    var lineColor: Color
    var bodyColor: Color
    var size: CGFloat = 64

    var body: some View {
        Canvas { context, canvasSize in
            let w = canvasSize.width
            let h = canvasSize.height
            let lw = max(1.6, w * 0.05)

            // 石头：稍微歪一点，四段曲线拉成鹅卵石
            var body = Path()
            body.move(to: CGPoint(x: w * 0.14, y: h * 0.60))
            body.addCurve(
                to: CGPoint(x: w * 0.50, y: h * 0.12),
                control1: CGPoint(x: w * 0.11, y: h * 0.29),
                control2: CGPoint(x: w * 0.26, y: h * 0.13)
            )
            body.addCurve(
                to: CGPoint(x: w * 0.88, y: h * 0.52),
                control1: CGPoint(x: w * 0.75, y: h * 0.10),
                control2: CGPoint(x: w * 0.90, y: h * 0.28)
            )
            body.addCurve(
                to: CGPoint(x: w * 0.50, y: h * 0.90),
                control1: CGPoint(x: w * 0.86, y: h * 0.78),
                control2: CGPoint(x: w * 0.72, y: h * 0.90)
            )
            body.addCurve(
                to: CGPoint(x: w * 0.14, y: h * 0.60),
                control1: CGPoint(x: w * 0.28, y: h * 0.90),
                control2: CGPoint(x: w * 0.16, y: h * 0.82)
            )
            body.closeSubpath()

            context.fill(body, with: .color(bodyColor))
            context.stroke(
                body,
                with: .color(lineColor),
                style: StrokeStyle(lineWidth: lw, lineCap: .round, lineJoin: .round)
            )

            // 两只点眼睛
            let eyeSize = w * 0.085
            for x in [w * 0.38, w * 0.62] {
                let eye = CGRect(x: x - eyeSize / 2, y: h * 0.46, width: eyeSize, height: eyeSize)
                context.fill(Path(ellipseIn: eye), with: .color(lineColor))
            }

            // 一道小嘴：往上翘一点
            var mouth = Path()
            mouth.move(to: CGPoint(x: w * 0.42, y: h * 0.64))
            mouth.addQuadCurve(
                to: CGPoint(x: w * 0.58, y: h * 0.64),
                control: CGPoint(x: w * 0.50, y: h * 0.72)
            )
            context.stroke(
                mouth,
                with: .color(lineColor),
                style: StrokeStyle(lineWidth: lw * 0.85, lineCap: .round)
            )
        }
        .frame(width: size, height: size * 0.86)
        .accessibilityHidden(true)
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
        ZStack {
            // 暖白纸 + 一点颗粒（和主 App 的 PaperBackground 同一套手绘层）
            palette.background
            PaperGrain(color: palette.ink.opacity(0.05), density: 46)

            VStack(alignment: .leading, spacing: 8) {
                topRow
                Text(entry.text)
                    .font(textFont)
                    .foregroundStyle(palette.ink)
                    .lineSpacing(family == .systemMedium ? 6 : 4)
                    .minimumScaleFactor(0.72)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Spacer(minLength: 0)
                bottomRow
            }
            .padding(16)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .containerBackground(for: .widget) { palette.background }
        .widgetURL(URL(string: "xiaoshiji://today"))
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(entry.dayLabel)，\(entry.themeTitle)：\(entry.text)")
    }

    // MARK: 顶部：分类印记 + 日期

    private var topRow: some View {
        HStack(spacing: 6) {
            Text(entry.themeTitle)
                .font(.caption2.weight(.medium))
                .foregroundStyle(palette.seal)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(
                    SketchFrame(wobble: 1.4, seed: 2.3)
                        .stroke(palette.seal.opacity(0.55), style: StrokeStyle(lineWidth: 1.3, lineCap: .round))
                )
            Spacer(minLength: 0)
            Text(entry.dayLabel)
                .font(.caption2)
                .foregroundStyle(palette.soft)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
    }

    // MARK: 底部：手画下划线 + 阿砾

    private var bottomRow: some View {
        HStack(alignment: .bottom, spacing: 8) {
            SketchUnderline(seed: 1.1)
                .stroke(palette.seal.opacity(0.55), style: StrokeStyle(lineWidth: 1.6, lineCap: .round))
                .frame(height: 5)
                .frame(maxWidth: family == .systemMedium ? 150 : 56)
                .padding(.bottom, family == .systemMedium ? 10 : 2)
            Spacer(minLength: 0)
            if family == .systemMedium {
                WidgetAliyi(
                    lineColor: palette.ink,
                    bodyColor: palette.ink.opacity(0.10),
                    size: 46
                )
            }
        }
    }

    private var textFont: Font {
        switch family {
        case .systemSmall: return .system(.footnote, design: .serif, weight: .medium)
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
