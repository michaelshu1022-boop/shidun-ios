//
//  TodayScreen.swift
//
//  「今日」——一屏只有今天这一句。节点 2 的完整版：
//   · 中文日期 + 分类印记 + 阿砾 + 当日唯一的一句 + 一句简短注脚；
//   · 收藏/取消（写 WisdomRecord + StoneShelfItem）；
//   · 「我的随感」：就地写上或改一改，落 noteText；
//   · 「再翻一句」：把今天的这一页往旁边翻一下，随机看另一句（不动今天的副本）；
//      「回看往日」：打开任意过去一天的那一句（读过的日子直接读库）。
//   · 阅读足迹：每翻开一天记一笔 ReadingSession，今日页脚显示「读过 N 天」。
//
//  主仪式感：默认永远先看到「今天」的卡片；翻出去的东西都是临时预览，一关就回到今天。
//

import SwiftUI
import SwiftData
import UIKit
import Observation

@Observable
@MainActor
final class TodayModel {
    var preview: PreviewStone?
    var savedWisdomIDs: Set<Int> = []
    var readDays: Int = 0
    var readVisits: Int = 0
    var mood: AliyiMood = .calm
    var errorText: String?
    var revision: Int = 0

    func refresh(using context: ModelContext) {
        let repo = WisdomRepository(context: context)
        let stats = repo.readingStats()
        readDays = stats.days
        readVisits = stats.visits
        savedWisdomIDs = Self.shelfIDs(in: context)
        revision += 1
    }

    static func shelfIDs(in context: ModelContext) -> Set<Int> {
        let descriptor = FetchDescriptor<StoneShelfItem>()
        let items = (try? context.fetch(descriptor)) ?? []
        return Set(items.map { $0.wisdomID })
    }
}

struct TodayScreen: View {

    @Environment(\.modelContext) private var modelContext
    @Environment(PreferencesStore.self) private var preferences
    @Environment(\.colorScheme) private var colorScheme

    @State private var model = TodayModel()
    @State private var daily = DailyWisdom()
    @State private var todayRecord: WisdomRecord?

    // 阿砾
    @State private var bubble: String?
    @State private var bubbleTask: Task<Void, Never>?
    @State private var nudge = 0

    // 笔记
    @State private var noteDraft: String = ""
    @State private var isEditingNote = false
    @FocusState private var noteFocused: Bool

    // 回看往日
    @State private var showPastSheet = false

    private var palette: SurfacePalette { SurfacePalette(colorScheme: colorScheme) }

    /// 预览（再翻 / 往日）或今天。
    private var activeRecord: WisdomRecord {
        model.preview?.record ?? todayRecord ?? WisdomRecord(wisdomID: 0, dayNumber: 0, day: Date())
    }

    private var isPreviewing: Bool { model.preview != nil }

    /// 当前这张卡是否已在石匣里（今日看记录，临时看查集合）。
    private var isFavoriteOnActive: Bool {
        if model.preview != nil {
            return model.savedWisdomIDs.contains(activeRecord.wisdomID)
        }
        return todayRecord?.isFavorite ?? false
    }

    var body: some View {
        ZStack {
            palette.background.ignoresSafeArea()

            ScrollView {
                VStack(spacing: Metrics.sectionGap) {
                    header
                    if isPreviewing { previewBanner }
                    stoneCard
                    if !isPreviewing { noteSection }
                    footrow
                }
                .padding(.horizontal, Metrics.pagePadding)
                .padding(.top, 24)
                .padding(.bottom, 48)
            }
        }
        .task(priority: .userInitiated) { openToday() }
        .onChange(of: todayRecord?.noteText) { _, newValue in
            if !isEditingNote { noteDraft = newValue ?? "" }
        }
        .onReceive(NotificationCenter.default.publisher(for: .pastDayChosen)) { note in
            guard let date = note.object as? Date else { return }
            showPast(date: date)
        }
        .sheet(isPresented: $showPastSheet) {
            PastDaysSheet()
                .environment(preferences)
        }
    }

    // MARK: - 头部

    private var header: some View {
        VStack(spacing: Metrics.itemGap) {
            ZStack(alignment: .bottom) {
                Aliyi(
                    size: 92,
                    mood: model.mood,
                    lineColor: palette.ink,
                    bodyColor: Palette.stone.opacity(colorScheme == .dark ? 0.30 : 0.22)
                )
                .contentShape(Rectangle())
                .onTapGesture { pokeAliyi() }
                .accessibilityAddTraits(.isButton)
                .accessibilityHint("轻点阿砾")

                if let bubble {
                    Text(bubble)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(palette.ink)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(palette.card)
                                .shadow(color: .black.opacity(0.08), radius: 6, y: 2)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .strokeBorder(palette.hairline, lineWidth: 1)
                        )
                        .offset(y: -92)
                        .transition(.scale(scale: 0.9, anchor: .bottom).combined(with: .opacity))
                        .accessibilityLabel("阿砾说：\(bubble)")
                }
            }
            .frame(height: 104)
            .sensoryFeedback(.impact(weight: .soft), trigger: nudge)

            Text(DateLabels.dayWithWeekday(activeRecord.dayNumber == 0 ? Date() : activeRecord.day))
                .font(TypeStyle.footnote)
                .foregroundStyle(palette.soft)
                .monospacedDigit()
        }
    }

    private func pokeAliyi() {
        nudge += 1
        let line = AliyiVoice.nextLine(after: bubble)
        withAnimation(.spring(duration: 0.28, bounce: 0.35)) { bubble = line }
        if !isPreviewing { model.mood = .giggle }
        bubbleTask?.cancel()
        bubbleTask = Task { @MainActor in
            guard !Task.isCancelled else { return }
            try? await Task.sleep(for: .seconds(3.2))
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.2)) { bubble = nil }
            if !isPreviewing { model.mood = .calm }
        }
    }

    // MARK: - 预览横幅

    private var previewBanner: some View {
        HStack(spacing: 8) {
            Text(model.preview?.bannerText ?? "")
                .font(TypeStyle.label)
                .foregroundStyle(Palette.seal)
            Spacer()
            Button("回到今天") { goBackToToday() }
                .font(TypeStyle.label)
                .foregroundStyle(palette.soft)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Palette.seal.opacity(0.08))
        )
    }

    // MARK: - 石头卡片

    private var stoneCard: some View {
        VStack(alignment: .leading, spacing: 20) {
            Text(activeRecord.displayText)
                .font(statementFont)
                .foregroundStyle(palette.ink)
                .lineSpacing(8)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityAddTraits(.isHeader)
                .id(model.preview?.id ?? UUID())

            Text(model.preview?.footnote ?? "今天的这一块，只属于今天。")
                .font(TypeStyle.footnote)
                .foregroundStyle(palette.soft)

            Divider().overlay(palette.hairline)

            HStack(spacing: Metrics.itemGap) {
                ThemeChip(title: activeRecord.wisdom?.theme.title ?? " ", palette: palette)
                Spacer()
                favoriteButton
            }
        }
        .padding(Metrics.cardPadding)
        .background(
            RoundedRectangle(cornerRadius: Metrics.cardRadius, style: .continuous)
                .fill(palette.card)
        )
        .overlay(
            RoundedRectangle(cornerRadius: Metrics.cardRadius, style: .continuous)
                .strokeBorder(palette.hairline, lineWidth: 1)
        )
    }

    private var statementFont: Font {
        activeRecord.displayText.count <= 22 ? TypeStyle.statement : TypeStyle.statementCompact
    }

    private var favoriteButton: some View {
        Button {
            toggleFavoriteOnActive()
        } label: {
            Label(isFavoriteOnActive ? "已收进石匣" : "收进石匣",
                  systemImage: isFavoriteOnActive ? "seal.fill" : "seal")
                .font(TypeStyle.label)
                .foregroundStyle(isFavoriteOnActive ? Palette.seal : palette.soft)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(isFavoriteOnActive ? "已收进石匣，轻点取消" : "收进石匣")
    }

    private func toggleFavoriteOnActive() {
        let repo = WisdomRepository(context: modelContext, daily: daily)
        if model.preview != nil {
            let id = activeRecord.wisdomID
            if model.savedWisdomIDs.contains(id) {
                repo.removeFromShelf(wisdomID: id)
            } else {
                repo.addToShelf(wisdomID: id)
            }
        } else if let todayRecord {
            withAnimation(.snappy(duration: 0.2)) { repo.toggleFavorite(record: todayRecord) }
        }
        model.refresh(using: modelContext)
        if preferences.hapticsEnabled {
            UIImpactFeedbackGenerator(style: .soft).impactOccurred()
        }
    }

    // MARK: - 我的随感

    private var noteSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("我的随感")
                    .font(TypeStyle.sectionTitle)
                    .foregroundStyle(palette.ink)
                Spacer()
                if isEditingNote {
                    Button("完成") { commitNote() }
                        .font(TypeStyle.label)
                        .foregroundStyle(Palette.seal)
                } else {
                    Button("写一句") { beginEditingNote() }
                        .font(TypeStyle.label)
                        .foregroundStyle(palette.soft)
                }
            }

            if isEditingNote {
                TextField("想说什么，就写一句。", text: $noteDraft, axis: .vertical)
                    .lineLimit(2...6)
                    .font(TypeStyle.body)
                    .foregroundStyle(palette.ink)
                    .focused($noteFocused)
                    .padding(14)
                    .background(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(palette.card)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .strokeBorder(palette.hairline, lineWidth: 1)
                    )
                    .onSubmit { commitNote() }
            } else {
                Button { beginEditingNote() } label: {
                    Text(displayNote.isEmpty ? "今天想给自己的这句话留点什么？" : displayNote)
                        .font(TypeStyle.body)
                        .foregroundStyle(displayNote.isEmpty ? palette.soft.opacity(0.75) : palette.ink)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(14)
                        .background(
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .fill(palette.card)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .strokeBorder(palette.hairline, lineWidth: 1)
                        )
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var displayNote: String {
        (todayRecord?.noteText ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func beginEditingNote() {
        noteDraft = todayRecord?.noteText ?? ""
        withAnimation(.easeInOut(duration: 0.15)) { isEditingNote = true }
        noteFocused = true
    }

    private func commitNote() {
        guard let todayRecord else { return }
        let trimmed = noteDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        WisdomRepository(context: modelContext, daily: daily).setNote(trimmed, on: todayRecord)
        withAnimation(.easeInOut(duration: 0.15)) { isEditingNote = false }
        noteFocused = false
    }

    // MARK: - 底排：再翻一句 / 回看往日 / 足迹

    private var footrow: some View {
        VStack(spacing: 18) {
            HStack(spacing: 10) {
                Button {
                    flipOne()
                } label: {
                    Label("再翻一句", systemImage: "arrow.triangle.2.circlepath")
                        .font(TypeStyle.label)
                        .foregroundStyle(palette.ink)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .fill(palette.card)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .strokeBorder(palette.hairline, lineWidth: 1)
                        )
                }
                .buttonStyle(.plain)

                Button {
                    showPastSheet = true
                } label: {
                    Label("回看往日", systemImage: "clock.arrow.circlepath")
                        .font(TypeStyle.label)
                        .foregroundStyle(palette.ink)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .fill(palette.card)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .strokeBorder(palette.hairline, lineWidth: 1)
                        )
                }
                .buttonStyle(.plain)
            }

            Text("读过 \(model.readDays) 天 · 翻开 \(model.readVisits) 次")
                .font(TypeStyle.footnote)
                .foregroundStyle(palette.soft)
                .monospacedDigit()
        }
    }

    // MARK: - 动作

    private func openToday() {
        guard todayRecord == nil else { return }
        let repository = WisdomRepository(context: modelContext, daily: daily)
        let record = repository.openToday()
        todayRecord = record
        noteDraft = record.noteText
        repository.logReading(record: record)
        model.refresh(using: modelContext)
    }

    /// 「再翻一句」：随机看另一条作为临时预览，不动今天的副本。
    private func flipOne() {
        let currentID = activeRecord.wisdomID
        let pool = WisdomLibrary.all.filter { $0.id != currentID && $0.id != daily.today().id }
        guard let pick = pool.randomElement() else { return }
        withAnimation(.easeInOut(duration: 0.18)) {
            model.preview = PreviewStone(
                record: WisdomRecord(wisdomID: pick.id, dayNumber: -1, day: Date()),
                kind: .flipped,
                footnote: "随手翻到的另一块，不是今天的那一块。"
            )
            model.mood = .thinking
        }
        isEditingNote = false
    }

    /// 从「回看往日」里选了一天：读它（没有记录就现场落一份），作为临时预览。
    private func showPast(date: Date) {
        let repo = WisdomRepository(context: modelContext, daily: daily)
        let day = Calendar.current.startOfDay(for: date)
        let record: WisdomRecord
        if let existing = repo.record(forDay: repo.daily.dayNumber(of: day)) {
            existing.readCount += 1
            existing.lastSeenAt = Date()
            record = existing
        } else {
            let fresh = WisdomRecord(
                wisdomID: repo.daily.wisdom(on: day).id,
                dayNumber: repo.daily.dayNumber(of: day),
                day: day
            )
            modelContext.insert(fresh)
            record = fresh
        }
        repo.logReading(record: record)
        do { try modelContext.save() } catch { model.errorText = "没记下这一天，稍后再试。" }
        model.refresh(using: modelContext)
        withAnimation(.easeInOut(duration: 0.18)) {
            model.preview = PreviewStone(record: record, kind: .past,
                                         footnote: "这一天，原来是这样的一句话。")
            model.mood = .calm
        }
    }

    private func goBackToToday() {
        withAnimation(.easeInOut(duration: 0.18)) {
            model.preview = nil
            model.mood = .calm
        }
        model.refresh(using: modelContext)
    }
}

// MARK: - 临时预览的那块石头

struct PreviewStone: Identifiable {
    enum Kind {
        case flipped
        case past
    }

    let id = UUID()
    let record: WisdomRecord
    let kind: Kind
    let footnote: String

    var bannerText: String {
        switch kind {
        case .flipped: return "随手一翻"
        case .past: return "往日 · \(DateLabels.day(record.day))"
        }
    }
}

// MARK: - 分类印记

struct ThemeChip: View {
    let title: String
    let palette: SurfacePalette

    var body: some View {
        Text(title)
            .font(TypeStyle.label)
            .foregroundStyle(palette.soft)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(Capsule().fill(palette.chipFill))
    }
}

// MARK: - 回看往日

/// 最近 30 天里挑一天打开。只列「今天及之前」，不提前看未来。
struct PastDaysSheet: View {

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Environment(\.colorScheme) private var colorScheme

    @State private var records: [WisdomRecord] = []

    private var palette: SurfacePalette { SurfacePalette(colorScheme: colorScheme) }

    private var days: [(day: Date, record: WisdomRecord?)] {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        return (1...30).compactMap { offset in
            guard let date = calendar.date(byAdding: .day, value: -offset, to: today) else { return nil }
            return (date, recordOn(date))
        }
    }

    var body: some View {
        NavigationStack {
            ZStack {
                palette.background.ignoresSafeArea()
                ScrollView {
                    LazyVStack(spacing: 10) {
                        ForEach(days, id: \.day) { item in
                            pastRow(item.day, record: item.record)
                        }
                    }
                    .padding(.horizontal, Metrics.pagePadding)
                    .padding(.vertical, 16)
                }
            }
            .navigationTitle("回看往日")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("关上") { dismiss() }
                        .foregroundStyle(Palette.seal)
                }
            }
        }
        .task { loadRecords() }
    }

    private func pastRow(_ date: Date, record: WisdomRecord?) -> some View {
        let wisdom = record?.wisdom ?? DailyWisdom().wisdom(on: date)
        return Button {
            NotificationCenter.default.post(name: .pastDayChosen, object: date)
            dismiss()
        } label: {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(DateLabels.day(date))
                        .font(TypeStyle.label)
                        .foregroundStyle(palette.soft)
                    Spacer()
                    if record != nil {
                        Image(systemName: "eye")
                            .font(.system(size: 11))
                            .foregroundStyle(palette.soft)
                    }
                    if record?.isFavorite == true {
                        Image(systemName: "seal.fill")
                            .font(.system(size: 11))
                            .foregroundStyle(Palette.seal)
                    }
                }
                Text(wisdom?.text ?? Wisdom.placeholder.text)
                    .font(TypeStyle.body)
                    .foregroundStyle(palette.ink)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(palette.card)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(palette.hairline, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }

    private func recordOn(_ date: Date) -> WisdomRecord? {
        let day = Calendar.current.startOfDay(for: date)
        return records.first { Calendar.current.isDate($0.day, inSameDayAs: day) }
    }

    private func loadRecords() {
        let cutoff = Calendar.current.date(byAdding: .day, value: -30, to: Calendar.current.startOfDay(for: Date())) ?? Date()
        let descriptor = FetchDescriptor<WisdomRecord>(
            predicate: #Predicate { $0.day >= cutoff }
        )
        records = (try? modelContext.fetch(descriptor)) ?? []
    }
}

extension Notification.Name {
    static let pastDayChosen = Notification.Name("xiaoshiji.pastDayChosen")
}

// MARK: - 预览

#Preview {
    TodayScreen()
        .environment(PreferencesStore(defaults: UserDefaults(suiteName: "preview") ?? .standard))
        .modelContainer(XiaoShiJiModelContainer.preview)
}
