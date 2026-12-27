//
//  GrugCalendarSheet.swift
//  小石记 · XiaoShiJi
//
//  全手绘风格月历总览 + 极简「小石设置」抽屉：
//  - 7 列（日一二三四五六）纯手绘月历网格，支持上月 / 下月切换与一键返回本月；
//  - 同时融合 JournalCalendarIndex 与 SwiftData 实时记录：有随感、涂鸦或照片的日期
//    套上手绘墨圈并配极简微点区分（文字点 / 涂鸦点 / 照片小方点），今天画手绘双圈，
//    未来日期淡化不可点；轻点任意已到日期立即关闭弹窗并跳转该日手帐；
//  - 底部轻量「小石设置」区：10 套纸色圆点快切（含薰衣草紫）、手绘状态栏 GrugToggle、
//    每日提醒入口与重温开头动画入口；无收藏、无打卡压力文案。
//

import SwiftUI
import SwiftData
import UIKit

@MainActor
public struct GrugCalendarSheet: View {

    public let selectedDate: Date
    public let palette: SurfacePalette
    public let preferences: PreferencesStore
    public let onSelectDate: @MainActor (Date) -> Void
    public let onOpenReminder: @MainActor () -> Void
    public let onReplayWelcome: @MainActor () -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @Query private var records: [WisdomRecord]

    @State private var displayedMonth: Date
    @State private var indexMap: [Int: JournalDayStatus] = [:]

    private static let weekdayHeaders = ["日", "一", "二", "三", "四", "五", "六"]
    private static let gridColumns = Array(repeating: GridItem(.flexible(), spacing: 4), count: 7)
    private static let swatchColumns = Array(repeating: GridItem(.flexible(), spacing: 8), count: 5)

    public init(
        selectedDate: Date,
        palette: SurfacePalette,
        preferences: PreferencesStore,
        onSelectDate: @escaping @MainActor (Date) -> Void,
        onOpenReminder: @escaping @MainActor () -> Void,
        onReplayWelcome: @escaping @MainActor () -> Void
    ) {
        self.selectedDate = selectedDate
        self.palette = palette
        self.preferences = preferences
        self.onSelectDate = onSelectDate
        self.onOpenReminder = onOpenReminder
        self.onReplayWelcome = onReplayWelcome
        self._displayedMonth = State(initialValue: Self.startOfMonth(for: selectedDate))
    }

    // MARK: - 动态纸面与日历状态

    /// 实时响应底部 10 套纸色快切，选色后当前弹窗立即同步换纸面。
    private var activePalette: SurfacePalette {
        SurfacePalette(surface: preferences.surface, colorScheme: colorScheme)
    }

    private var gregorianCalendar: Calendar {
        Self.makeGregorianCalendar()
    }

    private var daily: DailyWisdom {
        DailyWisdom(calendar: gregorianCalendar)
    }

    private var today: Date { Date() }

    private var todayDayNumber: Int {
        daily.dayNumber(of: today)
    }

    private var selectedDayNumber: Int {
        daily.dayNumber(of: selectedDate)
    }

    private var currentMonthStart: Date {
        Self.startOfMonth(for: today)
    }

    private var isDisplayingCurrentMonth: Bool {
        gregorianCalendar.isDate(displayedMonth, equalTo: currentMonthStart, toGranularity: .month)
    }

    private var canStepToNextMonth: Bool {
        displayedMonth < currentMonthStart
    }

    /// 融合共享索引与当前 SwiftData 实时数据（SwiftData 作为主 App 权威事实源）。
    private var statusMap: [Int: JournalDayStatus] {
        var merged = indexMap
        for record in records {
            let hasNote = !record.noteText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            let hasDoodle = record.strokeCount > 0
            let photoCount = record.photoFilenames.count
            let live = JournalDayStatus(
                hasNote: hasNote,
                hasDoodle: hasDoodle,
                photoCount: photoCount
            )
            if live.hasAnyContent {
                merged[record.dayNumber] = live
            } else {
                merged.removeValue(forKey: record.dayNumber)
            }
        }
        return merged
    }

    private var monthCells: [CalendarDayCell] {
        buildMonthCells(for: displayedMonth)
    }

    private var recordedDaysInDisplayedMonth: Int {
        let map = statusMap
        return monthCells.reduce(into: 0) { count, cell in
            guard let dayNumber = cell.dayNumber, dayNumber <= todayDayNumber else { return }
            if map[dayNumber]?.hasAnyContent == true {
                count += 1
            }
        }
    }

    private var statusBarBinding: Binding<Bool> {
        Binding(
            get: { preferences.usesHandDrawnStatusBar },
            set: { preferences.usesHandDrawnStatusBar = $0 }
        )
    }

    private var formattedReminderTime: String {
        let parts = preferences.reminderTime
        return String(format: "%02d:%02d", parts.hour, parts.minute)
    }

    // MARK: - 主体视图

    public var body: some View {
        ZStack {
            PaperBackground(colorScheme: colorScheme, surface: preferences.surface)

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 22) {
                    headerRow
                    calendarCard
                    settingsSection
                }
                .padding(.horizontal, Metrics.pagePadding)
                .padding(.top, 20)
                .padding(.bottom, 44)
            }
        }
        .onAppear {
            indexMap = JournalCalendarIndex.load()
        }
    }

    // MARK: - 顶部标题行

    private var headerRow: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 8) {
                    GrugIcon(.calendar, size: 20, lineWidth: 1.7)
                        .foregroundStyle(activePalette.ink)
                    Text("小石月历")
                        .grugText(.title)
                        .foregroundStyle(activePalette.ink)

                    GrugDailyDoodleIcon(dayNumber: selectedDayNumber, size: 16.5, lineWidth: 1.45)
                        .foregroundStyle(activePalette.seal.opacity(0.88))
                        .rotationEffect(.degrees(GrugDailyDoodleKind.tiltDegrees(forDayNumber: selectedDayNumber)))
                        .accessibilityHidden(true)
                }

                Text(
                    recordedDaysInDisplayedMonth > 0
                        ? "这个月留下了 \(recordedDaysInDisplayedMonth) 页手帐，点任意一天翻回去看看。"
                        : "点选已到来的任意一天，翻开那一页安静的纸。"
                )
                .grugText(.caption)
                .foregroundStyle(activePalette.soft)
                .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 8)

            Button {
                dismiss()
            } label: {
                GrugIcon(.close, size: 18, lineWidth: 1.8)
                    .foregroundStyle(activePalette.soft)
                    .frame(minWidth: 44, minHeight: 44, alignment: .trailing)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.grugPress)
            .accessibilityLabel("关闭月历")
        }
    }

    // MARK: - 纯手绘月历区

    private var calendarCard: some View {
        VStack(spacing: 14) {
            monthNavigationRow
            weekdayHeaderRow

            SketchUnderline(seed: 3.2)
                .stroke(
                    activePalette.ink.opacity(0.18),
                    style: StrokeStyle(lineWidth: 1.2, lineCap: .round)
                )
                .frame(height: 5)
                .accessibilityHidden(true)

            dayGridView
            legendRow
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 16)
        .background(
            SketchCardBackground(
                fill: activePalette.card.opacity(0.68),
                border: activePalette.ink.opacity(0.24),
                lineWidth: 1.55,
                seed: 2.7
            )
            .padding(2)
        )
    }

    private var monthNavigationRow: some View {
        HStack(spacing: 8) {
            Button {
                stepMonth(by: -1)
            } label: {
                GrugCalendarChevron(direction: .left)
                    .stroke(
                        activePalette.ink.opacity(0.84),
                        style: StrokeStyle(lineWidth: 1.8, lineCap: .round, lineJoin: .round)
                    )
                    .frame(width: 14, height: 16)
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.grugPress)
            .accessibilityLabel("上一个月")

            Spacer(minLength: 4)

            HStack(spacing: 8) {
                Text(DateLabels.month(displayedMonth))
                    .grugText(.sectionTitle)
                    .foregroundStyle(activePalette.ink)
                    .shadow(color: activePalette.ink.opacity(0.16), radius: 0, x: 0.3, y: 0.25)
                    .rotationEffect(.degrees(-0.7))

                if !isDisplayingCurrentMonth {
                    Button {
                        jumpToCurrentMonth()
                    } label: {
                        Text("回到本月")
                            .grugText(.micro)
                            .foregroundStyle(activePalette.seal)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 4)
                            .background(
                                SketchFrame(wobble: 1.2, seed: 5.4)
                                    .stroke(
                                        activePalette.seal.opacity(0.55),
                                        style: StrokeStyle(lineWidth: 1.25, lineCap: .round, lineJoin: .round)
                                    )
                            )
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.grugPress)
                    .accessibilityLabel("返回本月")
                }
            }

            Spacer(minLength: 4)

            Button {
                stepMonth(by: 1)
            } label: {
                GrugCalendarChevron(direction: .right)
                    .stroke(
                        activePalette.ink.opacity(canStepToNextMonth ? 0.84 : 0.24),
                        style: StrokeStyle(lineWidth: 1.8, lineCap: .round, lineJoin: .round)
                    )
                    .frame(width: 14, height: 16)
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.grugPress)
            .disabled(!canStepToNextMonth)
            .accessibilityLabel("下一个月")
        }
    }

    private var weekdayHeaderRow: some View {
        LazyVGrid(columns: Self.gridColumns, spacing: 4) {
            ForEach(Self.weekdayHeaders, id: \.self) { label in
                Text(label)
                    .grugText(.label)
                    .foregroundStyle(activePalette.soft)
                    .frame(maxWidth: .infinity)
            }
        }
    }

    private var dayGridView: some View {
        let map = statusMap
        return LazyVGrid(columns: Self.gridColumns, spacing: 8) {
            ForEach(monthCells) { cell in
                if let date = cell.date, let dayNumber = cell.dayNumber, let dayOfMonth = cell.dayOfMonth {
                    dayCellButton(
                        date: date,
                        dayNumber: dayNumber,
                        dayOfMonth: dayOfMonth,
                        status: map[dayNumber]
                    )
                } else {
                    Color.clear
                        .frame(height: 48)
                        .accessibilityHidden(true)
                }
            }
        }
    }

    private func dayCellButton(
        date: Date,
        dayNumber: Int,
        dayOfMonth: Int,
        status: JournalDayStatus?
    ) -> some View {
        let isToday = dayNumber == todayDayNumber
        let isSelected = dayNumber == selectedDayNumber
        let isFuture = dayNumber > todayDayNumber
        let hasContent = !isFuture && (status?.hasAnyContent ?? false)
        let seed = CGFloat(dayOfMonth) * 0.73 + 1.1

        let digitColor = isFuture
            ? activePalette.soft.opacity(0.30)
            : (isToday ? activePalette.seal : activePalette.ink)
        let isEmphasized = isToday || isSelected || hasContent
        let showsMiniDoodle = !isFuture && (hasContent || isSelected)

        return Button {
            guard !isFuture else { return }
            fireLightHaptic()
            onSelectDate(date)
            dismiss()
        } label: {
            VStack(spacing: 3) {
                ZStack {
                    if isSelected {
                        GrugHandDrawnCircle(seed: seed + 0.5)
                            .fill(activePalette.seal.opacity(0.18))
                    } else if hasContent {
                        GrugHandDrawnCircle(seed: seed)
                            .fill(activePalette.ink.opacity(0.055))
                    }

                    if isToday {
                        // 今天画手绘双圈
                        GrugHandDrawnCircle(seed: seed)
                            .stroke(
                                activePalette.seal,
                                style: StrokeStyle(lineWidth: 1.75, lineCap: .round, lineJoin: .round)
                            )
                        GrugHandDrawnCircle(seed: seed + 2.1)
                            .stroke(
                                activePalette.seal.opacity(0.62),
                                style: StrokeStyle(lineWidth: 1.15, lineCap: .round, lineJoin: .round)
                            )
                            .padding(3.2)
                    } else if hasContent {
                        // 有随感 / 涂鸦 / 照片的日子画醒目手绘墨圈
                        GrugHandDrawnCircle(seed: seed)
                            .stroke(
                                activePalette.ink.opacity(0.80),
                                style: StrokeStyle(lineWidth: 1.6, lineCap: .round, lineJoin: .round)
                            )
                    } else if isSelected {
                        GrugHandDrawnCircle(seed: seed)
                            .stroke(
                                activePalette.seal.opacity(0.68),
                                style: StrokeStyle(lineWidth: 1.4, lineCap: .round, lineJoin: .round)
                            )
                    }

                    Text("\(dayOfMonth)")
                        .font(GrugFont.fixed(size: isEmphasized ? 15.5 : 14.5))
                        .foregroundStyle(digitColor)
                        .shadow(
                            color: isFuture ? .clear : digitColor.opacity(isEmphasized ? 0.24 : 0.12),
                            radius: 0,
                            x: 0.35,
                            y: 0.25
                        )
                        .rotationEffect(.degrees(Self.handwrittenDigitTilt(for: dayNumber)))

                    if showsMiniDoodle {
                        ZStack {
                            Circle()
                                .fill(activePalette.card.opacity(0.92))
                                .frame(width: 13.5, height: 13.5)

                            GrugDailyDoodleIcon(dayNumber: dayNumber, size: 11, lineWidth: 1.15)
                                .foregroundStyle(
                                    (isToday || isSelected)
                                        ? activePalette.seal
                                        : activePalette.ink.opacity(0.84)
                                )
                                .rotationEffect(.degrees(GrugDailyDoodleKind.tiltDegrees(forDayNumber: dayNumber)))
                        }
                        .offset(x: 13, y: -12)
                        .accessibilityHidden(true)
                    }
                }
                .frame(width: 36, height: 36)

                // 区分文字 / 涂鸦 / 照片的微点标记
                HStack(spacing: 3) {
                    if let status, hasContent {
                        if status.hasNote {
                            Circle()
                                .fill(activePalette.ink.opacity(0.85))
                                .frame(width: 4, height: 4)
                        }
                        if status.hasDoodle {
                            Circle()
                                .fill(activePalette.seal.opacity(0.92))
                                .frame(width: 4, height: 4)
                        }
                        if status.photoCount > 0 {
                            RoundedRectangle(cornerRadius: 1)
                                .fill(activePalette.ink.opacity(0.76))
                                .frame(width: 4.5, height: 4.5)
                        }
                    }
                }
                .frame(height: 6)
            }
            .frame(maxWidth: .infinity, minHeight: 48)
            .contentShape(Rectangle())
        }
        .buttonStyle(.grugPress)
        .disabled(isFuture)
        .accessibilityLabel(accessibilityLabel(for: date, isToday: isToday, isFuture: isFuture, status: status))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var legendRow: some View {
        HStack(spacing: 14) {
            legendItem(label: "随感") {
                Circle()
                    .fill(activePalette.ink.opacity(0.85))
                    .frame(width: 5, height: 5)
            }
            legendItem(label: "涂鸦") {
                Circle()
                    .fill(activePalette.seal.opacity(0.92))
                    .frame(width: 5, height: 5)
            }
            legendItem(label: "照片") {
                RoundedRectangle(cornerRadius: 1)
                    .fill(activePalette.ink.opacity(0.76))
                    .frame(width: 5.5, height: 5.5)
            }
            legendItem(label: "今天") {
                ZStack {
                    Circle().stroke(activePalette.seal, lineWidth: 1.2).frame(width: 9, height: 9)
                    Circle().stroke(activePalette.seal.opacity(0.65), lineWidth: 0.9).frame(width: 5, height: 5)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.top, 4)
        .padding(.horizontal, 4)
    }

    private func legendItem<Mark: View>(label: String, @ViewBuilder mark: () -> Mark) -> some View {
        HStack(spacing: 4) {
            mark()
            Text(label)
                .grugText(.micro)
                .foregroundStyle(activePalette.soft)
        }
    }

    // MARK: - 底部轻量「小石设置」区

    private var settingsSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 7) {
                GrugIcon(.pebble, size: 17, lineWidth: 1.6)
                    .foregroundStyle(activePalette.ink)
                Text("小石设置")
                    .grugText(.sectionTitle)
                    .foregroundStyle(activePalette.ink)
            }

            paperSurfaceCard
            statusBarToggleRow
            reminderActionRow
            replayWelcomeActionRow
        }
    }

    /// 9 + 1 = 10 套纸色圆点快切（含薰衣草紫）
    private var paperSurfaceCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                HStack(spacing: 6) {
                    GrugIcon(.palette, size: 15, lineWidth: 1.6)
                    Text("换张纸")
                        .grugText(.body)
                }
                .foregroundStyle(activePalette.ink)

                Spacer()

                Text("\(preferences.surface.title) · \(PaperSurface.allCases.count) 套")
                    .grugText(.micro)
                    .foregroundStyle(activePalette.soft)
            }

            LazyVGrid(columns: Self.swatchColumns, spacing: 12) {
                ForEach(PaperSurface.allCases) { surface in
                    surfaceSwatchButton(surface)
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .background(
            SketchCardBackground(
                fill: activePalette.card.opacity(0.74),
                border: activePalette.ink.opacity(0.22),
                lineWidth: 1.5,
                seed: 6.1
            )
            .padding(2)
        )
    }

    private func surfaceSwatchButton(_ surface: PaperSurface) -> some View {
        let isSelected = preferences.surface == surface
        let seed = CGFloat(PaperSurface.allCases.firstIndex(of: surface) ?? 0) * 1.13 + 0.7

        return Button {
            selectSurface(surface)
        } label: {
            VStack(spacing: 5) {
                ZStack {
                    if surface == .system {
                        // 随系统：半暖白半暗洞双色圆点
                        ZStack {
                            GrugHandDrawnCircle(seed: seed)
                                .fill(Palette.paper)
                            GrugHandDrawnCircle(seed: seed)
                                .fill(Palette.cave)
                                .mask(
                                    HStack(spacing: 0) {
                                        Color.clear
                                        Color.black
                                    }
                                )
                        }
                    } else {
                        GrugHandDrawnCircle(seed: seed)
                            .fill(surface.swatchPaperColor)

                        // 中央一笔对应纸面的主墨小短划，体现一纸一墨
                        SketchUnderline(seed: seed + 1.4)
                            .stroke(
                                surface.swatchInkColor.opacity(0.88),
                                style: StrokeStyle(lineWidth: 2.2, lineCap: .round)
                            )
                            .frame(width: 14, height: 5)
                    }

                    GrugHandDrawnCircle(seed: seed)
                        .stroke(
                            isSelected ? activePalette.seal : activePalette.ink.opacity(0.40),
                            style: StrokeStyle(lineWidth: isSelected ? 2.1 : 1.25, lineCap: .round)
                        )

                    if isSelected {
                        GrugHandDrawnCircle(seed: seed + 2.3)
                            .stroke(
                                activePalette.seal.opacity(0.55),
                                style: StrokeStyle(lineWidth: 1.2, lineCap: .round)
                            )
                            .padding(-3.5)
                    }
                }
                .frame(width: 34, height: 34)

                Text(surface.title)
                    .grugText(.micro)
                    .foregroundStyle(isSelected ? activePalette.ink : activePalette.soft)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, minHeight: 54)
            .contentShape(Rectangle())
        }
        .buttonStyle(.grugPress)
        .accessibilityLabel("\(surface.title)，\(surface.subtitle)")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var statusBarToggleRow: some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    GrugIcon(.sparkle, size: 15, lineWidth: 1.6)
                    Text("手绘状态栏")
                        .grugText(.body)
                }
                .foregroundStyle(activePalette.ink)

                Text("用小石手绘时间与电量替代顶部系统状态栏")
                    .grugText(.caption)
                    .foregroundStyle(activePalette.soft)
            }

            Spacer(minLength: 8)

            GrugToggle(
                isOn: statusBarBinding,
                palette: activePalette,
                hapticsEnabled: preferences.hapticsEnabled,
                accessibilityLabel: "手绘状态栏"
            )
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(
            SketchCardBackground(
                fill: activePalette.card.opacity(0.74),
                border: activePalette.ink.opacity(0.22),
                lineWidth: 1.5,
                seed: 7.4
            )
            .padding(2)
        )
    }

    private var reminderActionRow: some View {
        Button {
            fireLightHaptic()
            dismiss()
            onOpenReminder()
        } label: {
            HStack(spacing: 12) {
                GrugIcon(preferences.reminderEnabled ? .bellFilled : .bell, size: 17, lineWidth: 1.6)
                    .foregroundStyle(preferences.reminderEnabled ? activePalette.seal : activePalette.ink)

                VStack(alignment: .leading, spacing: 3) {
                    Text("每日提醒")
                        .grugText(.body)
                        .foregroundStyle(activePalette.ink)
                    Text(
                        preferences.reminderEnabled
                            ? "每天 \(formattedReminderTime) 轻声提醒一次"
                            : "设一个安静的时间，提醒翻开今天这一页"
                    )
                    .grugText(.caption)
                    .foregroundStyle(activePalette.soft)
                }

                Spacer(minLength: 8)

                GrugCalendarChevron(direction: .right)
                    .stroke(
                        activePalette.soft.opacity(0.75),
                        style: StrokeStyle(lineWidth: 1.6, lineCap: .round, lineJoin: .round)
                    )
                    .frame(width: 10, height: 13)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 13)
            .background(
                SketchCardBackground(
                    fill: activePalette.card.opacity(0.74),
                    border: activePalette.ink.opacity(0.22),
                    lineWidth: 1.5,
                    seed: 8.6
                )
                .padding(2)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.grugPress)
        .accessibilityLabel("每日提醒")
    }

    private var replayWelcomeActionRow: some View {
        Button {
            fireLightHaptic()
            dismiss()
            onReplayWelcome()
        } label: {
            HStack(spacing: 12) {
                GrugIcon(.sunrise, size: 17, lineWidth: 1.6)
                    .foregroundStyle(activePalette.ink)

                VStack(alignment: .leading, spacing: 3) {
                    Text("重温开头动画")
                        .grugText(.body)
                        .foregroundStyle(activePalette.ink)
                    Text("再看一遍小石记的日出开场")
                        .grugText(.caption)
                        .foregroundStyle(activePalette.soft)
                }

                Spacer(minLength: 8)

                GrugCalendarChevron(direction: .right)
                    .stroke(
                        activePalette.soft.opacity(0.75),
                        style: StrokeStyle(lineWidth: 1.6, lineCap: .round, lineJoin: .round)
                    )
                    .frame(width: 10, height: 13)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 13)
            .background(
                SketchCardBackground(
                    fill: activePalette.card.opacity(0.74),
                    border: activePalette.ink.opacity(0.22),
                    lineWidth: 1.5,
                    seed: 9.8
                )
                .padding(2)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.grugPress)
        .accessibilityLabel("重温开头动画")
    }

    // MARK: - 动作与日期计算

    private func stepMonth(by delta: Int) {
        guard let next = gregorianCalendar.date(byAdding: .month, value: delta, to: displayedMonth) else {
            return
        }
        let target = Self.startOfMonth(for: next)
        if delta > 0, target > currentMonthStart {
            return
        }
        fireLightHaptic()
        if reduceMotion {
            displayedMonth = target
        } else {
            withAnimation(.easeInOut(duration: 0.2)) {
                displayedMonth = target
            }
        }
    }

    private func jumpToCurrentMonth() {
        fireLightHaptic()
        if reduceMotion {
            displayedMonth = currentMonthStart
        } else {
            withAnimation(.spring(response: 0.3, dampingFraction: 0.82)) {
                displayedMonth = currentMonthStart
            }
        }
    }

    private func selectSurface(_ surface: PaperSurface) {
        fireLightHaptic()
        if reduceMotion {
            preferences.surface = surface
        } else {
            withAnimation(.easeInOut(duration: 0.22)) {
                preferences.surface = surface
            }
        }
    }

    private func fireLightHaptic() {
        if preferences.hapticsEnabled {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
        }
    }

    private func buildMonthCells(for monthStart: Date) -> [CalendarDayCell] {
        let cal = gregorianCalendar
        guard let dayRange = cal.range(of: .day, in: .month, for: monthStart) else {
            return []
        }
        // Gregorian weekday: 1 = 周日 ... 7 = 周六，对应 0...6 前置空格
        let firstWeekday = cal.component(.weekday, from: monthStart)
        let leadingEmptyCount = max(0, firstWeekday - 1)

        var cells: [CalendarDayCell] = []
        cells.reserveCapacity(leadingEmptyCount + dayRange.count)

        for idx in 0..<leadingEmptyCount {
            cells.append(CalendarDayCell(id: "empty-\(idx)", date: nil, dayNumber: nil, dayOfMonth: nil))
        }

        for day in dayRange {
            if let date = cal.date(byAdding: .day, value: day - 1, to: monthStart) {
                let dayNumber = daily.dayNumber(of: date)
                cells.append(
                    CalendarDayCell(
                        id: "day-\(dayNumber)",
                        date: date,
                        dayNumber: dayNumber,
                        dayOfMonth: day
                    )
                )
            }
        }
        return cells
    }

    private func accessibilityLabel(
        for date: Date,
        isToday: Bool,
        isFuture: Bool,
        status: JournalDayStatus?
    ) -> String {
        var parts: [String] = [DateLabels.day(date)]
        if isToday { parts.append("今天") }
        if isFuture {
            parts.append("尚未到来")
        } else if let status, status.hasAnyContent {
            var marks: [String] = []
            if status.hasNote { marks.append("有随感") }
            if status.hasDoodle { marks.append("有涂鸦") }
            if status.photoCount > 0 { marks.append("有 \(status.photoCount) 张照片") }
            parts.append(marks.joined(separator: "、"))
        } else {
            parts.append("空白页")
        }
        return parts.joined(separator: "，")
    }

    private static func makeGregorianCalendar() -> Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = Calendar.autoupdatingCurrent.timeZone
        cal.firstWeekday = 1
        return cal
    }

    private static func startOfMonth(for date: Date) -> Date {
        let cal = makeGregorianCalendar()
        let parts = cal.dateComponents([.year, .month], from: date)
        return cal.date(from: parts) ?? cal.startOfDay(for: date)
    }

    /// 极微小的确定性手绘数字倾角（-2.5° ... +2.5°），避免日历格数字机械齐平。
    private static func handwrittenDigitTilt(for dayNumber: Int) -> Double {
        let base = GrugDailyDoodleKind.tiltDegrees(forDayNumber: dayNumber &+ 37)
        return (base / 6.0) * 2.5
    }
}

// MARK: - 内部模型与手绘图形

private struct CalendarDayCell: Identifiable, Sendable {
    let id: String
    let date: Date?
    let dayNumber: Int?
    let dayOfMonth: Int?
}

/// 一笔手画的不规则墨圈（用于有记录的日期、今日双圈与纸色圆点）。
private struct GrugHandDrawnCircle: Shape, Sendable {
    let seed: CGFloat

    func path(in rect: CGRect) -> Path {
        var path = Path()
        guard rect.width > 4, rect.height > 4 else { return path }
        let cx = rect.midX
        let cy = rect.midY
        let rx = rect.width * 0.47
        let ry = rect.height * 0.47

        let segments = 16
        var points: [CGPoint] = []
        points.reserveCapacity(segments + 1)

        for i in 0...segments {
            let t = CGFloat(i) / CGFloat(segments)
            // 略微超出 2π 一点点形成手绘自然收笔重叠
            let angle = t * .pi * 2.04 - .pi * 0.52
            let wobble = 1.0
                + sin(angle * 2.0 + seed) * 0.045
                + cos(angle * 3.0 + seed * 1.37) * 0.032
            let px = cx + cos(angle) * rx * wobble
            let py = cy + sin(angle) * ry * wobble
            points.append(CGPoint(x: px, y: py))
        }

        guard let first = points.first else { return path }
        path.move(to: first)
        for i in 1..<points.count {
            let prev = points[i - 1]
            let curr = points[i]
            let mid = CGPoint(x: (prev.x + curr.x) * 0.5, y: (prev.y + curr.y) * 0.5)
            path.addQuadCurve(to: mid, control: prev)
        }
        if let last = points.last {
            path.addLine(to: last)
        }
        return path
    }
}

/// 手绘左右微抖翻月箭头。
private struct GrugCalendarChevron: Shape, Sendable {
    enum Direction: Sendable {
        case left
        case right
    }

    let direction: Direction

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let w = rect.width
        let h = rect.height
        switch direction {
        case .left:
            path.move(to: CGPoint(x: rect.minX + w * 0.72, y: rect.minY + h * 0.14))
            path.addQuadCurve(
                to: CGPoint(x: rect.minX + w * 0.24, y: rect.midY),
                control: CGPoint(x: rect.minX + w * 0.44, y: rect.minY + h * 0.34)
            )
            path.addQuadCurve(
                to: CGPoint(x: rect.minX + w * 0.74, y: rect.maxY - h * 0.14),
                control: CGPoint(x: rect.minX + w * 0.46, y: rect.maxY - h * 0.32)
            )
        case .right:
            path.move(to: CGPoint(x: rect.minX + w * 0.28, y: rect.minY + h * 0.14))
            path.addQuadCurve(
                to: CGPoint(x: rect.minX + w * 0.76, y: rect.midY),
                control: CGPoint(x: rect.minX + w * 0.56, y: rect.minY + h * 0.34)
            )
            path.addQuadCurve(
                to: CGPoint(x: rect.minX + w * 0.26, y: rect.maxY - h * 0.14),
                control: CGPoint(x: rect.minX + w * 0.54, y: rect.maxY - h * 0.32)
            )
        }
        return path
    }
}

// MARK: - 预览

#Preview("小石月历弹窗") {
    let prefs = PreferencesStore(defaults: UserDefaults(suiteName: "preview") ?? .standard)
    return GrugCalendarSheet(
        selectedDate: Date(),
        palette: SurfacePalette(surface: .lavender, colorScheme: .light),
        preferences: prefs,
        onSelectDate: { _ in },
        onOpenReminder: {},
        onReplayWelcome: {}
    )
    .modelContainer(XiaoShiJiModelContainer.preview)
}
