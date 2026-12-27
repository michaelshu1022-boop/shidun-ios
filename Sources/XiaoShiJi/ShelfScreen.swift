//
//  ShelfScreen.swift
//
//  「石匣」——你捡过的石头都在这儿。
//  全量路由至 GrugFont 手绘字体、9 套 Grug 一纸一墨纸面配色、GrugIcon + GrugPressStyle，
//  空态接入 GrugLottieView(.buddyIdle)，底部内置极简手绘「小石偏好」小节
//  （手绘状态栏开关、9 套纸面色点快切、重温开屏涂鸦），保留高效缓存搜索与虚拟化时间线。
//

import SwiftUI
import SwiftData
import UIKit

enum ShelfSegment: String, CaseIterable, Identifiable {
    case favorites
    case history

    var id: String { rawValue }

    var title: String {
        switch self {
        case .favorites: return "收藏"
        case .history: return "历史"
        }
    }
}

@MainActor
struct ShelfScreen: View {

    @Environment(\.modelContext) private var modelContext
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(PreferencesStore.self) private var preferences

    @State private var segment: ShelfSegment = .favorites
    @State private var query = ""
    @State private var themeFilter: WisdomTheme?

    @State private var favorites: [ShelfEntry] = []
    @State private var history: [HistoryEntry] = []

    @State private var visibleFavorites: [ShelfEntry] = []
    @State private var visibleHistory: [HistoryEntry] = []
    @State private var groupedHistory: [HistoryGroup] = []

    private var palette: SurfacePalette {
        SurfacePalette(surface: preferences.surface, colorScheme: colorScheme)
    }

    var body: some View {
        ZStack {
            PaperBackground(colorScheme: colorScheme, surface: preferences.surface)

            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    header
                    segmentPicker
                    searchField
                    themeFilterRow
                    content
                    preferencesSection
                }
                .padding(.horizontal, Metrics.pagePadding)
                .padding(.top, 20)
                .padding(.bottom, 36)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .task { reload() }
        .onChange(of: query) { _, _ in recomputeVisible() }
        .onChange(of: themeFilter) { _, _ in recomputeVisible() }
        .onReceive(NotificationCenter.default.publisher(for: .shelfNeedsReload)) { _ in reload() }
    }

    // MARK: - 头部

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("石匣")
                .grugText(.title)
                .foregroundStyle(palette.ink)
            Text("捡回来的石头，都在这里。")
                .grugText(.caption)
                .foregroundStyle(palette.soft)
            SketchUnderline(seed: 1.4)
                .stroke(palette.ink.opacity(0.22), style: StrokeStyle(lineWidth: 1.5, lineCap: .round))
                .frame(width: 96, height: 5)
                .padding(.top, 2)
                .accessibilityHidden(true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - 分段切换

    private var segmentPicker: some View {
        HStack(spacing: 8) {
            ForEach(ShelfSegment.allCases) { item in
                let selected = segment == item
                Button {
                    if reduceMotion {
                        segment = item
                    } else {
                        withAnimation(.easeInOut(duration: 0.15)) { segment = item }
                    }
                    triggerLightHaptic()
                } label: {
                    Text(item.title)
                        .grugText(.label)
                        .foregroundStyle(selected ? palette.background : palette.soft)
                        .padding(.horizontal, 18)
                        .frame(minHeight: 40)
                        .background(
                            SketchCardBackground(
                                fill: selected ? palette.ink : Color.clear,
                                border: selected ? palette.ink : palette.ink.opacity(0.28),
                                lineWidth: 1.5,
                                seed: 2.2
                            )
                            .padding(3)
                        )
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.grugPress)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
            Spacer()
            Text(countLabel)
                .grugText(.caption)
                .foregroundStyle(palette.soft)
                .monospacedDigit()
        }
    }

    private var countLabel: String {
        switch segment {
        case .favorites: return "\(visibleFavorites.count) 块"
        case .history: return "\(visibleHistory.count) 天"
        }
    }

    // MARK: - 搜索

    private var searchField: some View {
        HStack(spacing: 8) {
            GrugIcon(.search, size: 15)
                .foregroundStyle(palette.soft)
                .accessibilityHidden(true)
            TextField("搜一句、搜分类、搜你那天的随感", text: $query)
                .font(GrugFont.body)
                .foregroundStyle(palette.ink)
                .submitLabel(.search)
                .autocorrectionDisabled()
            if !query.isEmpty {
                Button {
                    query = ""
                } label: {
                    GrugIcon(.close, size: 14)
                        .foregroundStyle(palette.soft)
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.grugPress)
                .accessibilityLabel("清空搜索")
            }
        }
        .padding(.leading, 14)
        .padding(.trailing, query.isEmpty ? 14 : 4)
        .frame(minHeight: 46)
        .background(
            SketchCardBackground(
                fill: palette.card.opacity(0.75),
                border: palette.ink.opacity(0.26),
                lineWidth: 1.5,
                seed: 3.8
            )
            .padding(3)
        )
    }

    // MARK: - 分类印记

    private var themeFilterRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                themeChip(title: "全部", selected: themeFilter == nil) {
                    themeFilter = nil
                }
                ForEach(WisdomTheme.allCases) { theme in
                    themeChip(title: theme.title, selected: themeFilter == theme) {
                        themeFilter = (themeFilter == theme) ? nil : theme
                    }
                }
            }
            .padding(.vertical, 2)
        }
    }

    private func themeChip(title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button {
            action()
            triggerLightHaptic()
        } label: {
            Text(title)
                .grugText(.label)
                .foregroundStyle(selected ? palette.seal : palette.soft)
                .padding(.horizontal, 14)
                .frame(minHeight: 38)
                .background(
                    SketchCardBackground(
                        fill: selected ? palette.seal.opacity(0.12) : palette.card.opacity(0.65),
                        border: selected ? palette.seal.opacity(0.55) : palette.ink.opacity(0.20),
                        lineWidth: selected ? 1.6 : 1.3,
                        seed: 5.4
                    )
                    .padding(3)
                )
                .frame(minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.grugPress)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    // MARK: - 列表

    @ViewBuilder
    private var content: some View {
        switch segment {
        case .favorites:
            favoritesList
        case .history:
            historyList
        }
    }

    @ViewBuilder
    private var favoritesList: some View {
        if visibleFavorites.isEmpty {
            emptyState(
                title: favorites.isEmpty ? "石匣还是空的" : "没找到这一块",
                detail: favorites.isEmpty
                    ? "看到喜欢的那一句，点一下「收进石匣」，它就会留在这儿。"
                    : "换个词，或者把分类改成「全部」再试试。"
            )
        } else {
            LazyVStack(spacing: 10) {
                ForEach(visibleFavorites) { entry in
                    NavigationLink(
                        value: StoneDetailRoute(
                            wisdomID: entry.wisdomID,
                            dayNumber: nil,
                            displayDate: entry.savedOnDay
                        )
                    ) {
                        favoriteRow(entry)
                    }
                    .buttonStyle(.grugPress)
                }
            }
        }
    }

    private func favoriteRow(_ entry: ShelfEntry) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(entry.text)
                .grugText(.body)
                .foregroundStyle(palette.ink)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)

            if !entry.caption.isEmpty {
                Text(entry.caption)
                    .grugText(.note)
                    .foregroundStyle(palette.soft)
                    .lineLimit(2)
            }

            HStack(spacing: 8) {
                if let theme = entry.theme {
                    Text(theme.title)
                        .grugText(.label)
                        .foregroundStyle(palette.soft)
                }
                if entry.hasDoodle {
                    GrugIcon(.pen, size: 12)
                        .foregroundStyle(palette.seal)
                        .accessibilityLabel("已涂鸦")
                }
                Spacer()
                Text("收于 \(DateLabels.day(entry.savedAt))")
                    .grugText(.label)
                    .foregroundStyle(palette.soft)
                    .monospacedDigit()
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            SketchCardBackground(
                fill: palette.card.opacity(0.76),
                border: palette.ink.opacity(0.24),
                lineWidth: 1.6,
                seed: 7.1
            )
            .padding(4)
        )
    }

    @ViewBuilder
    private var historyList: some View {
        if visibleHistory.isEmpty {
            emptyState(
                title: history.isEmpty ? "还没有读过" : "没找到那一天",
                detail: history.isEmpty
                    ? "每天回来翻一块石头，它会记在这里。"
                    : "换个词，或者把分类改成「全部」再试试。"
            )
        } else {
            LazyVStack(alignment: .leading, spacing: 10) {
                ForEach(groupedHistory) { group in
                    Section {
                        ForEach(group.entries) { entry in
                            NavigationLink(
                                value: StoneDetailRoute(
                                    wisdomID: entry.wisdomID,
                                    dayNumber: entry.dayNumber,
                                    displayDate: entry.day
                                )
                            ) {
                                historyRow(entry)
                            }
                            .buttonStyle(.grugPress)
                        }
                    } header: {
                        Text(group.title)
                            .grugText(.label)
                            .foregroundStyle(palette.soft)
                            .padding(.top, 8)
                    }
                }
            }
        }
    }

    private func historyRow(_ entry: HistoryEntry) -> some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(spacing: 0) {
                Circle()
                    .fill(palette.seal.opacity(0.85))
                    .frame(width: 7, height: 7)
                SketchLine(seed: 4.4)
                    .stroke(palette.ink.opacity(0.22), style: StrokeStyle(lineWidth: 1.4, lineCap: .round))
                    .frame(width: 6)
                    .frame(maxHeight: .infinity)
            }
            .padding(.top, 6)
            .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    Text(DateLabels.day(entry.day))
                        .grugText(.label)
                        .foregroundStyle(palette.soft)
                        .monospacedDigit()
                    if entry.hasDoodle {
                        GrugIcon(.pen, size: 12)
                            .foregroundStyle(palette.soft)
                            .accessibilityLabel("已涂鸦")
                    }
                    if entry.isFavorite {
                        GrugIcon(.sealFilled, size: 12)
                            .foregroundStyle(palette.seal)
                            .accessibilityLabel("已收藏")
                    }
                    Spacer()
                    if let last = entry.lastSeenAt {
                        Text(DateLabels.time(last))
                            .grugText(.label)
                            .foregroundStyle(palette.soft)
                            .monospacedDigit()
                    }
                }
                Text(entry.text)
                    .grugText(.body)
                    .foregroundStyle(palette.ink)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                if !entry.note.isEmpty {
                    Text(entry.note)
                        .grugText(.note)
                        .foregroundStyle(palette.soft)
                        .lineLimit(2)
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                SketchCardBackground(
                    fill: palette.card.opacity(0.76),
                    border: palette.ink.opacity(0.20),
                    lineWidth: 1.4,
                    seed: 8.6
                )
                .padding(3)
            )
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    // MARK: - 空状态（GrugLottieView 待机阿砾）

    private func emptyState(title: String, detail: String) -> some View {
        VStack(spacing: 12) {
            GrugLottieView(
                .buddyIdle,
                loopMode: .loop,
                tintColor: palette.ink
            )
            .frame(width: 112, height: 112)

            Text(title)
                .grugText(.sectionTitle)
                .foregroundStyle(palette.ink)
            Text(detail)
                .grugText(.caption)
                .foregroundStyle(palette.soft)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 264)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 28)
        .padding(.horizontal, 18)
        .background(
            SketchCardBackground(
                fill: palette.card.opacity(0.60),
                border: palette.ink.opacity(0.18),
                lineWidth: 1.5,
                seed: 9.9
            )
            .padding(4)
        )
        .padding(.top, 16)
        .padding(.bottom, 8)
    }

    // MARK: - 极简手绘「小石偏好」

    private var handDrawnStatusBarBinding: Binding<Bool> {
        Binding(
            get: { preferences.usesHandDrawnStatusBar },
            set: { preferences.usesHandDrawnStatusBar = $0 }
        )
    }

    private var preferencesSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            SketchUnderline(seed: 6.2)
                .stroke(palette.ink.opacity(0.18), style: StrokeStyle(lineWidth: 1.4, lineCap: .round))
                .frame(height: 6)
                .padding(.top, 10)
                .accessibilityHidden(true)

            HStack(spacing: 7) {
                GrugIcon(.palette, size: 16)
                    .foregroundStyle(palette.ink)
                    .accessibilityHidden(true)
                Text("小石偏好")
                    .grugText(.sectionTitle)
                    .foregroundStyle(palette.ink)
                Spacer()
                Text(preferences.surface.title)
                    .grugText(.micro)
                    .foregroundStyle(palette.soft)
            }

            VStack(alignment: .leading, spacing: 16) {
                // 1. 手绘状态栏开关
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 6) {
                            GrugIcon(.battery, size: 15)
                                .foregroundStyle(palette.ink)
                                .accessibilityHidden(true)
                            Text("手绘状态栏")
                                .grugText(.body)
                                .foregroundStyle(palette.ink)
                        }
                        Text("用手写时钟与电量替代系统状态栏")
                            .grugText(.caption)
                            .foregroundStyle(palette.soft)
                    }
                    Spacer(minLength: 8)
                    GrugToggle(
                        isOn: handDrawnStatusBarBinding,
                        palette: palette,
                        hapticsEnabled: preferences.hapticsEnabled,
                        accessibilityLabel: "手绘状态栏"
                    )
                }

                // 手绘细分隔线
                SketchUnderline(seed: 3.3)
                    .stroke(palette.ink.opacity(0.16), style: StrokeStyle(lineWidth: 1.2, lineCap: .round))
                    .frame(height: 5)
                    .accessibilityHidden(true)

                // 2. 9 套纸面色点快切
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 6) {
                        SketchLine(seed: 1.8)
                            .stroke(palette.seal.opacity(0.75), style: StrokeStyle(lineWidth: 1.8, lineCap: .round))
                            .frame(width: 4, height: 14)
                            .accessibilityHidden(true)
                        Text("纸面配色")
                            .grugText(.body)
                            .foregroundStyle(palette.ink)
                        Spacer()
                        Text(preferences.surface.subtitle)
                            .grugText(.micro)
                            .foregroundStyle(palette.soft)
                            .lineLimit(1)
                    }

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(PaperSurface.allCases) { item in
                                surfaceSwatchButton(item)
                            }
                        }
                        .padding(.horizontal, 2)
                        .padding(.vertical, 2)
                    }
                }

                // 手绘细分隔线
                SketchUnderline(seed: 7.7)
                    .stroke(palette.ink.opacity(0.16), style: StrokeStyle(lineWidth: 1.2, lineCap: .round))
                    .frame(height: 5)
                    .accessibilityHidden(true)

                // 3. 重温开屏涂鸦
                Button {
                    replayWelcome()
                } label: {
                    HStack(spacing: 9) {
                        GrugIcon(.sunrise, size: 17)
                            .foregroundStyle(palette.seal)
                            .accessibilityHidden(true)
                        Text("重温开屏涂鸦")
                            .grugText(.label)
                            .foregroundStyle(palette.ink)
                        Spacer()
                        Text("再去画两笔")
                            .grugText(.micro)
                            .foregroundStyle(palette.soft)
                    }
                    .padding(.horizontal, 14)
                    .frame(maxWidth: .infinity, minHeight: 46)
                    .background(
                        SketchFrame(wobble: 1.8, seed: 5.1)
                            .fill(palette.background.opacity(0.55))
                    )
                    .overlay(
                        SketchFrame(wobble: 1.8, seed: 5.1)
                            .stroke(
                                palette.ink.opacity(0.30),
                                style: StrokeStyle(lineWidth: 1.4, lineCap: .round, lineJoin: .round)
                            )
                    )
                    .contentShape(Rectangle())
                }
                .buttonStyle(.grugPress)
                .accessibilityLabel("重温开屏涂鸦")
                .accessibilityHint("重新打开可随手涂鸦的日出欢迎页")
            }
            .padding(16)
            .background(
                SketchFrame(wobble: 2.0, seed: 4.6)
                    .fill(palette.card.opacity(0.72))
            )
            .overlay(
                SketchFrame(wobble: 2.0, seed: 4.6)
                    .stroke(
                        palette.ink.opacity(0.24),
                        style: StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round)
                    )
            )
        }
    }

    private func surfaceSwatchButton(_ item: PaperSurface) -> some View {
        let selected = preferences.surface == item
        return Button {
            if reduceMotion {
                preferences.surface = item
            } else {
                withAnimation(.easeInOut(duration: 0.2)) {
                    preferences.surface = item
                }
            }
            triggerLightHaptic()
        } label: {
            VStack(spacing: 5) {
                ZStack {
                    if item == .system {
                        HStack(spacing: 0) {
                            Palette.paper
                            Palette.cave
                        }
                        .frame(width: 28, height: 28)
                        .clipShape(Circle())
                    } else {
                        Circle()
                            .fill(item.swatchPaperColor)
                            .frame(width: 28, height: 28)
                            .overlay {
                                SketchUnderline(seed: 1.6)
                                    .stroke(
                                        item.swatchInkColor,
                                        style: StrokeStyle(lineWidth: 2.2, lineCap: .round)
                                    )
                                    .frame(width: 12, height: 4)
                            }
                    }

                    Circle()
                        .strokeBorder(
                            palette.ink.opacity(selected ? 0.55 : 0.25),
                            lineWidth: selected ? 1.4 : 1.0
                        )
                        .frame(width: 28, height: 28)

                    if selected {
                        SketchFrame(wobble: 1.3, seed: 2.9)
                            .stroke(
                                palette.seal,
                                style: StrokeStyle(lineWidth: 1.8, lineCap: .round, lineJoin: .round)
                            )
                            .frame(width: 36, height: 36)
                    }
                }
                .frame(width: 40, height: 40)

                Text(item.title)
                    .grugText(.micro)
                    .foregroundStyle(selected ? palette.ink : palette.soft)
                    .lineLimit(1)
            }
            .frame(minWidth: 46, minHeight: 58)
            .contentShape(Rectangle())
        }
        .buttonStyle(.grugPress)
        .accessibilityLabel("\(item.title)，\(item.subtitle)")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func replayWelcome() {
        triggerLightHaptic()
        if reduceMotion {
            preferences.hasFinishedFirstRun = false
        } else {
            withAnimation(.easeInOut(duration: 0.25)) {
                preferences.hasFinishedFirstRun = false
            }
        }
    }

    private func triggerLightHaptic() {
        guard preferences.hapticsEnabled else { return }
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }

    // MARK: - 数据

    private func recomputeVisible() {
        let trimmedQuery = query.trimmingCharacters(in: .whitespacesAndNewlines)

        visibleFavorites = favorites.filter { entry in
            if let theme = themeFilter, entry.theme != theme { return false }
            guard !trimmedQuery.isEmpty else { return true }
            return entry.text.localizedCaseInsensitiveContains(trimmedQuery)
                || entry.caption.localizedCaseInsensitiveContains(trimmedQuery)
                || (entry.theme?.title.localizedCaseInsensitiveContains(trimmedQuery) ?? false)
        }

        visibleHistory = history.filter { entry in
            if let theme = themeFilter, entry.theme != theme { return false }
            guard !trimmedQuery.isEmpty else { return true }
            return entry.text.localizedCaseInsensitiveContains(trimmedQuery)
                || entry.note.localizedCaseInsensitiveContains(trimmedQuery)
                || (entry.theme?.title.localizedCaseInsensitiveContains(trimmedQuery) ?? false)
        }

        let now = Date()
        var order: [String] = []
        var buckets: [String: [HistoryEntry]] = [:]
        for entry in visibleHistory {
            let key = DateLabels.monthSection(entry.day, now: now)
            if buckets[key] == nil {
                buckets[key] = []
                order.append(key)
            }
            buckets[key]?.append(entry)
        }
        groupedHistory = order.map { HistoryGroup(title: $0, entries: buckets[$0] ?? []) }
    }

    private func reload() {
        let favoritesDescriptor = FetchDescriptor<StoneShelfItem>(
            sortBy: [SortDescriptor(\StoneShelfItem.savedAt, order: .reverse)]
        )
        let items = (try? modelContext.fetch(favoritesDescriptor)) ?? []
        let savedIDs = Set(items.map { $0.wisdomID })

        let historyDescriptor = FetchDescriptor<WisdomRecord>(
            predicate: #Predicate { $0.readCount > 0 },
            sortBy: [SortDescriptor(\WisdomRecord.day, order: .reverse)]
        )
        let records = (try? modelContext.fetch(historyDescriptor)) ?? []
        let doodledWisdomIDs = Set(records.filter { $0.strokeCount > 0 }.map { $0.wisdomID })

        favorites = items.map { item in
            let wisdom = WisdomLibrary.wisdom(id: item.wisdomID)
            return ShelfEntry(
                id: item.wisdomID,
                wisdomID: item.wisdomID,
                text: wisdom?.text ?? Wisdom.placeholder.text,
                theme: wisdom?.theme,
                caption: item.caption,
                savedAt: item.savedAt,
                savedOnDay: item.savedOnDay,
                hasDoodle: doodledWisdomIDs.contains(item.wisdomID)
            )
        }

        history = records.map { record in
            let wisdom = WisdomLibrary.wisdom(id: record.wisdomID)
            return HistoryEntry(
                id: record.dayNumber,
                dayNumber: record.dayNumber,
                wisdomID: record.wisdomID,
                day: record.day,
                text: wisdom?.text ?? record.displayText,
                theme: wisdom?.theme,
                note: record.noteText.trimmingCharacters(in: .whitespacesAndNewlines),
                isFavorite: record.isFavorite || savedIDs.contains(record.wisdomID),
                hasDoodle: record.strokeCount > 0,
                lastSeenAt: record.lastSeenAt
            )
        }

        recomputeVisible()
    }
}

// MARK: - 列表用的纯值数据（不持有活的 SwiftData @Model 引用）

struct ShelfEntry: Identifiable, Sendable {
    let id: Int
    let wisdomID: Int
    let text: String
    let theme: WisdomTheme?
    let caption: String
    let savedAt: Date
    let savedOnDay: Date
    let hasDoodle: Bool
}

struct HistoryEntry: Identifiable, Sendable {
    let id: Int
    let dayNumber: Int
    let wisdomID: Int
    let day: Date
    let text: String
    let theme: WisdomTheme?
    let note: String
    let isFavorite: Bool
    let hasDoodle: Bool
    let lastSeenAt: Date?
}

struct HistoryGroup: Identifiable, Sendable {
    let title: String
    let entries: [HistoryEntry]
    var id: String { title }
}

extension Notification.Name {
    /// 石匣或今日页收藏/随感变更时发出，驱动两处同步刷新。
    static let shelfNeedsReload = Notification.Name("xiaoshiji.shelfNeedsReload")
}

#Preview {
    NavigationStack {
        ShelfScreen()
    }
    .environment(PreferencesStore(defaults: UserDefaults(suiteName: "preview") ?? .standard))
    .modelContainer(XiaoShiJiModelContainer.preview)
}
