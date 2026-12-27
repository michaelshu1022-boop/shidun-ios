//
//  XiaoShiJiWidget.swift
//  小石记 · XiaoShiJiWidget
//
//  桌面与锁屏「今日小石」小组件（Grug 极简呼吸感风格，覆盖全 6 种尺寸）：
//    - 桌面小号（.systemSmall）：纯色纸面 + 轻纸粒 + 左对齐大字手写语录 + 左下角极简落款 `小石记 · M.d`
//    - 桌面中号（.systemMedium）：左 64% 大字手写语录 + 右 36% 当日单色涂鸦 / 手绘叠石 + 左下角 `小石记 · M.d`
//    - 桌面大号（.systemLarge）：上半屏留白单色涂鸦舞台（无涂鸦时为手绘叠石与太阳）+ 下半屏大字手写语录与 `小石记 · M.d`
//    - 锁屏矩形（.accessoryRectangular）：透明底 + 手绘太阳与 `小石记 · M.d` + 高可读手写语录
//    - 锁屏圆形（.accessoryCircular）：AccessoryWidgetBackground 内迷你手绘叠石 + 当日日期号（如 `27`）
//    - 锁屏内联（.accessoryInline）：时间上方单行日出符号 + 今日语录精简预览
//
//  采用 AppIntentConfiguration 支持逐个小组件独立换纸色（10 套含薰衣草紫）与开关涂鸦；
//  只依赖 WidgetKit / SwiftUI / UIKit / AppIntents 与 Sources/Shared，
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
    let dayLabel: String
    let compactDateLabel: String
    let surface: PaperSurface
    let doodlePath: String?
    let showsDoodle: Bool

    /// Grug 风格极简点分日期（如 `5.11` / `12.27`），用于左下角手写落款 `小石记 · M.d`。
    var dotDateLabel: String {
        compactDateLabel.replacingOccurrences(of: "/", with: ".")
    }

    /// 当日公历日期号（如 `"27"`），用于锁屏圆形小组件。
    var dayOfMonthLabel: String {
        var gregorian = Calendar(identifier: .gregorian)
        gregorian.timeZone = Calendar.autoupdatingCurrent.timeZone
        let day = gregorian.component(.day, from: date)
        return "\(day)"
    }
}

// MARK: - AppIntent 时间线提供者

struct WisdomProvider: AppIntentTimelineProvider {
    typealias Entry = WisdomEntry
    typealias Intent = XiaoShiJiWidgetIntent

    func placeholder(in context: Context) -> WisdomEntry {
        let now = Date()
        let daily = DailyWisdom(calendar: .autoupdatingCurrent)
        let first = WisdomLibrary.all.first ?? .placeholder
        return WisdomEntry(
            date: now,
            dayNumber: daily.dayNumber(of: now),
            text: first.text,
            dayLabel: DateLabels.day(now),
            compactDateLabel: DateLabels.compactDay(now),
            surface: .lavender,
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

// MARK: - 小组件极简手绘叠石（无五官、自然三石叠放 + 细腻排线阴影）

/// 兼容旧引用的类型别名。
typealias WidgetAliyi = WidgetStone

/// 小组件专用手绘叠石：三块大小错落的天然河卵石稳稳叠放，辅以细腻钢笔排线阴影，纯粹一纸一墨。
struct WidgetStone: View {

    var lineColor: Color
    var bodyColor: Color
    var size: CGFloat = 64

    var body: some View {
        Canvas { context, canvasSize in
            let w = canvasSize.width
            let h = canvasSize.height
            let lw = max(1.25, w * 0.042)
            let hatchWidth = max(0.75, lw * 0.48)
            let strokeStyle = StrokeStyle(lineWidth: lw, lineCap: .round, lineJoin: .round)
            let hatchStyle = StrokeStyle(lineWidth: hatchWidth, lineCap: .round)
            let isCompact = w < 36

            // 1. 底层大石（宽厚稳重，微微左倾）
            var bottomStone = Path()
            bottomStone.move(to: CGPoint(x: w * 0.11, y: h * 0.74))
            bottomStone.addCurve(
                to: CGPoint(x: w * 0.48, y: h * 0.54),
                control1: CGPoint(x: w * 0.09, y: h * 0.59),
                control2: CGPoint(x: w * 0.25, y: h * 0.53)
            )
            bottomStone.addCurve(
                to: CGPoint(x: w * 0.90, y: h * 0.71),
                control1: CGPoint(x: w * 0.72, y: h * 0.54),
                control2: CGPoint(x: w * 0.91, y: h * 0.60)
            )
            bottomStone.addCurve(
                to: CGPoint(x: w * 0.51, y: h * 0.89),
                control1: CGPoint(x: w * 0.89, y: h * 0.85),
                control2: CGPoint(x: w * 0.73, y: h * 0.90)
            )
            bottomStone.addCurve(
                to: CGPoint(x: w * 0.11, y: h * 0.74),
                control1: CGPoint(x: w * 0.28, y: h * 0.89),
                control2: CGPoint(x: w * 0.13, y: h * 0.84)
            )
            bottomStone.closeSubpath()

            context.fill(bottomStone, with: .color(bodyColor))
            context.stroke(bottomStone, with: .color(lineColor), style: strokeStyle)

            // 底层大石右下弧面排线阴影
            var bottomHatch = Path()
            let bottomHatchSegments: [(CGPoint, CGPoint)] = isCompact
                ? [
                    (CGPoint(x: w * 0.62, y: h * 0.82), CGPoint(x: w * 0.72, y: h * 0.71)),
                    (CGPoint(x: w * 0.72, y: h * 0.81), CGPoint(x: w * 0.81, y: h * 0.70))
                ]
                : [
                    (CGPoint(x: w * 0.54, y: h * 0.84), CGPoint(x: w * 0.63, y: h * 0.74)),
                    (CGPoint(x: w * 0.62, y: h * 0.84), CGPoint(x: w * 0.72, y: h * 0.71)),
                    (CGPoint(x: w * 0.70, y: h * 0.82), CGPoint(x: w * 0.80, y: h * 0.69)),
                    (CGPoint(x: w * 0.78, y: h * 0.79), CGPoint(x: w * 0.84, y: h * 0.71))
                ]
            for (start, end) in bottomHatchSegments {
                bottomHatch.move(to: start)
                bottomHatch.addLine(to: end)
            }
            context.stroke(bottomHatch, with: .color(lineColor.opacity(0.45)), style: hatchStyle)

            // 2. 中层叠石（稍扁圆润，微微右偏平衡）
            var middleStone = Path()
            middleStone.move(to: CGPoint(x: w * 0.22, y: h * 0.45))
            middleStone.addCurve(
                to: CGPoint(x: w * 0.53, y: h * 0.30),
                control1: CGPoint(x: w * 0.21, y: h * 0.34),
                control2: CGPoint(x: w * 0.35, y: h * 0.29)
            )
            middleStone.addCurve(
                to: CGPoint(x: w * 0.80, y: h * 0.43),
                control1: CGPoint(x: w * 0.70, y: h * 0.31),
                control2: CGPoint(x: w * 0.81, y: h * 0.36)
            )
            middleStone.addCurve(
                to: CGPoint(x: w * 0.50, y: h * 0.54),
                control1: CGPoint(x: w * 0.79, y: h * 0.51),
                control2: CGPoint(x: w * 0.66, y: h * 0.55)
            )
            middleStone.addCurve(
                to: CGPoint(x: w * 0.22, y: h * 0.45),
                control1: CGPoint(x: w * 0.34, y: h * 0.54),
                control2: CGPoint(x: w * 0.23, y: h * 0.51)
            )
            middleStone.closeSubpath()

            context.fill(middleStone, with: .color(bodyColor))
            context.stroke(middleStone, with: .color(lineColor), style: strokeStyle)

            if !isCompact {
                var midHatch = Path()
                let midSegments: [(CGPoint, CGPoint)] = [
                    (CGPoint(x: w * 0.59, y: h * 0.50), CGPoint(x: w * 0.66, y: h * 0.41)),
                    (CGPoint(x: w * 0.66, y: h * 0.49), CGPoint(x: w * 0.73, y: h * 0.41)),
                    (CGPoint(x: w * 0.72, y: h * 0.46), CGPoint(x: w * 0.76, y: h * 0.41))
                ]
                for (start, end) in midSegments {
                    midHatch.move(to: start)
                    midHatch.addLine(to: end)
                }
                context.stroke(midHatch, with: .color(lineColor.opacity(0.42)), style: hatchStyle)
            }

            // 3. 顶层小鹅卵石（小巧轻盈，略向左微倾形成自然平衡）
            var topStone = Path()
            topStone.move(to: CGPoint(x: w * 0.35, y: h * 0.22))
            topStone.addCurve(
                to: CGPoint(x: w * 0.51, y: h * 0.11),
                control1: CGPoint(x: w * 0.35, y: h * 0.14),
                control2: CGPoint(x: w * 0.42, y: h * 0.10)
            )
            topStone.addCurve(
                to: CGPoint(x: w * 0.66, y: h * 0.21),
                control1: CGPoint(x: w * 0.60, y: h * 0.11),
                control2: CGPoint(x: w * 0.67, y: h * 0.15)
            )
            topStone.addCurve(
                to: CGPoint(x: w * 0.50, y: h * 0.30),
                control1: CGPoint(x: w * 0.65, y: h * 0.28),
                control2: CGPoint(x: w * 0.58, y: h * 0.30)
            )
            topStone.addCurve(
                to: CGPoint(x: w * 0.35, y: h * 0.22),
                control1: CGPoint(x: w * 0.42, y: h * 0.30),
                control2: CGPoint(x: w * 0.35, y: h * 0.27)
            )
            topStone.closeSubpath()

            context.fill(topStone, with: .color(bodyColor))
            context.stroke(topStone, with: .color(lineColor), style: strokeStyle)

            if !isCompact {
                var topHatch = Path()
                topHatch.move(to: CGPoint(x: w * 0.55, y: h * 0.26))
                topHatch.addLine(to: CGPoint(x: w * 0.61, y: h * 0.19))
                context.stroke(topHatch, with: .color(lineColor.opacity(0.40)), style: hatchStyle)

                // 地面微细托底影线
                var groundShadow = Path()
                groundShadow.move(to: CGPoint(x: w * 0.22, y: h * 0.94))
                groundShadow.addQuadCurve(
                    to: CGPoint(x: w * 0.80, y: h * 0.93),
                    control: CGPoint(x: w * 0.51, y: h * 0.96)
                )
                context.stroke(groundShadow, with: .color(lineColor.opacity(0.26)), style: hatchStyle)
            }
        }
        .frame(width: size, height: size * 0.92)
        .accessibilityHidden(true)
    }
}

/// 大号组件无涂鸦时的手绘留白舞台：天然叠石 + 当日随机手绘小图标 + 微弯地平线（纯粹一纸一墨）。
private struct WidgetLargeEmptyStage: View {

    var ink: Color
    var dayNumber: Int = 0

    var body: some View {
        ZStack {
            // 手绘微弯地面线 + 两粒小碎石
            Canvas { context, size in
                let w = size.width
                let h = size.height

                var ground = Path()
                ground.move(to: CGPoint(x: w * 0.14, y: h * 0.85))
                ground.addCurve(
                    to: CGPoint(x: w * 0.86, y: h * 0.83),
                    control1: CGPoint(x: w * 0.36, y: h * 0.80),
                    control2: CGPoint(x: w * 0.66, y: h * 0.87)
                )
                context.stroke(
                    ground,
                    with: .color(ink.opacity(0.30)),
                    style: StrokeStyle(lineWidth: 1.5, lineCap: .round)
                )

                let pebble1 = CGRect(x: w * 0.19, y: h * 0.77, width: 8, height: 5)
                let pebble2 = CGRect(x: w * 0.75, y: h * 0.77, width: 6, height: 4.5)
                context.stroke(
                    Path(ellipseIn: pebble1),
                    with: .color(ink.opacity(0.34)),
                    style: StrokeStyle(lineWidth: 1.25, lineCap: .round)
                )
                context.stroke(
                    Path(ellipseIn: pebble2),
                    with: .color(ink.opacity(0.28)),
                    style: StrokeStyle(lineWidth: 1.15, lineCap: .round)
                )
            }
            .allowsHitTesting(false)

            HStack(alignment: .bottom, spacing: 20) {
                WidgetStone(
                    lineColor: ink,
                    bodyColor: ink.opacity(0.08),
                    size: 94
                )
                .padding(.bottom, 6)

                VStack(spacing: 6) {
                    GrugDailyDoodleIcon(dayNumber: dayNumber, size: 36, lineWidth: 1.8)
                        .foregroundStyle(ink.opacity(0.80))
                        .rotationEffect(.degrees(GrugDailyDoodleKind.tiltDegrees(forDayNumber: dayNumber)))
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
        .accessibilityLabel("小石记，\(entry.dayLabel)：\(entry.text)")
    }

    // MARK: 1. 桌面小号（.systemSmall）

    private var smallWidgetView: some View {
        ZStack {
            palette.background
            PaperGrain(color: palette.grain, density: 36)

            VStack(alignment: .leading, spacing: 8) {
                Text(entry.text)
                    .font(GrugFont.widgetSmall)
                    .lineSpacing(GrugFont.lineSpacing(for: .widgetSmall))
                    .tracking(GrugFont.tracking(for: .widgetSmall))
                    .foregroundStyle(palette.ink)
                    .multilineTextAlignment(.leading)
                    .lineLimit(5)
                    .minimumScaleFactor(0.76)
                    .frame(maxWidth: .infinity, alignment: .leading)

                Spacer(minLength: 4)

                SketchUnderline(seed: 1.3)
                    .stroke(
                        palette.ink.opacity(0.36),
                        style: StrokeStyle(lineWidth: 1.4, lineCap: .round)
                    )
                    .frame(width: 44, height: 5)
                    .accessibilityHidden(true)

                HStack(spacing: 4) {
                    GrugDailyDoodleIcon(dayNumber: entry.dayNumber, size: 12, lineWidth: 1.2)
                        .foregroundStyle(palette.soft)
                        .rotationEffect(.degrees(GrugDailyDoodleKind.tiltDegrees(forDayNumber: entry.dayNumber)))
                        .accessibilityHidden(true)

                    Text("小石记 · \(entry.dotDateLabel)")
                        .font(GrugFont.micro)
                        .foregroundStyle(palette.soft)
                        .lineLimit(1)
                }
            }
            .padding(16)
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
                // 主区：左 64% 大字手写语录 + 右 36% 当日单色涂鸦 / 极简手绘叠石
                GeometryReader { proxy in
                    let spacing: CGFloat = 12
                    let usableWidth = max(0, proxy.size.width - spacing)
                    let quoteWidth = usableWidth * 0.64
                    let artWidth = usableWidth * 0.36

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
                                WidgetStone(
                                    lineColor: palette.ink,
                                    bodyColor: palette.ink.opacity(0.09),
                                    size: min(68, max(46, artWidth * 0.72))
                                )
                            }
                        }
                        .frame(width: artWidth, height: proxy.size.height)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
                }

                // 底部极简落款 + 当日手绘图标 + 手绘细线
                HStack(alignment: .center, spacing: 8) {
                    HStack(spacing: 4) {
                        GrugDailyDoodleIcon(dayNumber: entry.dayNumber, size: 12.5, lineWidth: 1.25)
                            .foregroundStyle(palette.soft)
                            .rotationEffect(.degrees(GrugDailyDoodleKind.tiltDegrees(forDayNumber: entry.dayNumber)))
                            .accessibilityHidden(true)

                        Text("小石记 · \(entry.dotDateLabel)")
                            .font(GrugFont.micro)
                            .foregroundStyle(palette.soft)
                            .lineLimit(1)
                    }

                    SketchUnderline(seed: 1.7)
                        .stroke(
                            palette.ink.opacity(0.28),
                            style: StrokeStyle(lineWidth: 1.35, lineCap: .round)
                        )
                        .frame(width: 48, height: 5)
                        .accessibilityHidden(true)

                    Spacer(minLength: 0)
                }
            }
            .padding(16)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .containerBackground(for: .widget) { palette.background }
    }

    // MARK: 3. 桌面大号（.systemLarge · Grug 招牌留白涂鸦大组件）

    private var largeWidgetView: some View {
        ZStack {
            palette.background
            PaperGrain(color: palette.grain, density: 64)

            GeometryReader { proxy in
                let innerHeight = max(0, proxy.size.height - 40)
                let stageHeight = max(124, innerHeight * 0.50)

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
                            WidgetLargeEmptyStage(ink: palette.ink, dayNumber: entry.dayNumber)
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: stageHeight)

                    // 下半屏：左对齐大字手写语录 + 手绘细线 + 左下角极简落款 `小石记 · M.d`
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
                            palette.ink.opacity(0.38),
                            style: StrokeStyle(lineWidth: 1.6, lineCap: .round)
                        )
                        .frame(width: 78, height: 6)
                        .accessibilityHidden(true)

                    Spacer(minLength: 0)

                    HStack(spacing: 5) {
                        GrugDailyDoodleIcon(dayNumber: entry.dayNumber, size: 14, lineWidth: 1.35)
                            .foregroundStyle(palette.soft)
                            .rotationEffect(.degrees(GrugDailyDoodleKind.tiltDegrees(forDayNumber: entry.dayNumber)))
                            .accessibilityHidden(true)

                        Text("小石记 · \(entry.dotDateLabel)")
                            .font(GrugFont.label)
                            .foregroundStyle(palette.soft)
                            .lineLimit(1)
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
                GrugDailyDoodleIcon(dayNumber: entry.dayNumber, size: 11.5, lineWidth: 1.35)
                    .rotationEffect(.degrees(GrugDailyDoodleKind.tiltDegrees(forDayNumber: entry.dayNumber)))
                    .accessibilityHidden(true)
                Text("小石记 · \(entry.dotDateLabel)")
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

    // MARK: 5. 锁屏圆形（.accessoryCircular · 叠石 + 当日日期号）

    private var lockScreenCircularView: some View {
        let digitTilt = (GrugDailyDoodleKind.tiltDegrees(forDayNumber: entry.dayNumber &+ 37) / 6.0) * 2.2
        return ZStack {
            AccessoryWidgetBackground()

            VStack(spacing: 1) {
                WidgetStone(
                    lineColor: .primary,
                    bodyColor: .primary.opacity(0.14),
                    size: 24
                )
                Text(entry.dayOfMonthLabel)
                    .font(GrugFont.fixed(size: 12.5))
                    .rotationEffect(.degrees(digitTilt))
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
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

    // MARK: 复用读取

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
        .description("桌面与锁屏看一眼今天这一句，支持 10 套纸色独立搭配，中号与大号还能摆出你的当日涂鸦。")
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

// MARK: - 预览（覆盖薰衣草紫/晨黄大号、多色桌面与三种锁屏尺寸）

#Preview("薰衣草大号", as: .systemLarge) {
    XiaoShiJiWidget()
} timeline: {
    WisdomEntry(
        date: Date(),
        dayNumber: 20454,
        text: "好事发生时就安静开心，坏事来了就在里面找一颗小糖。",
        dayLabel: "12 月 27 日",
        compactDateLabel: "12/27",
        surface: .lavender,
        doodlePath: nil,
        showsDoodle: true
    )
    WisdomEntry(
        date: Date().addingTimeInterval(60 * 60 * 24),
        dayNumber: 20455,
        text: "着急的时候，先喝口水，不急这三十秒。",
        dayLabel: "12 月 28 日",
        compactDateLabel: "12/28",
        surface: .sunlit,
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
        dayLabel: "12 月 28 日",
        compactDateLabel: "12/28",
        surface: .lavender,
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
        dayLabel: "12 月 27 日",
        compactDateLabel: "12/27",
        surface: .system,
        doodlePath: nil,
        showsDoodle: false
    )
}
