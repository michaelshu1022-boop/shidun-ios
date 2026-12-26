//
//  StoneDetailView.swift
//
//  一块石头的详情：从石匣或历史时间线点进来都到这里。
//  可做三件事：看全文 + 分类 + 那天的日子；取消/加回收藏；写或改随感。
//  关掉时通知列表重新读库（shelfNeedsReload）。
//

import SwiftUI
import SwiftData
import UIKit

struct StoneDetailView: View {

    enum Kind {
        /// 从石匣（收藏）列表进来：手里是 StoneShelfItem。
        case shelf(StoneShelfItem)
        /// 从历史时间线进来：手里是某一天 WisdomRecord。
        case day(WisdomRecord)
    }

    let kind: Kind

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Environment(\.colorScheme) private var colorScheme
    @Environment(PreferencesStore.self) private var preferences

    @State private var queryRecord: WisdomRecord?
    @State private var queryShelfItem: StoneShelfItem?
    @State private var loaded = false
    @State private var isFavorite = false
    @State private var noteText = ""
    @State private var isEditingNote = false
    @State private var savedHint: String?
    @FocusState private var noteFocused: Bool

    private var palette: SurfacePalette { SurfacePalette(colorScheme: colorScheme) }

    private var wisdomID: Int {
        switch kind {
        case .shelf(let item): return item.wisdomID
        case .day(let record): return record.wisdomID
        }
    }

    private var wisdom: Wisdom? { WisdomLibrary.wisdom(id: wisdomID) }

    private var dayDate: Date? {
        switch kind {
        case .shelf(let item): return item.savedOnDay
        case .day(let record): return record.day
        }
    }

    private var noteValue: String {
        queryRecord?.noteText ?? noteText
    }

    var body: some View {
        ZStack {
            palette.background.ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    if let day = dayDate { dateLine(day) }
                    statement
                    metaRow
                    Divider().overlay(palette.hairline)
                    noteBlock
                }
                .padding(.horizontal, Metrics.pagePadding)
                .padding(.top, 16)
                .padding(.bottom, 48)
            }
        }
        .navigationTitle("这一块石头")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    if isEditingNote { commitNote() }
                    dismiss()
                } label: {
                    Text(isEditingNote ? "存下" : "关上")
                        .font(TypeStyle.label)
                        .foregroundStyle(Palette.seal)
                }
            }
        }
        .task(id: wisdomID) { load() }
        .onDisappear {
            NotificationCenter.default.post(name: .shelfNeedsReload, object: nil)
        }
    }

    // MARK: - 内容

    private func dateLine(_ date: Date) -> some View {
        Text(DateLabels.dayWithWeekday(date))
            .font(TypeStyle.footnote)
            .foregroundStyle(palette.soft)
            .monospacedDigit()
    }

    private var statement: some View {
        Text(wisdom?.text ?? Wisdom.placeholder.text)
            .font(wisdom?.text.count ?? 0 <= 22 ? TypeStyle.statementCompact : TypeStyle.statementCompact)
            .foregroundStyle(palette.ink)
            .lineSpacing(8)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityAddTraits(.isHeader)
    }

    private var metaRow: some View {
        HStack(spacing: 10) {
            if let theme = wisdom?.theme {
                ThemeChip(title: theme.title, palette: palette)
            }
            Spacer()
            Button {
                toggleFavorite()
            } label: {
                Label(isFavorite ? "已收进石匣" : "收进石匣",
                      systemImage: isFavorite ? "seal.fill" : "seal")
                    .font(TypeStyle.label)
                    .foregroundStyle(isFavorite ? Palette.seal : palette.soft)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(isFavorite ? "已收进石匣，轻点取消" : "收进石匣")
        }
    }

    private var noteBlock: some View {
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
                    Button("写一句") {
                        noteDraftStart(initial: noteValue)
                        withAnimation(.easeInOut(duration: 0.15)) { isEditingNote = true }
                        noteFocused = true
                    }
                    .font(TypeStyle.label)
                    .foregroundStyle(palette.soft)
                }
            }

            if isEditingNote {
                TextField("想说什么，就写一句。", text: $noteText, axis: .vertical)
                    .lineLimit(2...8)
                    .font(TypeStyle.body)
                    .foregroundStyle(palette.ink)
                    .focused($noteFocused)
                    .onSubmit { commitNote() }
                    .padding(14)
            } else {
                Text(noteValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                     ? "还没写。"
                     : noteValue.trimmingCharacters(in: .whitespacesAndNewlines))
                    .font(TypeStyle.body)
                    .foregroundStyle(noteValue.isEmpty ? palette.soft.opacity(0.75) : palette.ink)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(14)
            }

            if let savedHint {
                Text(savedHint)
                    .font(TypeStyle.footnote)
                    .foregroundStyle(Palette.seal)
                    .transition(.opacity)
            }
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(palette.card)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(palette.hairline, lineWidth: 1)
        )
    }

    // MARK: - 动作

    private func load() {
        guard !loaded else { return }
        loaded = true

        let targetID = wisdomID
        let recordDescriptor = FetchDescriptor<WisdomRecord>(
            predicate: #Predicate { $0.wisdomID == targetID },
            sortBy: [SortDescriptor(\WisdomRecord.lastSeenAt, order: .reverse)]
        )
        queryRecord = ((try? modelContext.fetch(recordDescriptor)) ?? []).first

        let shelfDescriptor = FetchDescriptor<StoneShelfItem>(
            predicate: #Predicate { $0.wisdomID == targetID }
        )
        queryShelfItem = ((try? modelContext.fetch(shelfDescriptor)) ?? []).first

        switch kind {
        case .shelf(let item):
            isFavorite = true
            noteText = queryRecord?.noteText ?? item.caption
        case .day(let record):
            isFavorite = record.isFavorite
            noteText = record.noteText
        }
    }

    private func noteDraftStart(initial: String) {
        if noteText.isEmpty { noteText = initial }
    }

    private func toggleFavorite() {
        let repo = WisdomRepository(context: modelContext)
        if isFavorite {
            // 取消：从石匣拿掉，并把这一条 wisdom 对应的所有 WisdomRecord.isFavorite 归零。
            repo.removeFromShelf(wisdomID: wisdomID)
            isFavorite = false
        } else {
            repo.addToShelf(wisdomID: wisdomID, caption: noteText)
            isFavorite = true
        }
        reloadFavoriteState()
        if preferences.hapticsEnabled {
            UIImpactFeedbackGenerator(style: .soft).impactOccurred()
        }
        flash("已记下")
    }

    private func reloadFavoriteState() {
        let targetID = wisdomID
        let descriptor = FetchDescriptor<StoneShelfItem>(
            predicate: #Predicate { $0.wisdomID == targetID }
        )
        isFavorite = (((try? modelContext.fetch(descriptor)) ?? []).first != nil)
    }

    private func commitNote() {
        let trimmed = noteText.trimmingCharacters(in: .whitespacesAndNewlines)
        noteText = trimmed
        let repo = WisdomRepository(context: modelContext)

        // 优先写到当前这一天对应的 WisdomRecord；没有就找同一句的其他日子；再没有就建「今天」一条。
        if let target = resolvedRecord() {
            repo.setNote(trimmed, on: target)
        }
        // 收藏项上的 caption 也一起更新（即便这条没在石匣里，也不报错）。
        let targetID = wisdomID
        let descriptor = FetchDescriptor<StoneShelfItem>(
            predicate: #Predicate { $0.wisdomID == targetID }
        )
        if let item = ((try? modelContext.fetch(descriptor)) ?? []).first {
            item.caption = String(trimmed.prefix(80))
            try? modelContext.save()
        }
        withAnimation(.easeInOut(duration: 0.15)) { isEditingNote = false }
        noteFocused = false
        flash("随感存下了")
    }

    private func resolvedRecord() -> WisdomRecord? {
        if let record = queryRecord { return record }
        if case .day(let record) = kind { return record }
        return nil
    }

    private func flash(_ text: String) {
        withAnimation(.easeInOut(duration: 0.15)) { savedHint = text }
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(1.6))
            withAnimation(.easeOut(duration: 0.2)) {
                if savedHint == text { savedHint = nil }
            }
        }
    }
}

#Preview {
    NavigationStack {
        Text("详情预览需要真实数据")
    }
    .environment(PreferencesStore(defaults: UserDefaults(suiteName: "preview") ?? .standard))
    .modelContainer(XiaoShiJiModelContainer.preview)
}
