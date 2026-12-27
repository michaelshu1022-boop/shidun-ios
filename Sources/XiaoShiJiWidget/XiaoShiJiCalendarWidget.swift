//
//  XiaoShiJiCalendarWidget.swift
//  小石记 · XiaoShiJiWidget
//
//  手绘风格桌面月历小组件（支持小号 / 中号 / 大号 3 种桌面尺寸，独立 10 套纸色）：
//    - 桌面小号（.systemSmall）：手绘迷你月历，7 列点阵一眼看清本月哪几天有手帐记录，今日朱砂圈高亮
//    - 桌面中号（.systemMedium）：左 64% 手绘月历数字格（带手绘墨圈与微点）+ 右 36% 月份大字、叠石、统计与图例
//    - 桌面大号（.systemLarge）：完整手绘手帐月历，手绘分隔线 + 手绘墨圈 + 笔迹点/贴图小方点 + 今日双层手绘圈
//
//  读取 App Group 共享的 `JournalCalendarIndex.load()`，以 `DailyWisdom.dayNumber(of:)` 精确映射日期，
//  每天午夜自动刷新时间线；点击直达 `xiaoshiji://calendar`。
//

import AppIntents
import SwiftUI
import WidgetKit

// MARK: - 日历网格单元与时间线条目

struct CalendarDayCell: Identifiable, Hashable, Sendable {
    /// 网格槽位唯一标识（含前后空白格）。
    let id: Int
    /// 公历日号（1...31）；`nil` 表示月初或月末的空白补齐格。
    let dayOfMonth: Int?
    /// 对应 `DailyWisdom.dayNumber(of:)`；空白格为 `nil`。
    let dayNumber: Int?
    /// 当日记录状态（随感 / 涂鸦 / 照片）。
    let status: JournalDayStatus
    let isToday: Bool
    let isFuture: Bool

    static func blank(slot: Int) -> CalendarDayCell {
        CalendarDayCell(
            id: slot,
            dayOfMonth: nil,
            dayNumber: nil,
            status: JournalDayStatus(),
            isToday: false,
            isFuture: false
        )
    }
}

struct CalendarEntry: TimelineEntry, Sendable {
    let date: Date
    let year: Int
    let month: Int
    let dayOfMonth: Int
    let todayDayNumber: Int
    let surface: PaperSurface
    /// 按周一到周日对齐后的完整网格（长度必为 7 的整数倍，4~6 行）。
    let cells: [CalendarDayCell]
    /// 本月有任意手帐记录（写字 / 画画 / 贴图）的总天数。
    let recordedDaysCount: Int

    var weekRows: [[CalendarDayCell]] {
        stride(from: 0, to: cells.count, by: 7).map { start in
            Array(cells[start..<min(start + 7, cells.count)])
        }
    }

    /// 极简落款日期（如 `12.27`）。
    var dotDateLabel: String {
        "\(month).\(dayOfMonth)"
    }
}

// MARK: - AppIntent 时间线提供者

struct CalendarProvider: AppIntentTimelineProvider {
    typealias Entry = CalendarEntry
    typealias Intent = XiaoShiJiCalendarWidgetIntent

    func placeholder(in context: Context) -> CalendarEntry {
        let now = Date()
        let sampleStatuses = Self.sampleMonthStatuses(around: now)
        return Self.buildEntry(for: now, surface: .lavender, index: sampleStatuses)
    }

    func snapshot(for configuration: XiaoShiJiCalendarWidgetIntent, in context: Context) async -> CalendarEntry {
        let now = Date()
        let surface = resolveSurface(for: configuration)
        let index = JournalCalendarIndex.load()
        if context.isPreview && index.isEmpty {
            return Self.buildEntry(for: now, surface: surface, index: Self.sampleMonthStatuses(around: now))
        }
        return Self.buildEntry(for: now, surface: surface, index: index)
    }

    func timeline(for configuration: XiaoShiJiCalendarWidgetIntent, in context: Context) async -> Timeline<CalendarEntry> {
        let now = Date()
        let surface = resolveSurface(for: configuration)
        let index = JournalCalendarIndex.load()

        let calendar = Calendar.autoupdatingCurrent
        let startOfToday = calendar.startOfDay(for: now)
        let nextMidnight = calendar.date(byAdding: .day, value: 1, to: startOfToday)
            ?? now.addingTimeInterval(60 * 60 * 24)

        let todayEntry = Self.buildEntry(for: now, surface: surface, index: index)
        let tomorrowEntry = Self.buildEntry(for: nextMidnight, surface: surface, index: index)

        return Timeline(entries: [todayEntry, tomorrowEntry], policy: .after(nextMidnight))
    }

    private func resolveSurface(for configuration: XiaoShiJiCalendarWidgetIntent) -> PaperSurface {
        let appSurface = PreferencesStore.snapshot().surface
        return configuration.surface.resolvedSurface(fallback: appSurface)
    }

    // MARK: 月历构建（纯公历周一为首列）

    static func buildEntry(
        for referenceDate: Date,
        surface: PaperSurface,
        index: [Int: JournalDayStatus]
    ) -> CalendarEntry {
        var gregorian = Calendar(identifier: .gregorian)
        gregorian.timeZone = Calendar.autoupdatingCurrent.timeZone

        let daily = DailyWisdom(calendar: .autoupdatingCurrent)
        let todayDayNumber = daily.dayNumber(of: referenceDate)

        let parts = gregorian.dateComponents([.year, .month, .day], from: referenceDate)
        let year = parts.year ?? 2026
        let month = parts.month ?? 1
        let currentDay = parts.day ?? 1

        var firstComponents = DateComponents()
        firstComponents.year = year
        firstComponents.month = month
        firstComponents.day = 1
        firstComponents.hour = 12

        let firstOfMonth = gregorian.date(from: firstComponents) ?? referenceDate
        let daysInMonth = gregorian.range(of: .day, in: .month, for: firstOfMonth)?.count ?? 30

        // Gregorian weekday: 1 = 周日, 2 = 周一 ... 7 = 周六 -> 周一起始偏移 0...6
        let firstWeekday = gregorian.component(.weekday, from: firstOfMonth)
        let leadingBlanks = (firstWeekday + 5) % 7

        var cells: [CalendarDayCell] = []
        cells.reserveCapacity(42)

        for slot in 0..<leadingBlanks {
            cells.append(.blank(slot: slot))
        }

        var recordedDays = 0
        for day in 1...daysInMonth {
            var dayComponents = DateComponents()
            dayComponents.year = year
            dayComponents.month = month
            dayComponents.day = day
            dayComponents.hour = 12

            let cellDate = gregorian.date(from: dayComponents) ?? firstOfMonth
            let dayNum = daily.dayNumber(of: cellDate)
            let status = index[dayNum] ?? JournalDayStatus()
            if status.hasAnyContent {
                recordedDays += 1
            }

            cells.append(
                CalendarDayCell(
                    id: leadingBlanks + day - 1,
                    dayOfMonth: day,
                    dayNumber: dayNum,
                    status: status,
                    isToday: dayNum == todayDayNumber,
                    isFuture: dayNum > todayDayNumber
                )
            )
        }

        let remainder = cells.count % 7
        if remainder != 0 {
            let trailing = 7 - remainder
            let baseSlot = cells.count
            for offset in 0..<trailing {
                cells.append(.blank(slot: baseSlot + offset))
            }
        }

        return CalendarEntry(
            date: referenceDate,
            year: year,
            month: month,
            dayOfMonth: currentDay,
            todayDayNumber: todayDayNumber,
            surface: surface,
            cells: cells,
            recordedDaysCount: recordedDays
        )
    }

    /// 供组件库占位与空白预览展示的手绘记录样例（仅用于画廊预览，不写入磁盘）。
    static func sampleMonthStatuses(around referenceDate: Date) -> [Int: JournalDayStatus] {
        var gregorian = Calendar(identifier: .gregorian)
        gregorian.timeZone = Calendar.autoupdatingCurrent.timeZone

        let daily = DailyWisdom(calendar: .autoupdatingCurrent)
        let parts = gregorian.dateComponents([.year, .month, .day], from: referenceDate)
        let year = parts.year ?? 2026
        let month = parts.month ?? 1
        let today = max(1, parts.day ?? 15)

        let samples: [(Int, JournalDayStatus)] = [
            (2, JournalDayStatus(hasNote: true, hasDoodle: false, photoCount: 0)),
            (4, JournalDayStatus(hasNote: true, hasDoodle: true, photoCount: 1)),
            (6, JournalDayStatus(hasNote: false, hasDoodle: true, photoCount: 0)),
            (9, JournalDayStatus(hasNote: true, hasDoodle: false, photoCount: 2)),
            (12, JournalDayStatus(hasNote: true, hasDoodle: true, photoCount: 0)),
            (15, JournalDayStatus(hasNote: false, hasDoodle: false, photoCount: 1)),
            (18, JournalDayStatus(hasNote: true, hasDoodle: true, photoCount: 1)),
            (21, JournalDayStatus(hasNote: true, hasDoodle: false, photoCount: 0)),
            (today, JournalDayStatus(hasNote: true, hasDoodle: true, photoCount: 1))
        ]

        var map: [Int: JournalDayStatus] = [:]
        for (day, status) in samples where day <= today {
            var comps = DateComponents()
            comps.year = year
            comps.month = month
            comps.day = day
            comps.hour = 12
            if let date = gregorian.date(from: comps) {
                map[daily.dayNumber(of: date)] = status
            }
        }
        return map
    }
}

// MARK: - 日历专用手绘基础笔触图形（一笔圆头墨迹，全部 Sendable）

/// 一笔手画的微歪墨圈：收口略微错开，每个日期带确定性种子，绝不呆板。
private struct SketchInkRing: Shape, Sendable {
    let seed: CGFloat

    init(seed: CGFloat = 0) {
        self.seed = seed
    }

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let w = rect.width
        let h = rect.height
        guard w > 3, h > 3 else { return path }

        let cx = rect.midX
        let cy = rect.midY
        let rx = w * 0.45
        let ry = h * 0.45

        let steps = 20
        for i in 0...steps {
            let progress = CGFloat(i) / CGFloat(steps)
            // 略多画 ~14° 形成手写圈的自然搭尾感
            let angle = -CGFloat.pi * 0.62 + progress * CGFloat.pi * 2.08
            let wobble = 1.0
                + 0.055 * sin(angle * 2.0 + seed * 1.7)
                + 0.035 * cos(angle * 3.0 - seed * 1.1)
            let radiusDrift = progress > 0.9 ? (progress - 0.9) * 0.45 : 0
            let px = cx + cos(angle) * rx * (wobble + radiusDrift)
            let py = cy + sin(angle) * ry * (wobble - radiusDrift * 0.5)
            if i == 0 {
                path.move(to: CGPoint(x: px, y: py))
            } else {
                path.addLine(to: CGPoint(x: px, y: py))
            }
        }
        return path
    }
}

/// 一颗手绘有机实心小墨点（像蘸墨点在纸上的微椭圆笔点）。
private struct SketchInkDot: Shape, Sendable {
    let seed: CGFloat

    init(seed: CGFloat = 0) {
        self.seed = seed
    }

    func path(in rect: CGRect) -> Path {
        let w = rect.width
        let h = rect.height
        guard w > 1, h > 1 else { return Path() }

        let dx = sin(seed * 1.9) * w * 0.06
        let dy = cos(seed * 2.3) * h * 0.06
        var path = Path()
        path.move(to: CGPoint(x: rect.minX + w * 0.14 + dx, y: rect.midY + dy))
        path.addCurve(
            to: CGPoint(x: rect.midX - dx * 0.5, y: rect.minY + h * 0.10),
            control1: CGPoint(x: rect.minX + w * 0.08, y: rect.minY + h * 0.18),
            control2: CGPoint(x: rect.minX + w * 0.28, y: rect.minY + h * 0.08)
        )
        path.addCurve(
            to: CGPoint(x: rect.maxX - w * 0.10, y: rect.midY - dy * 0.5),
            control1: CGPoint(x: rect.maxX - w * 0.24, y: rect.minY + h * 0.10),
            control2: CGPoint(x: rect.maxX - w * 0.08, y: rect.minY + h * 0.26)
        )
        path.addCurve(
            to: CGPoint(x: rect.midX + dx * 0.4, y: rect.maxY - h * 0.10),
            control1: CGPoint(x: rect.maxX - w * 0.08, y: rect.maxY - h * 0.22),
            control2: CGPoint(x: rect.maxX - w * 0.26, y: rect.maxY - h * 0.08)
        )
        path.addCurve(
            to: CGPoint(x: rect.minX + w * 0.14 + dx, y: rect.midY + dy),
            control1: CGPoint(x: rect.minX + w * 0.26, y: rect.maxY - h * 0.08),
            control2: CGPoint(x: rect.minX + w * 0.10, y: rect.maxY - h * 0.26)
        )
        path.closeSubpath()
        return path
    }
}

/// 一颗手绘微歪小方点（代表当日有贴照片）。
private struct SketchPhotoSquare: Shape, Sendable {
    let seed: CGFloat

    init(seed: CGFloat = 0) {
        self.seed = seed
    }

    func path(in rect: CGRect) -> Path {
        let w = rect.width
        let h = rect.height
        guard w > 1, h > 1 else { return Path() }

        let j = sin(seed * 1.3) * 0.08
        var path = Path()
        path.move(to: CGPoint(x: rect.minX + w * (0.14 + j), y: rect.minY + h * 0.14))
        path.addLine(to: CGPoint(x: rect.maxX - w * 0.12, y: rect.minY + h * (0.16 - j)))
        path.addLine(to: CGPoint(x: rect.maxX - w * (0.14 + j), y: rect.maxY - h * 0.12))
        path.addLine(to: CGPoint(x: rect.minX + w * 0.12, y: rect.maxY - h * (0.15 - j)))
        path.closeSubpath()
        return path
    }
}

// MARK: - 日历小组件入口视图

struct XiaoShiJiCalendarWidgetEntryView: View {

    private static let weekdays = ["一", "二", "三", "四", "五", "六", "日"]

    var entry: CalendarEntry
    @Environment(\.widgetFamily) private var family
    @Environment(\.colorScheme) private var systemColorScheme

    private var palette: SurfacePalette {
        SurfacePalette(surface: entry.surface, colorScheme: systemColorScheme)
    }

    var body: some View {
        Group {
            switch family {
            case .systemSmall:
                smallCalendarView
            case .systemMedium:
                mediumCalendarView
            case .systemLarge:
                largeCalendarView
            default:
                smallCalendarView
            }
        }
        .widgetURL(URL(string: "xiaoshiji://calendar"))
        .accessibilityElement(children: .combine)
        .accessibilityLabel("小石手绘日历，\(entry.year) 年 \(entry.month) 月，本月已记录 \(entry.recordedDaysCount) 天")
    }

    // MARK: 1. 桌面小号（.systemSmall · 手绘迷你月历点阵）

    private var smallCalendarView: some View {
        let rows = entry.weekRows
        return ZStack {
            palette.background
            PaperGrain(color: palette.grain, density: 34)

            VStack(alignment: .leading, spacing: 5) {
                // 顶部：手写 `12月` + 今日随机小图标 + 本月记录天数 `8 天`
                HStack(alignment: .center, spacing: 4) {
                    Text("\(entry.month)月")
                        .font(GrugFont.fixed(size: 16))
                        .foregroundStyle(palette.ink)
                        .shadow(color: palette.ink.opacity(0.15), radius: 0, x: 0.25, y: 0.2)
                        .rotationEffect(.degrees(-0.6))
                        .lineLimit(1)

                    GrugDailyDoodleIcon(dayNumber: entry.todayDayNumber, size: 13, lineWidth: 1.25)
                        .foregroundStyle(palette.seal.opacity(0.88))
                        .rotationEffect(.degrees(GrugDailyDoodleKind.tiltDegrees(forDayNumber: entry.todayDayNumber)))
                        .accessibilityHidden(true)

                    Spacer(minLength: 0)

                    Text("\(entry.recordedDaysCount) 天")
                        .font(GrugFont.fixed(size: 11))
                        .foregroundStyle(palette.soft)
                        .lineLimit(1)
                }

                // 手绘细横线
                SketchUnderline(seed: 3.1)
                    .stroke(
                        palette.ink.opacity(0.32),
                        style: StrokeStyle(lineWidth: 1.25, lineCap: .round)
                    )
                    .frame(height: 4)
                    .accessibilityHidden(true)

                // 星期微型表头
                HStack(spacing: 0) {
                    ForEach(Self.weekdays, id: \.self) { label in
                        Text(label)
                            .font(GrugFont.fixed(size: 8.5))
                            .foregroundStyle(palette.soft.opacity(0.75))
                            .frame(maxWidth: .infinity)
                    }
                }
                .padding(.top, 1)

                // 主体 7 列手绘日期点阵
                VStack(spacing: 2) {
                    ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                        HStack(spacing: 0) {
                            ForEach(row) { cell in
                                smallDayDotCell(cell)
                                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                            }
                        }
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .padding(.horizontal, 13)
            .padding(.vertical, 12)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .containerBackground(for: .widget) { palette.background }
    }

    @ViewBuilder
    private func smallDayDotCell(_ cell: CalendarDayCell) -> some View {
        if let day = cell.dayOfMonth {
            let seed = CGFloat(day) * 0.93 + CGFloat(entry.month) * 0.41
            ZStack {
                if cell.isToday {
                    SketchInkRing(seed: seed)
                        .stroke(
                            palette.seal,
                            style: StrokeStyle(lineWidth: 1.45, lineCap: .round, lineJoin: .round)
                        )
                        .frame(width: 13.5, height: 13.5)

                    if cell.status.hasAnyContent {
                        SketchInkDot(seed: seed)
                            .fill(palette.seal)
                            .frame(width: 6.5, height: 6.5)
                    } else {
                        SketchInkDot(seed: seed)
                            .fill(palette.seal.opacity(0.38))
                            .frame(width: 3.5, height: 3.5)
                    }
                } else if cell.status.hasAnyContent {
                    SketchInkRing(seed: seed)
                        .stroke(
                            palette.ink.opacity(0.42),
                            style: StrokeStyle(lineWidth: 1.0, lineCap: .round)
                        )
                        .frame(width: 12.5, height: 12.5)

                    SketchInkDot(seed: seed)
                        .fill(palette.ink)
                        .frame(width: 6.5, height: 6.5)
                } else if cell.isFuture {
                    Circle()
                        .fill(palette.ink.opacity(0.14))
                        .frame(width: 2.6, height: 2.6)
                } else {
                    Circle()
                        .fill(palette.ink.opacity(0.28))
                        .frame(width: 3.2, height: 3.2)
                }
            }
        } else {
            Color.clear
        }
    }

    // MARK: 2. 桌面中号（.systemMedium · 左 64% 月历 + 右 36% 手帐摘要）

    private var mediumCalendarView: some View {
        let rows = entry.weekRows
        return ZStack {
            palette.background
            PaperGrain(color: palette.grain, density: 46)

            GeometryReader { proxy in
                let dividerWidth: CGFloat = 10
                let usableWidth = max(0, proxy.size.width - dividerWidth)
                let leftWidth = usableWidth * 0.64
                let rightWidth = usableWidth * 0.36

                HStack(spacing: 0) {
                    // 左侧 64%：手绘月历网格（表头 + 手绘倾斜数字 + 有记录墨圈与微点）
                    VStack(spacing: 3) {
                        HStack(spacing: 0) {
                            ForEach(Self.weekdays, id: \.self) { label in
                                Text(label)
                                    .font(GrugFont.fixed(size: 9.5))
                                    .foregroundStyle(palette.soft.opacity(0.85))
                                    .frame(maxWidth: .infinity)
                            }
                        }

                        SketchUnderline(seed: 4.1)
                            .stroke(
                                palette.ink.opacity(0.24),
                                style: StrokeStyle(lineWidth: 1.1, lineCap: .round)
                            )
                            .frame(height: 3)
                            .accessibilityHidden(true)

                        VStack(spacing: 1) {
                            ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                                HStack(spacing: 0) {
                                    ForEach(row) { cell in
                                        mediumDayCell(cell)
                                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                                    }
                                }
                            }
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                    .frame(width: leftWidth, height: proxy.size.height)

                    // 竖向手绘细分隔线
                    SketchLine(seed: 2.7)
                        .stroke(
                            palette.ink.opacity(0.18),
                            style: StrokeStyle(lineWidth: 1.15, lineCap: .round)
                        )
                        .frame(width: 4)
                        .padding(.horizontal, 3)
                        .padding(.vertical, 4)
                        .accessibilityHidden(true)

                    // 右侧 36%：手写月份大字 + 今日手绘小图章与叠石 + 本月记录天数 + 极简图例
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(alignment: .firstTextBaseline, spacing: 4) {
                            Text("\(entry.month)月")
                                .font(GrugFont.fixed(size: 22))
                                .foregroundStyle(palette.ink)
                                .shadow(color: palette.ink.opacity(0.16), radius: 0, x: 0.3, y: 0.25)
                                .rotationEffect(.degrees(-0.6))
                                .lineLimit(1)
                                .minimumScaleFactor(0.85)

                            Text("\(entry.year)")
                                .font(GrugFont.fixed(size: 10))
                                .foregroundStyle(palette.soft.opacity(0.85))
                                .lineLimit(1)
                        }

                        Spacer(minLength: 0)

                        HStack(alignment: .center, spacing: 6) {
                            Spacer(minLength: 0)

                            WidgetStone(
                                lineColor: palette.ink,
                                bodyColor: palette.ink.opacity(0.09),
                                size: 32
                            )

                            ZStack {
                                SketchInkRing(seed: CGFloat(entry.dayOfMonth) * 0.71)
                                    .stroke(
                                        palette.seal.opacity(0.52),
                                        style: StrokeStyle(lineWidth: 1.1, lineCap: .round)
                                    )
                                    .frame(width: 30, height: 30)

                                GrugDailyDoodleIcon(dayNumber: entry.todayDayNumber, size: 18, lineWidth: 1.45)
                                    .foregroundStyle(palette.seal)
                                    .rotationEffect(.degrees(GrugDailyDoodleKind.tiltDegrees(forDayNumber: entry.todayDayNumber)))
                            }
                            .accessibilityHidden(true)

                            Spacer(minLength: 0)
                        }

                        Spacer(minLength: 0)

                        Text("已记 \(entry.recordedDaysCount) 天")
                            .font(GrugFont.fixed(size: 12))
                            .foregroundStyle(palette.ink.opacity(0.88))
                            .lineLimit(1)

                        HStack(spacing: 4) {
                            SketchInkRing(seed: 1.2)
                                .stroke(
                                    palette.ink.opacity(0.75),
                                    style: StrokeStyle(lineWidth: 1.1, lineCap: .round)
                                )
                                .frame(width: 9, height: 9)
                                .accessibilityHidden(true)

                            Text("圈 = 有记录")
                                .font(GrugFont.fixed(size: 9.5))
                                .foregroundStyle(palette.soft)
                                .lineLimit(1)
                                .minimumScaleFactor(0.82)
                        }
                    }
                    .padding(.leading, 4)
                    .frame(width: rightWidth, height: proxy.size.height, alignment: .topLeading)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .containerBackground(for: .widget) { palette.background }
    }

    @ViewBuilder
    private func mediumDayCell(_ cell: CalendarDayCell) -> some View {
        if let day = cell.dayOfMonth {
            let seed = CGFloat(day) * 1.17 + CGFloat(entry.month) * 0.53
            let hasContent = cell.status.hasAnyContent
            let dayNum = cell.dayNumber ?? (entry.todayDayNumber + day)
            let digitColor = cell.isToday
                ? palette.seal
                : (cell.isFuture ? palette.soft.opacity(0.45) : palette.ink.opacity(hasContent ? 0.96 : 0.74))
            let isEmphasized = cell.isToday || hasContent

            ZStack {
                if cell.isToday {
                    Circle()
                        .fill(palette.seal.opacity(hasContent ? 0.16 : 0.10))
                        .frame(width: 19, height: 19)

                    SketchInkRing(seed: seed)
                        .stroke(
                            palette.seal,
                            style: StrokeStyle(lineWidth: 1.4, lineCap: .round, lineJoin: .round)
                        )
                        .frame(width: 21.5, height: 21.5)

                    SketchInkRing(seed: seed + 2.9)
                        .stroke(
                            palette.seal.opacity(0.55),
                            style: StrokeStyle(lineWidth: 0.9, lineCap: .round, lineJoin: .round)
                        )
                        .frame(width: 18, height: 18)
                } else if hasContent {
                    Circle()
                        .fill(palette.ink.opacity(0.055))
                        .frame(width: 18.5, height: 18.5)

                    SketchInkRing(seed: seed)
                        .stroke(
                            palette.ink.opacity(0.76),
                            style: StrokeStyle(lineWidth: 1.2, lineCap: .round, lineJoin: .round)
                        )
                        .frame(width: 20, height: 20)
                }

                VStack(spacing: 0) {
                    Text("\(day)")
                        .font(GrugFont.fixed(size: isEmphasized ? 11 : 10.5))
                        .foregroundStyle(digitColor)
                        .shadow(
                            color: cell.isFuture ? .clear : digitColor.opacity(isEmphasized ? 0.22 : 0.10),
                            radius: 0,
                            x: 0.25,
                            y: 0.2
                        )
                        .rotationEffect(.degrees(Self.handwrittenDigitTilt(for: dayNum)))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)

                    if hasContent {
                        SketchInkDot(seed: seed)
                            .fill(cell.isToday ? palette.seal : palette.ink.opacity(0.78))
                            .frame(width: 2.8, height: 2.8)
                            .offset(y: -0.5)
                    }
                }
            }
        } else {
            Color.clear
        }
    }

    // MARK: 3. 桌面大号（.systemLarge · 完整大号手绘手帐月历）

    private var largeCalendarView: some View {
        let rows = entry.weekRows
        return ZStack {
            palette.background
            PaperGrain(color: palette.grain, density: 64)

            VStack(alignment: .leading, spacing: 8) {
                // 顶部：大字 `2026 · 12月` + 本月记录统计 + 今日随机小图标印章 + 迷你手绘叠石
                HStack(alignment: .center, spacing: 10) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(entry.year) · \(entry.month)月")
                            .font(GrugFont.fixed(size: 23))
                            .foregroundStyle(palette.ink)
                            .shadow(color: palette.ink.opacity(0.16), radius: 0, x: 0.3, y: 0.25)
                            .rotationEffect(.degrees(-0.6))
                            .lineLimit(1)

                        Text("本月已留痕 \(entry.recordedDaysCount) 天")
                            .font(GrugFont.label)
                            .foregroundStyle(palette.soft)
                            .lineLimit(1)
                    }

                    Spacer(minLength: 0)

                    HStack(alignment: .center, spacing: 8) {
                        ZStack {
                            SketchInkRing(seed: CGFloat(entry.dayOfMonth) * 0.83)
                                .stroke(
                                    palette.seal.opacity(0.55),
                                    style: StrokeStyle(lineWidth: 1.25, lineCap: .round)
                                )
                                .frame(width: 36, height: 36)

                            GrugDailyDoodleIcon(dayNumber: entry.todayDayNumber, size: 21, lineWidth: 1.55)
                                .foregroundStyle(palette.seal)
                                .rotationEffect(.degrees(GrugDailyDoodleKind.tiltDegrees(forDayNumber: entry.todayDayNumber)))
                        }
                        .accessibilityHidden(true)

                        WidgetStone(
                            lineColor: palette.ink,
                            bodyColor: palette.ink.opacity(0.09),
                            size: 40
                        )
                    }
                }

                SketchUnderline(seed: 5.5)
                    .stroke(
                        palette.ink.opacity(0.32),
                        style: StrokeStyle(lineWidth: 1.4, lineCap: .round)
                    )
                    .frame(height: 5)
                    .accessibilityHidden(true)

                // 星期表头
                HStack(spacing: 0) {
                    ForEach(Self.weekdays, id: \.self) { label in
                        Text(label)
                            .font(GrugFont.label)
                            .foregroundStyle(palette.soft)
                            .frame(maxWidth: .infinity)
                    }
                }

                // 宽敞 7 列手绘月历网格（行间带细手绘分隔线）
                VStack(spacing: 0) {
                    ForEach(Array(rows.enumerated()), id: \.offset) { rowIndex, row in
                        if rowIndex > 0 {
                            SketchUnderline(seed: CGFloat(rowIndex) * 1.9 + 0.7)
                                .stroke(
                                    palette.ink.opacity(0.11),
                                    style: StrokeStyle(lineWidth: 0.9, lineCap: .round)
                                )
                                .frame(height: 3)
                                .accessibilityHidden(true)
                        }

                        HStack(spacing: 0) {
                            ForEach(row) { cell in
                                largeDayCell(cell)
                                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                            }
                        }
                        .frame(maxHeight: .infinity)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                // 底部极简落款 + 今日手绘小图标 + 记号图例
                HStack(alignment: .center, spacing: 10) {
                    HStack(spacing: 4) {
                        GrugDailyDoodleIcon(dayNumber: entry.todayDayNumber, size: 12, lineWidth: 1.2)
                            .foregroundStyle(palette.soft.opacity(0.88))
                            .rotationEffect(.degrees(GrugDailyDoodleKind.tiltDegrees(forDayNumber: entry.todayDayNumber)))
                            .accessibilityHidden(true)

                        Text("小石记 · \(entry.dotDateLabel)")
                            .font(GrugFont.micro)
                            .foregroundStyle(palette.soft.opacity(0.88))
                            .lineLimit(1)
                    }

                    Spacer(minLength: 0)

                    HStack(spacing: 8) {
                        HStack(spacing: 3) {
                            SketchInkDot(seed: 2.1)
                                .fill(palette.ink.opacity(0.80))
                                .frame(width: 4.5, height: 4.5)
                            Text("笔迹")
                                .font(GrugFont.micro)
                                .foregroundStyle(palette.soft)
                        }

                        HStack(spacing: 3) {
                            SketchPhotoSquare(seed: 3.4)
                                .fill(palette.seal.opacity(0.85))
                                .frame(width: 5, height: 5)
                            Text("照片")
                                .font(GrugFont.micro)
                                .foregroundStyle(palette.soft)
                        }

                        HStack(spacing: 3) {
                            SketchInkRing(seed: 4.8)
                                .stroke(
                                    palette.seal,
                                    style: StrokeStyle(lineWidth: 1.15, lineCap: .round)
                                )
                                .frame(width: 9, height: 9)
                            Text("今日")
                                .font(GrugFont.micro)
                                .foregroundStyle(palette.soft)
                        }
                    }
                    .lineLimit(1)
                }
                .padding(.top, 2)
            }
            .padding(18)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .containerBackground(for: .widget) { palette.background }
    }

    @ViewBuilder
    private func largeDayCell(_ cell: CalendarDayCell) -> some View {
        if let day = cell.dayOfMonth {
            let seed = CGFloat(day) * 1.31 + CGFloat(entry.month) * 0.71
            let hasWritingOrDoodle = cell.status.hasNote || cell.status.hasDoodle
            let hasPhoto = cell.status.photoCount > 0
            let hasAny = cell.status.hasAnyContent
            let dayNum = cell.dayNumber ?? (entry.todayDayNumber + day)
            let digitColor = cell.isToday
                ? palette.seal
                : (cell.isFuture ? palette.soft.opacity(0.42) : palette.ink.opacity(hasAny ? 0.96 : 0.74))
            let isEmphasized = cell.isToday || hasAny

            VStack(spacing: 1) {
                ZStack {
                    if cell.isToday {
                        // 今日：柔和底晕 + 双层手绘圈高亮
                        Circle()
                            .fill(palette.seal.opacity(0.12))
                            .frame(width: 26, height: 26)

                        SketchInkRing(seed: seed)
                            .stroke(
                                palette.seal,
                                style: StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round)
                            )
                            .frame(width: 28, height: 28)

                        SketchInkRing(seed: seed + 3.7)
                            .stroke(
                                palette.seal.opacity(0.68),
                                style: StrokeStyle(lineWidth: 1.05, lineCap: .round, lineJoin: .round)
                            )
                            .frame(width: 23.5, height: 23.5)
                    } else if hasAny {
                        Circle()
                            .fill(palette.ink.opacity(0.055))
                            .frame(width: 24, height: 24)

                        SketchInkRing(seed: seed)
                            .stroke(
                                palette.ink.opacity(0.78),
                                style: StrokeStyle(lineWidth: 1.3, lineCap: .round, lineJoin: .round)
                            )
                            .frame(width: 26, height: 26)
                    }

                    Text("\(day)")
                        .font(GrugFont.fixed(size: isEmphasized ? 13.5 : 13))
                        .foregroundStyle(digitColor)
                        .shadow(
                            color: cell.isFuture ? .clear : digitColor.opacity(isEmphasized ? 0.22 : 0.10),
                            radius: 0,
                            x: 0.3,
                            y: 0.2
                        )
                        .rotationEffect(.degrees(Self.handwrittenDigitTilt(for: dayNum)))
                        .lineLimit(1)

                    if !cell.isFuture && (cell.isToday || hasAny) {
                        ZStack {
                            Circle()
                                .fill(palette.background.opacity(0.94))
                                .frame(width: 12, height: 12)

                            GrugDailyDoodleIcon(
                                dayNumber: dayNum,
                                size: cell.isToday ? 10.5 : 9.8,
                                lineWidth: cell.isToday ? 1.1 : 1.05
                            )
                            .foregroundStyle(cell.isToday ? palette.seal : palette.ink.opacity(0.84))
                            .rotationEffect(.degrees(GrugDailyDoodleKind.tiltDegrees(forDayNumber: dayNum)))
                        }
                        .offset(x: 11.5, y: -9.5)
                        .accessibilityHidden(true)
                    }
                }
                .frame(height: 28)

                // 底部内容区分小标：笔触圆点 = 写了/画了，小方点 = 贴了图
                HStack(spacing: 3) {
                    if hasWritingOrDoodle {
                        SketchInkDot(seed: seed)
                            .fill(cell.isToday ? palette.seal : palette.ink.opacity(0.78))
                            .frame(width: 4.4, height: 4.4)
                    }
                    if hasPhoto {
                        SketchPhotoSquare(seed: seed + 1.5)
                            .fill(cell.isToday ? palette.seal : palette.seal.opacity(0.86))
                            .frame(width: 4.8, height: 4.8)
                    }
                }
                .frame(height: 6)
            }
        } else {
            Color.clear
        }
    }

    /// 极微小的确定性手绘数字倾角（-2.5° ... +2.5°），避免月历格内数字显得呆板。
    private static func handwrittenDigitTilt(for dayNumber: Int) -> Double {
        let base = GrugDailyDoodleKind.tiltDegrees(forDayNumber: dayNumber &+ 37)
        return (base / 6.0) * 2.5
    }
}

// MARK: - Widget 定义

struct XiaoShiJiCalendarWidget: Widget {
    let kind: String = "XiaoShiJiCalendarWidget"

    var body: some WidgetConfiguration {
        AppIntentConfiguration(
            kind: kind,
            intent: XiaoShiJiCalendarWidgetIntent.self,
            provider: CalendarProvider()
        ) { entry in
            XiaoShiJiCalendarWidgetEntryView(entry: entry)
        }
        .configurationDisplayName("小石日历")
        .description("手绘月历，一眼看清这个月哪几天留下了手帐记录。")
        .supportedFamilies([
            .systemSmall,
            .systemMedium,
            .systemLarge
        ])
        .contentMarginsDisabled()
    }
}

// MARK: - 预览（小号 / 中号 / 大号）

#Preview("小号手绘日历", as: .systemSmall) {
    XiaoShiJiCalendarWidget()
} timeline: {
    CalendarProvider.buildEntry(
        for: Date(),
        surface: .lavender,
        index: CalendarProvider.sampleMonthStatuses(around: Date())
    )
    CalendarProvider.buildEntry(
        for: Date(),
        surface: .paper,
        index: CalendarProvider.sampleMonthStatuses(around: Date())
    )
}

#Preview("中号手绘日历", as: .systemMedium) {
    XiaoShiJiCalendarWidget()
} timeline: {
    CalendarProvider.buildEntry(
        for: Date(),
        surface: .paper,
        index: CalendarProvider.sampleMonthStatuses(around: Date())
    )
    CalendarProvider.buildEntry(
        for: Date(),
        surface: .forest,
        index: CalendarProvider.sampleMonthStatuses(around: Date())
    )
}

#Preview("大号手绘日历", as: .systemLarge) {
    XiaoShiJiCalendarWidget()
} timeline: {
    CalendarProvider.buildEntry(
        for: Date(),
        surface: .lavender,
        index: CalendarProvider.sampleMonthStatuses(around: Date())
    )
    CalendarProvider.buildEntry(
        for: Date(),
        surface: .sunlit,
        index: CalendarProvider.sampleMonthStatuses(around: Date())
    )
}
