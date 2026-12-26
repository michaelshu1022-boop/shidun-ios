//
//  ShelfScreen.swift
//
//  「石匣」——你捡过的石头都在这儿。
//
//  两块内容，一个页面：
//   · 收藏：石匣里存下的句子（StoneShelfItem），按收藏时间倒序；
//   · 历史：读过的日子（WisdomRecord，readCount > 0），按日子倒序，按月分组。
//  上面一条很轻的分段切换（收藏 / 历史）、一个中文搜索框、一排分类印记（全部 + 8 个分类）。
//  点任意一条 → 看详情，可取消收藏、改随感。
//  空状态有阿砾和一句人话。
//

import SwiftUI
import SwiftData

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

struct ShelfScreen: View {

    @Environment(\.modelContext) private var modelContext
    @Environment(\.colorScheme) private var colorScheme

    @State private var segment: ShelfSegment = .favorites
    @State private var query = ""
    @State private var themeFilter: WisdomTheme?

    @State private var favorites: [ShelfEntry] = []
    @State private var history: [HistoryEntry] = []

    private var palette: SurfacePalette { SurfacePalette(colorScheme: colorScheme) }

    var body: some View {
        ZStack {
            palette.background.ignoresSafeArea()

            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    header
                    segmentPicker
                    searchField
                    themeFilterRow
                    content
                }
                .padding(.horizontal, Metrics.pagePadding)
                .padding(.top, 24)
                .padding(.bottom, 96) // 给底部导航留位置
            }
        }
        .task(id: segment) { reload() }
        .onChange(of: query) { _, _ in reload() }
        .onChange(of: themeFilter) { _, _ in reload() }
        .onReceive(NotificationCenter.default.publisher(for: .shelfNeedsReload)) { _ in reload() }
    }

    // MARK: - 头部

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("石匣")
                .font(TypeStyle.title)
                .foregroundStyle(palette.ink)
            Text("捡回来的石头，都在这里。")
                .font(TypeStyle.footnote)
                .foregroundStyle(palette.soft)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - 分段切换

    private var segmentPicker: some View {
        HStack(spacing: 8) {
            ForEach(ShelfSegment.allCases) { item in
                let selected = segment == item
                Button {
                    withAnimation(.easeInOut(duration: 0.15)) { segment = item }
                } label: {
                    Text(item.title)
                        .font(TypeStyle.label)
                        .foregroundStyle(selected ? palette.card : palette.soft)
                        .padding(.horizontal, 18)
                        .padding(.vertical, 8)
                        .background(
                            Capsule().fill(selected ? palette.ink : Color.clear)
                        )
                        .overlay(
                            Capsule().strokeBorder(palette.hairline, lineWidth: selected ? 0 : 1)
                        )
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
            Spacer()
            Text(countLabel)
                .font(TypeStyle.footnote)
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
            Image(systemName: "magnifyingglass")
                .font(.system(size: 14))
                .foregroundStyle(palette.soft)
            TextField("搜一句、搜分类、搜你那天的随感", text: $query)
                .font(TypeStyle.body)
                .foregroundStyle(palette.ink)
                .submitLabel(.search)
                .autocorrectionDisabled()
            if !query.isEmpty {
                Button {
                    query = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(palette.soft)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("清空搜索")
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(palette.card)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(palette.hairline, lineWidth: 1)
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
        Button(action: action) {
            Text(title)
                .font(TypeStyle.label)
                .foregroundStyle(selected ? Palette.seal : palette.soft)
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(
                    Capsule().fill(selected ? Palette.seal.opacity(0.12) : palette.card)
                )
                .overlay(
                    Capsule().strokeBorder(
                        selected ? Palette.seal.opacity(0.5) : palette.hairline,
                        lineWidth: 1
                    )
                )
        }
        .buttonStyle(.plain)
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

    private var visibleFavorites: [ShelfEntry] {
        favorites.filter { passes(entry: $0) }
    }

    private var visibleHistory: [HistoryEntry] {
        history.filter { passes(entry: $0) }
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
                    NavigationLink {
                        StoneDetailView(kind: .shelf(entry.item))
                    } label: {
                        favoriteRow(entry)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func favoriteRow(_ entry: ShelfEntry) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(entry.text)
                .font(TypeStyle.body)
                .foregroundStyle(palette.ink)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)

            if !entry.caption.isEmpty {
                Text(entry.caption)
                    .font(TypeStyle.footnote)
                    .foregroundStyle(palette.soft)
                    .lineLimit(2)
            }

            HStack(spacing: 8) {
                if let theme = entry.theme {
                    Text(theme.title)
                        .font(TypeStyle.label)
                        .foregroundStyle(palette.soft)
                }
                Spacer()
                Text("收于 \(DateLabels.day(entry.savedAt))")
                    .font(TypeStyle.label)
                    .foregroundStyle(palette.soft)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(palette.card)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(palette.hairline, lineWidth: 1)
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
            LazyVStack(alignment: .leading, spacing: 18) {
                ForEach(groupedHistory) { group in
                    VStack(alignment: .leading, spacing: 8) {
                        Text(group.title)
                            .font(TypeStyle.label)
                            .foregroundStyle(palette.soft)
                            .padding(.top, 4)

                        ForEach(group.entries) { entry in
                            NavigationLink {
                                StoneDetailView(kind: .day(entry.record))
                            } label: {
                                historyRow(entry)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
        }
    }

    private func historyRow(_ entry: HistoryEntry) -> some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(spacing: 0) {
                Circle()
                    .fill(Palette.seal.opacity(0.85))
                    .frame(width: 7, height: 7)
                Rectangle()
                    .fill(palette.hairline)
                    .frame(width: 1)
                    .frame(minHeight: 28)
            }
            .padding(.top, 6)

            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    Text(DateLabels.day(entry.record.day))
                        .font(TypeStyle.label)
                        .foregroundStyle(palette.soft)
                        .monospacedDigit()
                    if entry.record.isFavorite {
                        Image(systemName: "seal.fill")
                            .font(.system(size: 10))
                            .foregroundStyle(Palette.seal)
                    }
                    Spacer()
                    if let last = entry.lastSeenAt {
                        Text(DateLabels.time(last))
                            .font(TypeStyle.label)
                            .foregroundStyle(palette.soft.opacity(0.8))
                            .monospacedDigit()
                    }
                }
                Text(entry.text)
                    .font(TypeStyle.body)
                    .foregroundStyle(palette.ink)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                if !entry.note.isEmpty {
                    Text(entry.note)
                        .font(TypeStyle.footnote)
                        .foregroundStyle(palette.soft)
                        .lineLimit(2)
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(palette.card)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(palette.hairline, lineWidth: 1)
            )
        }
    }

    // MARK: - 空状态

    private func emptyState(title: String, detail: String) -> some View {
        VStack(spacing: 14) {
            Aliyi(
                size: 96,
                mood: .sleepy,
                lineColor: palette.ink,
                bodyColor: Palette.stone.opacity(colorScheme == .dark ? 0.30 : 0.22),
                animated: false
            )
            Text(title)
                .font(TypeStyle.sectionTitle)
                .foregroundStyle(palette.ink)
            Text(detail)
                .font(TypeStyle.footnote)
                .foregroundStyle(palette.soft)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 260)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 48)
        .padding(.bottom, 24)
    }

    // MARK: - 数据

    private func passes(entry: ShelfEntry) -> Bool {
        if let theme = themeFilter, entry.theme != theme { return false }
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return true }
        return entry.text.lowercased().contains(q)
            || entry.caption.lowercased().contains(q)
            || (entry.theme?.title.lowercased().contains(q) ?? false)
    }

    private func passes(entry: HistoryEntry) -> Bool {
        if let theme = themeFilter, entry.theme != theme { return false }
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return true }
        return entry.text.lowercased().contains(q)
            || entry.note.lowercased().contains(q)
            || (entry.theme?.title.lowercased().contains(q) ?? false)
    }

    private var groupedHistory: [HistoryGroup] {
        let calendar = Calendar.current
        let sorted = visibleHistory.sorted { $0.record.day > $1.record.day }
        var order: [String] = []
        var buckets: [String: [HistoryEntry]] = [:]
        for entry in sorted {
            let key = DateLabels.monthSection(entry.record.day)
            if buckets[key] == nil {
                buckets[key] = []
                order.append(key)
            }
            buckets[key]?.append(entry)
        }
        return order.map { HistoryGroup(title: $0, entries: buckets[$0] ?? []) }
    }

    private func reload() {
        let calendar = Calendar.current
        let favoritesDescriptor = FetchDescriptor<StoneShelfItem>(
            sortBy: [SortDescriptor(\StoneShelfItem.savedAt, order: .reverse)]
        )
        let items = (try? modelContext.fetch(favoritesDescriptor)) ?? []
        favorites = items.map { item in
            let wisdom = WisdomLibrary.wisdom(id: item.wisdomID)
            return ShelfEntry(
                id: item.wisdomID,
                wisdomID: item.wisdomID,
                text: wisdom?.text ?? Wisdom.placeholder.text,
                theme: wisdom?.theme,
                caption: item.caption,
                savedAt: item.savedAt,
                item: item
            )
        }

        let historyDescriptor = FetchDescriptor<WisdomRecord>(
            sortBy: [SortDescriptor(\WisdomRecord.day, order: .reverse)]
        )
        let records = ((try? modelContext.fetch(historyDescriptor)) ?? []).filter { $0.readCount > 0 }
        _ = calendar
        history = records.map { record in
            let wisdom = WisdomLibrary.wisdom(id: record.wisdomID)
            return HistoryEntry(
                id: record.dayNumber,
                text: wisdom?.text ?? record.displayText,
                theme: wisdom?.theme,
                note: record.noteText.trimmingCharacters(in: .whitespacesAndNewlines),
                lastSeenAt: record.lastSeenAt,
                record: record
            )
        }
    }
}

// MARK: - 列表用的轻量数据

struct ShelfEntry: Identifiable {
    let id: Int
    let wisdomID: Int
    let text: String
    let theme: WisdomTheme?
    let caption: String
    let savedAt: Date
    let item: StoneShelfItem
}

struct HistoryEntry: Identifiable {
    let id: Int
    let text: String
    let theme: WisdomTheme?
    let note: String
    let lastSeenAt: Date?
    let record: WisdomRecord
}

struct HistoryGroup: Identifiable {
    let title: String
    let entries: [HistoryEntry]
    var id: String { title }
}

extension Notification.Name {
    /// 石匣需要重新读库时（详情页改了收藏状态）由详情页发出。
    static let shelfNeedsReload = Notification.Name("xiaoshiji.shelfNeedsReload")
}

#Preview {
    NavigationStack {
        ShelfScreen()
    }
    .environment(PreferencesStore(defaults: UserDefaults(suiteName: "preview") ?? .standard))
    .modelContainer(XiaoShiJiModelContainer.preview)
}
