//
//  XiaoShiJiWidget.swift
//
//  桌面与锁屏小组件：支持小号、中号、大号（展示当日涂鸦画作 + 语录）以及锁屏矩形小组件。
//  与 App 共用 Sources/Shared 里的语录库、每日映射、偏好、手绘图标与 7 套 Grug 纸面主题；
//  大号组件直接读 App Group 里的轻量涂鸦 PNG，不引入 SwiftData 或 PencilKit，内存占用极低。
//

import WidgetKit
import SwiftUI
import UIKit

// MARK: - 时间线条目

struct WisdomEntry: TimelineEntry {
    let date: Date
    let dayNumber: Int
    let text: String
    let themeTitle: String
    let dayLabel: String
    let surface: PaperSurface
    let doodlePath: String?
}

// MARK: - 时间线

struct WisdomProvider: TimelineProvider {

    func placeholder(in context: Context) -> WisdomEntry {
        let first = WisdomLibrary.all.first ?? .placeholder
        return WisdomEntry(
            date: Date(),
            dayNumber: 0,
            text: first.text,
            themeTitle: first.theme.title,
            dayLabel: "今天",
            surface: .system,
            doodlePath: nil
        )
    }

    func getSnapshot(in context: Context, completion: @escaping (WisdomEntry) -> Void) {
        completion(entry(for: Date()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<WisdomEntry>) -> Void) {
        let now = Date()
        let daily = DailyWisdom(calendar: .autoupdatingCurrent)
        let surface = PreferencesStore.snapshot().surface
        let upcoming = daily.upcoming(from: now, days: 7)
        let entries = upcoming.map { item -> WisdomEntry in
            let dayNum = daily.dayNumber(of: item.date)
            return WisdomEntry(
                date: item.date,
                dayNumber: dayNum,
                text: item.wisdom.text,
                themeTitle: item.wisdom.theme.title,
                dayLabel: DateLabels.day(item.date),
                surface: surface,
                doodlePath: existingDoodlePath(forDayNumber: dayNum)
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
        let dayNum = daily.dayNumber(of: date)
        return WisdomEntry(
            date: date,
            dayNumber: dayNum,
            text: wisdom.text,
            themeTitle: wisdom.theme.title,
            dayLabel: DateLabels.day(date),
            surface: surface,
            doodlePath: existingDoodlePath(forDayNumber: dayNum)
        )
    }

    private func existingDoodlePath(forDayNumber dayNumber: Int) -> String? {
        guard let url = AppGroup.widgetDoodleURL(dayNumber: dayNumber),
              FileManager.default.fileExists(atPath: url.path) else {
            return nil
        }
        return url.path
    }
}

// MARK: - 小组件里的阿砾（自包含，只一笔轮廓）

struct WidgetAliyi: View {

    var lineColor: Color
    var bodyColor: Color
    var size: CGFloat = 64

    var body: some View {
        Canvas { context, canvasSize in
            let w = canvasSize.width
            let h = canvasSize.height
            let lw = max(1.6, w * 0.05)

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

            let eyeSize = w * 0.085
            for x in [w * 0.38, w * 0.62] {
                let eye = CGRect(x: x - eyeSize / 2, y: h * 0.46, width: eyeSize, height: eyeSize)
                context.fill(Path(ellipseIn: eye), with: .color(lineColor))
            }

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

    private var palette: SurfacePalette {
        SurfacePalette(surface: entry.surface, colorScheme: systemColorScheme)
    }

    var body: some View {
        Group {
            if family == .accessoryRectangular {
                lockScreenView
            } else {
                homeScreenView
            }
        }
        .widgetURL(URL(string: "xiaoshiji://today"))
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(entry.dayLabel)，\(entry.themeTitle)：\(entry.text)")
    }

    // MARK: 锁屏小组件

    private var lockScreenView: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 4) {
                GrugIcon(.sun, size: 11, lineWidth: 1.4)
                Text("小石记 · \(entry.dayLabel)")
                    .font(.caption2.weight(.medium))
            }
            .opacity(0.75)

            Text(entry.text)
                .font(.system(.caption, design: .serif, weight: .medium))
                .lineLimit(2)
                .minimumScaleFactor(0.85)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .containerBackground(.clear, for: .widget)
    }

    // MARK: 主屏幕小/中/大号小组件

    private var homeScreenView: some View {
        ZStack {
            palette.background
            PaperGrain(color: palette.grain, density: family == .systemLarge ? 64 : 42)

            VStack(alignment: .leading, spacing: family == .systemLarge ? 12 : 8) {
                topRow

                if family == .systemLarge {
                    largeDoodleArea
                }

                Text(entry.text)
                    .font(textFont)
                    .foregroundStyle(palette.ink)
                    .lineSpacing(family == .systemSmall ? 4 : 6)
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
    }

    /// 大号组件上半屏：有涂鸦展示你的手绘画作，没涂鸦展示大号手绘阿砾。
    private var largeDoodleArea: some View {
        ZStack {
            if let path = entry.doodlePath, let uiImage = UIImage(contentsOfFile: path) {
                Image(uiImage: uiImage)
                    .renderingMode(.template)
                    .resizable()
                    .interpolation(.high)
                    .scaledToFit()
                    .foregroundStyle(palette.ink)
                    .padding(6)
            } else {
                WidgetAliyi(
                    lineColor: palette.ink,
                    bodyColor: palette.ink.opacity(0.10),
                    size: 96
                )
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: 138)
    }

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

    private var bottomRow: some View {
        HStack(alignment: .bottom, spacing: 8) {
            SketchUnderline(seed: 1.1)
                .stroke(palette.seal.opacity(0.55), style: StrokeStyle(lineWidth: 1.6, lineCap: .round))
                .frame(height: 5)
                .frame(maxWidth: family == .systemSmall ? 56 : 150)
                .padding(.bottom, family == .systemSmall ? 2 : 8)
            Spacer(minLength: 0)
            if family == .systemMedium || (family == .systemLarge && entry.doodlePath != nil) {
                WidgetAliyi(
                    lineColor: palette.ink,
                    bodyColor: palette.ink.opacity(0.10),
                    size: 42
                )
            }
        }
    }

    private var textFont: Font {
        switch family {
        case .systemSmall: return .system(.footnote, design: .serif, weight: .medium)
        case .systemMedium: return .system(.headline, design: .serif, weight: .medium)
        case .systemLarge: return .system(.title3, design: .serif, weight: .medium)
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
        .description("桌面与锁屏看一眼今天这一句，大号组件还能摆出你的当日涂鸦。")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .accessoryRectangular])
        .contentMarginsDisabled()
    }
}

#Preview(as: .systemSmall) {
    XiaoShiJiWidget()
} timeline: {
    WisdomEntry(date: Date(), dayNumber: 20454, text: "先做五分钟，做不下去再说。", themeTitle: "动手", dayLabel: "今天", surface: .forest, doodlePath: nil)
    WisdomEntry(date: Date(), dayNumber: 20455, text: "着急的时候，先喝口水，不急这三十秒。", themeTitle: "心气", dayLabel: "今天", surface: .dusk, doodlePath: nil)
}
