//
//  XiaoShiJiWidget.swift
//  小石记 · XiaoShiJiWidget
//
//  桌面与锁屏小组件（Grug 风格深度复刻，覆盖全 6 种尺寸）：
//    - 桌面小号（.systemSmall）：纯纸面 + 轻纸粒 + 极简日期 + 左对齐大号手写语录 + 短手绘下划线
//    - 桌面中号（.systemMedium）：左 66% 手写语录 + 右 34% 当日单色涂鸦缩略图 / 手绘阿砾
//    - 桌面大号（.systemLarge）：招牌晨黄/纯色大留白涂鸦舞台 + 下半屏大字手写语录与落款
//    - 锁屏矩形（.accessoryRectangular）：透明底 + 手绘太阳与日期 + 高可读手写中文语录
//    - 锁屏圆形（.accessoryCircular）：AccessoryWidgetBackground 内居中迷你阿砾 + 2 字分类
//    - 锁屏内联（.accessoryInline）：时间上方单行日出符号 + 今日语录精简预览
//
//  采用 AppIntentConfiguration 支持逐个小组件独立换纸色与开关涂鸦；
//  严守 Widget Extension 约束：只依赖 WidgetKit / SwiftUI / UIKit / AppIntents 与 Sources/Shared，
//  直接读取 App Group 轻量涂鸦缓存 PNG，内存占用极低。
//

import AppIntents
import SwiftUI
import UIKit
import WidgetKit

// MARK: - 时间线条目

struct WisdomEntry: TimelineEntry, Sendable {
    let date: Date
    let dayNumber: Int
    let text: String
    let themeTitle: String
    let dayLabel: String
    let compactDateLabel: String
    let surface: PaperSurface
    let doodlePath: String?
    let showsDoodle: Bool

    /// Grug 风格极简点分日期（如 `5.11` / `12.27`），用于大号组件左下角手写落款。
    var dotDateLabel: String {
        compactDateLabel.replacingOccurrences(of: "/", with: ".")
    }
}

// MARK: - AppIntent 时间线提供者

struct WisdomProvider: AppIntentTimelineProvider {
    typealias Entry = WisdomEntry
    typealias Intent = XiaoShiJiWidgetIntent

    func placeholder(in context: Context) -> WisdomEntry {
        let first = WisdomLibrary.all.first ?? .placeholder
        return WisdomEntry(
            date: Date(),
            dayNumber: 0,
            text: first.text,
            themeTitle: first.theme.title,
            dayLabel: "今天",
            compactDateLabel: "今天",
            surface: .sunlit,
            doodlePath: nil,
            showsDoodle: true
        )
    }

    func snapshot(for configuration: XiaoShiJiWidgetIntent, in context: Context) async -> WisdomEntry {
        entry(for: Date(), configuration: configuration)
    }

    func timeline(for configuration: XiaoShiJiWidgetIntent, in context: Context) async -> Timeline<WisdomEntry> {
        let now = Date()
        let daily = DailyWisdom(calendar: .autoupdatingCurrent)
        let resolvedSurface = resolveSurface(for: configuration)
        let upcoming = daily.upcoming(from: now, days: 7)

        let entries = upcoming.map { item -> WisdomEntry in
            let dayNum = daily.dayNumber(of: item.date)
            return WisdomEntry(
                date: item.date,
                dayNumber: dayNum,
                text: item.wisdom.text,
                themeTitle: item.wisdom.theme.title,
                dayLabel: DateLabels.day(item.date),
                compactDateLabel: DateLabels.compactDay(item.date),
                surface: resolvedSurface,
                doodlePath: configuration.showsDoodle ? existingDoodlePath(forDayNumber: dayNum) : nil,
                showsDoodle: configuration.showsDoodle
            )
        }

        let nextRefresh = entries.dropFirst().first?.date ?? now.addingTimeInterval(60 * 60 * 24)
        return Timeline(entries: entries, policy: .after(nextRefresh))
    }

    private func entry(for date: Date, configuration: XiaoShiJiWidgetIntent) -> WisdomEntry {
        let daily = DailyWisdom(calendar: .autoupdatingCurrent)
        let resolvedSurface = resolveSurface(for: configuration)
        let wisdom = daily.wisdom(on: date)
        let dayNum = daily.dayNumber(of: date)

        return WisdomEntry(
            date: date,
            dayNumber: dayNum,
            text: wisdom.text,
            themeTitle: wisdom.theme.title,
            dayLabel: DateLabels.day(date),
            compactDateLabel: DateLabels.compactDay(date),
            surface: resolvedSurface,
            doodlePath: configuration.showsDoodle ? existingDoodlePath(forDayNumber: dayNum) : nil,
            showsDoodle: configuration.showsDoodle
        )
    }

    private func resolveSurface(for configuration: XiaoShiJiWidgetIntent) -> PaperSurface {
        let appSurface = PreferencesStore.snapshot().surface
        return configuration.surface.resolvedSurface(fallback: appSurface)
    }

    private func existingDoodlePath(forDayNumber dayNumber: Int) -> String? {
        guard let url = AppGroup.widgetDoodleURL(dayNumber: dayNumber),
              FileManager.default.fileExists(atPath: url.path) else {
            return nil
        }
        return url.path
    }
}

// MARK: - 小组件手绘插画（自包含，一笔单色线条）

/// 小组件专用手绘阿砾：圆润不规则鹅卵石轮廓 + 双豆眼 + 轻笑。
struct WidgetAliyi: View {

    var lineColor: Color
    var bodyColor: Color
    var size: CGFloat = 64

    var body: some View {
        Canvas { context, canvasSize in
            let w = canvasSize.width
            let h = canvasSize.height
            let lw = max(1.4, w * 0.052)

            var bodyPath = Path()
            bodyPath.move(to: CGPoint(x: w * 0.14, y: h * 0.60))
            bodyPath.addCurve(
                to: CGPoint(x: w * 0.50, y: h * 0.12),
                control1: CGPoint(x: w * 0.11, y: h * 0.29),
                control2: CGPoint(x: w * 0.26, y: h * 0.13)
            )
            bodyPath.addCurve(
                to: CGPoint(x: w * 0.88, y: h * 0.52),
                control1: CGPoint(x: w * 0.75, y: h * 0.10),
                control2: CGPoint(x: w * 0.90, y: h * 0.28)
            )
            bodyPath.addCurve(
                to: CGPoint(x: w * 0.50, y: h * 0.90),
                control1: CGPoint(x: w * 0.86, y: h * 0.78),
                control2: CGPoint(x: w * 0.72, y: h * 0.90)
            )
            bodyPath.addCurve(
                to: CGPoint(x: w * 0.14, y: h * 0.60),
                control1: CGPoint(x: w * 0.28, y: h * 0.90),
                control2: CGPoint(x: w * 0.16, y: h * 0.82)
            )
            bodyPath.closeSubpath()

            context.fill(bodyPath, with: .color(bodyColor))
            context.stroke(
                bodyPath,
                with: .color(lineColor),
                style: StrokeStyle(lineWidth: lw, lineCap: .round, lineJoin: .round)
            )

            let eyeSize = max(2.0, w * 0.088)
            for x in [w * 0.38, w * 0.62] {
                let eye = CGRect(x: x - eyeSize / 2, y: h * 0.45, width: eyeSize, height: eyeSize)
                context.fill(Path(ellipseIn: eye), with: .color(lineColor))
            }

            var mouth = Path()
            mouth.move(to: CGPoint(x: w * 0.42, y: h * 0.64))
            mouth.addQuadCurve(
                to: CGPoint(x: w * 0.58, y: h * 0.64),
                control: CGPoint(x: w * 0.50, y: h * 0.73)
            )
            context.stroke(
                mouth,
                with: .color(lineColor),
                style: StrokeStyle(lineWidth: max(1.2, lw * 0.85), lineCap: .round)
            )
        }
        .frame(width: size, height: size * 0.86)
        .accessibilityHidden(true)
    }
}

/// 大号组件无涂鸦时的手绘插画舞台：大号阿砾 + 手绘太阳线描 + 微弯地平线（纯粹一纸一墨）。
private struct WidgetLargeEmptyStage: View {

    var ink: Color

    var body: some View {
        ZStack {
            // 手绘微弯地面线 + 两粒小碎石
            Canvas { context, size in
                let w = size.width
                let h = size.height

                var ground = Path()
                ground.move(to: CGPoint(x: w * 0.14, y: h * 0.84))
                ground.addCurve(
                    to: CGPoint(x: w * 0.86, y: h * 0.82),
                    control1: CGPoint(x: w * 0.36, y: h * 0.79),
                    control2: CGPoint(x: w * 0.66, y: h * 0.86)
                )
                context.stroke(
                    ground,
                    with: .color(ink.opacity(0.32)),
                    style: StrokeStyle(lineWidth: 1.6, lineCap: .round)
                )

                let pebble1 = CGRect(x: w * 0.20, y: h * 0.75, width: 8, height: 5.5)
                let pebble2 = CGRect(x: w * 0.74, y: h * 0.76, width: 6, height: 4.5)
                context.stroke(
                    Path(ellipseIn: pebble1),
                    with: .color(ink.opacity(0.36)),
                    style: StrokeStyle(lineWidth: 1.3, lineCap: .round)
                )
                context.stroke(
                    Path(ellipseIn: pebble2),
                    with: .color(ink.opacity(0.30)),
                    style: StrokeStyle(lineWidth: 1.2, lineCap: .round)
                )
            }
            .allowsHitTesting(false)

            HStack(alignment: .bottom, spacing: 18) {
                WidgetAliyi(
                    lineColor: ink,
                    bodyColor: ink.opacity(0.08),
                    size: 92
                )
                .padding(.bottom, 6)

                VStack(spacing: 6) {
                    GrugIcon(.sun, size: 42, lineWidth: 2.0)
                        .foregroundStyle(ink.opacity(0.86))
                    Spacer(minLength: 0)
                }
                .frame(height: 92)
            }
        }
        .accessibilityHidden(true)
    }
}

// MARK: - 小组件总入口视图

struct XiaoShiJiWidgetEntryView: View {

    var entry: WisdomEntry
    @Environment(\.widgetFamily) private var family
    @Environment(\.colorScheme) private var systemColorScheme

    private var palette: SurfacePalette {
        SurfacePalette(surface: entry.surface, colorScheme: systemColorScheme)
    }

    var body: some View {
        Group {
            switch family {
            case .systemSmall:
                smallWidgetView
            case .systemMedium:
                mediumWidgetView
            case .systemLarge:
                largeWidgetView
            case .accessoryRectangular:
                lockScreenRectangularView
            case .accessoryCircular:
                lockScreenCircularView
            case .accessoryInline:
                lockScreenInlineView
            default:
                smallWidgetView
            }
        }
        .widgetURL(URL(string: "xiaoshiji://today"))
        .accessibilityElement(children: .combine)
        .accessibilityLabel("小石记，\(entry.dayLabel)，\(entry.themeTitle)：\(entry.text)")
    }

    // MARK: 1. 桌面小号（.systemSmall）

    private var smallWidgetView: some View {
        ZStack {
            palette.background
            PaperGrain(color: palette.grain, density: 38)

            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 4) {
                    GrugIcon(.sun, size: 11, lineWidth: 1.4)
                        .foregroundStyle(palette.seal.opacity(0.85))
                        .accessibilityHidden(true)
                    Text(entry.dayLabel)
                        .font(GrugFont.micro)
                        .foregroundStyle(palette.soft)
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                    Spacer(minLength: 0)
                }

                Text(entry.text)
                    .font(GrugFont.widgetSmall)
                    .lineSpacing(GrugFont.lineSpacing(for: .widgetSmall))
                    .tracking(GrugFont.tracking(for: .widgetSmall))
                    .foregroundStyle(palette.ink)
                    .multilineTextAlignment(.leading)
                    .lineLimit(5)
                    .minimumScaleFactor(0.76)
                    .frame(maxWidth: .infinity, alignment: .leading)

                Spacer(minLength: 2)

                HStack(alignment: .center, spacing: 6) {
                    SketchUnderline(seed: 1.3)
                        .stroke(
                            palette.seal.opacity(0.62),
                            style: StrokeStyle(lineWidth: 1.6, lineCap: .round)
                        )
                        .frame(width: 42, height: 5)
                        .accessibilityHidden(true)
                    Spacer(minLength: 0)
                    Text(entry.themeTitle)
                        .font(GrugFont.label)
                        .foregroundStyle(palette.seal)
                        .lineLimit(1)
                }
            }
            .padding(15)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .containerBackground(for: .widget) { palette.background }
    }

    // MARK: 2. 桌面中号（.systemMedium）

    private var mediumWidgetView: some View {
        ZStack {
            palette.background
            PaperGrain(color: palette.grain, density: 48)

            VStack(alignment: .leading, spacing: 8) {
                // 顶栏：日期 + 手绘分类框
                HStack(spacing: 6) {
                    HStack(spacing: 4) {
                        GrugIcon(.sun, size: 12, lineWidth: 1.4)
                            .foregroundStyle(palette.seal.opacity(0.85))
                            .accessibilityHidden(true)
                        Text(entry.dayLabel)
                            .font(GrugFont.micro)
                            .foregroundStyle(palette.soft)
                            .monospacedDigit()
                            .lineLimit(1)
                    }

                    Spacer(minLength: 0)

                    themeStampBadge
                }

                // 主区：左 66% 手写语录 + 右 34% 当日单色涂鸦 / 手绘阿砾
                GeometryReader { proxy in
                    let spacing: CGFloat = 10
                    let usableWidth = max(0, proxy.size.width - spacing)
                    let quoteWidth = usableWidth * 0.66
                    let artWidth = usableWidth * 0.34

                    HStack(alignment: .center, spacing: spacing) {
                        Text(entry.text)
                            .font(GrugFont.widgetMedium)
                            .lineSpacing(GrugFont.lineSpacing(for: .widgetMedium))
                            .tracking(GrugFont.tracking(for: .widgetMedium))
                            .foregroundStyle(palette.ink)
                            .multilineTextAlignment(.leading)
                            .lineLimit(4)
                            .minimumScaleFactor(0.76)
                            .frame(width: quoteWidth, alignment: .leading)

                        ZStack {
                            if entry.showsDoodle, let image = loadDoodleImage() {
                                image
                                    .renderingMode(.template)
                                    .resizable()
                                    .interpolation(.high)
                                    .scaledToFit()
                                    .foregroundStyle(palette.ink)
                                    .padding(2)
                                    .accessibilityHidden(true)
                            } else {
                                WidgetAliyi(
                                    lineColor: palette.ink,
                                    bodyColor: palette.ink.opacity(0.10),
                                    size: min(64, max(44, artWidth * 0.72))
                                )
                            }
                        }
                        .frame(width: artWidth, height: proxy.size.height)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
                }

                // 底边手绘细线
                HStack(alignment: .center, spacing: 8) {
                    SketchUnderline(seed: 1.7)
                        .stroke(
                            palette.seal.opacity(0.52),
                            style: StrokeStyle(lineWidth: 1.5, lineCap: .round)
                        )
                        .frame(height: 5)
                        .accessibilityHidden(true)

                    Text("小石记")
                        .font(GrugFont.micro)
                        .foregroundStyle(palette.soft.opacity(0.85))
                        .lineLimit(1)
                }
            }
            .padding(16)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .containerBackground(for: .widget) { palette.background }
    }

    // MARK: 3. 桌面大号（.systemLarge · Grug 招牌涂鸦大组件）

    private var largeWidgetView: some View {
        ZStack {
            palette.background
            PaperGrain(color: palette.grain, density: 68)

            GeometryReader { proxy in
                let innerHeight = max(0, proxy.size.height - 40)
                let stageHeight = max(124, innerHeight * 0.49)

                VStack(alignment: .leading, spacing: 12) {
                    // 上半屏约 50% 大留白单色手绘涂鸦舞台
                    ZStack {
                        if entry.showsDoodle, let image = loadDoodleImage() {
                            image
                                .renderingMode(.template)
                                .resizable()
                                .interpolation(.high)
                                .scaledToFit()
                                .foregroundStyle(palette.ink)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .accessibilityHidden(true)
                        } else {
                            WidgetLargeEmptyStage(ink: palette.ink)
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: stageHeight)

                    // 下半屏：大字手写语录 + 手绘下划线 + 左下角极简 Grug 落款（小石记 · 5.11）
                    Text(entry.text)
                        .font(GrugFont.widgetLarge)
                        .lineSpacing(GrugFont.lineSpacing(for: .widgetLarge))
                        .tracking(GrugFont.tracking(for: .widgetLarge))
                        .foregroundStyle(palette.ink)
                        .multilineTextAlignment(.leading)
                        .lineLimit(4)
                        .minimumScaleFactor(0.76)
                        .frame(maxWidth: .infinity, alignment: .leading)

                    SketchUnderline(seed: 2.1)
                        .stroke(
                            palette.ink.opacity(0.45),
                            style: StrokeStyle(lineWidth: 1.7, lineCap: .round)
                        )
                        .frame(width: 88, height: 6)
                        .accessibilityHidden(true)

                    Spacer(minLength: 0)

                    HStack(alignment: .center, spacing: 8) {
                        Text("小石记 · \(entry.dotDateLabel)")
                            .font(GrugFont.label)
                            .foregroundStyle(palette.ink.opacity(0.80))
                            .monospacedDigit()
                            .lineLimit(1)

                        Spacer(minLength: 0)

                        themeStampBadge
                    }
                }
                .padding(20)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .containerBackground(for: .widget) { palette.background }
    }

    // MARK: 4. 锁屏矩形（.accessoryRectangular）

    private var lockScreenRectangularView: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 4) {
                GrugIcon(.sun, size: 11, lineWidth: 1.4)
                    .accessibilityHidden(true)
                Text(entry.dayLabel)
                    .font(GrugFont.micro)
                    .monospacedDigit()
                Text("·")
                    .font(GrugFont.micro)
                Text(entry.themeTitle)
                    .font(GrugFont.micro)
            }
            .opacity(0.82)
            .lineLimit(1)

            Text(entry.text)
                .font(GrugFont.lockScreen)
                .lineSpacing(2)
                .multilineTextAlignment(.leading)
                .lineLimit(3)
                .minimumScaleFactor(0.80)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .containerBackground(.clear, for: .widget)
    }

    // MARK: 5. 锁屏圆形（.accessoryCircular）

    private var lockScreenCircularView: some View {
        ZStack {
            AccessoryWidgetBackground()

            VStack(spacing: 2) {
                WidgetAliyi(
                    lineColor: .primary,
                    bodyColor: .primary.opacity(0.16),
                    size: 26
                )
                Text(entry.themeTitle)
                    .font(GrugFont.fixed(size: 10.5))
                    .lineLimit(1)
                    .minimumScaleFactor(0.82)
            }
            .padding(4)
        }
        .containerBackground(.clear, for: .widget)
    }

    // MARK: 6. 锁屏内联（.accessoryInline）

    private var lockScreenInlineView: some View {
        Label {
            Text(entry.text)
                .font(GrugFont.lockScreen)
                .lineLimit(1)
        } icon: {
            Image(systemName: "sun.horizon")
        }
        .containerBackground(.clear, for: .widget)
    }

    // MARK: 复用小部件

    private var themeStampBadge: some View {
        Text(entry.themeTitle)
            .font(GrugFont.label)
            .foregroundStyle(palette.seal)
            .padding(.horizontal, 8)
            .padding(.vertical, 2.5)
            .background(
                SketchFrame(wobble: 1.3, seed: 2.3)
                    .stroke(
                        palette.seal.opacity(0.58),
                        style: StrokeStyle(lineWidth: 1.3, lineCap: .round, lineJoin: .round)
                    )
            )
            .lineLimit(1)
    }

    private func loadDoodleImage() -> Image? {
        guard let path = entry.doodlePath,
              let uiImage = UIImage(contentsOfFile: path) else {
            return nil
        }
        return Image(uiImage: uiImage)
    }
}

// MARK: - Widget 定义

struct XiaoShiJiWidget: Widget {
    let kind: String = "XiaoShiJiWidget"

    var body: some WidgetConfiguration {
        AppIntentConfiguration(
            kind: kind,
            intent: XiaoShiJiWidgetIntent.self,
            provider: WisdomProvider()
        ) { entry in
            XiaoShiJiWidgetEntryView(entry: entry)
        }
        .configurationDisplayName("今日小石")
        .description("桌面与锁屏看一眼今天这一句，支持独立选纸色，中号与大号还能摆出你的当日涂鸦。")
        .supportedFamilies([
            .systemSmall,
            .systemMedium,
            .systemLarge,
            .accessoryRectangular,
            .accessoryCircular,
            .accessoryInline
        ])
        .contentMarginsDisabled()
    }
}

// MARK: - 预览（覆盖晨黄大号、多色桌面与三种锁屏尺寸）

#Preview("晨黄大号", as: .systemLarge) {
    XiaoShiJiWidget()
} timeline: {
    WisdomEntry(
        date: Date(),
        dayNumber: 20454,
        text: "先做五分钟，做不下去再说。",
        themeTitle: "动手",
        dayLabel: "12 月 27 日",
        compactDateLabel: "12/27",
        surface: .sunlit,
        doodlePath: nil,
        showsDoodle: true
    )
    WisdomEntry(
        date: Date().addingTimeInterval(60 * 60 * 24),
        dayNumber: 20455,
        text: "着急的时候，先喝口水，不急这三十秒。",
        themeTitle: "心气",
        dayLabel: "12 月 28 日",
        compactDateLabel: "12/28",
        surface: .terracotta,
        doodlePath: nil,
        showsDoodle: true
    )
}

#Preview("桌面中号", as: .systemMedium) {
    XiaoShiJiWidget()
} timeline: {
    WisdomEntry(
        date: Date(),
        dayNumber: 20454,
        text: "今天只捡一块小石头，捡完就够了。",
        themeTitle: "动手",
        dayLabel: "12 月 27 日",
        compactDateLabel: "12/27",
        surface: .forest,
        doodlePath: nil,
        showsDoodle: true
    )
    WisdomEntry(
        date: Date().addingTimeInterval(60 * 60 * 24),
        dayNumber: 20455,
        text: "慢一点没关系，只要今天也在往前挪。",
        themeTitle: "慢进",
        dayLabel: "12 月 28 日",
        compactDateLabel: "12/28",
        surface: .dusk,
        doodlePath: nil,
        showsDoodle: false
    )
}

#Preview("桌面小号", as: .systemSmall) {
    XiaoShiJiWidget()
} timeline: {
    WisdomEntry(
        date: Date(),
        dayNumber: 20454,
        text: "先做五分钟，做不下去再说。",
        themeTitle: "动手",
        dayLabel: "12 月 27 日",
        compactDateLabel: "12/27",
        surface: .paper,
        doodlePath: nil,
        showsDoodle: true
    )
    WisdomEntry(
        date: Date().addingTimeInterval(60 * 60 * 24),
        dayNumber: 20455,
        text: "累了就放一放，石头不会长腿跑掉。",
        themeTitle: "歇息",
        dayLabel: "12 月 28 日",
        compactDateLabel: "12/28",
        surface: .sky,
        doodlePath: nil,
        showsDoodle: true
    )
}

#Preview("锁屏矩形", as: .accessoryRectangular) {
    XiaoShiJiWidget()
} timeline: {
    WisdomEntry(
        date: Date(),
        dayNumber: 20454,
        text: "着急的时候，先喝口水，不急这三十秒。",
        themeTitle: "心气",
        dayLabel: "12 月 27 日",
        compactDateLabel: "12/27",
        surface: .system,
        doodlePath: nil,
        showsDoodle: false
    )
}

#Preview("锁屏圆形", as: .accessoryCircular) {
    XiaoShiJiWidget()
} timeline: {
    WisdomEntry(
        date: Date(),
        dayNumber: 20454,
        text: "先做五分钟，做不下去再说。",
        themeTitle: "动手",
        dayLabel: "12 月 27 日",
        compactDateLabel: "12/27",
        surface: .system,
        doodlePath: nil,
        showsDoodle: false
    )
}

#Preview("锁屏内联", as: .accessoryInline) {
    XiaoShiJiWidget()
} timeline: {
    WisdomEntry(
        date: Date(),
        dayNumber: 20454,
        text: "先做五分钟，做不下去再说。",
        themeTitle: "动手",
        dayLabel: "12 月 27 日",
        compactDateLabel: "12/27",
        surface: .system,
        doodlePath: nil,
        showsDoodle: false
    )
}
