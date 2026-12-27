//
//  StoneDetailView.swift
//
//  一块石头的详情：从石匣或历史时间线点进来都到这里。
//  传入纯值路由 StoneDetailRoute（不持有活的 SwiftData @Model），
//  因此取消收藏删除 StoneShelfItem 时绝不会触发 SwiftData 失效对象崩溃。
//

import SwiftUI
import SwiftData
import UIKit
import PencilKit

/// 导航到石头详情页的纯值路由。
struct StoneDetailRoute: Hashable, Sendable {
    let wisdomID: Int
    /// 非 nil 表示从历史某一天进入，优先读写该 dayNumber 对应的 WisdomRecord。
    let dayNumber: Int?
    /// 展示用的日期（收藏日或阅读日）。
    let displayDate: Date?

    init(wisdomID: Int, dayNumber: Int? = nil, displayDate: Date? = nil) {
        self.wisdomID = wisdomID
        self.dayNumber = dayNumber
        self.displayDate = displayDate
    }
}

@MainActor
struct StoneDetailView: View {

    let route: StoneDetailRoute

    @Environment(\.modelContext) private var modelContext
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(PreferencesStore.self) private var preferences

    @State private var targetRecord: WisdomRecord?
    @State private var loaded = false
    @State private var isFavorite = false
    @State private var noteText = ""
    @State private var isEditingNote = false
    @State private var savedHint: String?
    @State private var hintTask: Task<Void, Never>?
    @FocusState private var noteFocused: Bool

    // 涂鸦
    @State private var isDoodling = false
    @State private var doodleDrawing = PKDrawing()
    @State private var doodleRevision = 0
    @State private var showShareSheet = false

    private var palette: SurfacePalette {
        SurfacePalette(surface: preferences.surface, colorScheme: colorScheme)
    }
    private var wisdom: Wisdom? { WisdomLibrary.wisdom(id: route.wisdomID) }
    private var trimmedNote: String {
        noteText.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// 只有存在对应 dayNumber 或已落库的同 wisdomID 记录时才允许绑定落盘涂鸦，
    /// 防止把「随手翻到」的收藏涂鸦误覆盖到其他日期的石头上。
    private var canEditDoodle: Bool {
        if targetRecord != nil { return true }
        if route.dayNumber != nil { return true }
        if let date = route.displayDate {
            return DailyWisdom(calendar: .autoupdatingCurrent).wisdom(on: date).id == route.wisdomID
        }
        return false
    }

    var body: some View {
        ZStack {
            PaperBackground(colorScheme: colorScheme, surface: preferences.surface)
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    if let day = route.displayDate { dateLine(day) }
                    statement
                    metaRow
                    doodleBlock
                    SketchUnderline(seed: 2.7)
                        .stroke(palette.ink.opacity(0.20), style: StrokeStyle(lineWidth: 1.8, lineCap: .round))
                        .frame(height: 6)
                    noteBlock
                }
                .padding(.horizontal, Metrics.pagePadding)
                .padding(.top, 16)
                .padding(.bottom, 48)
            }
            .scrollDisabled(isDoodling)
            .scrollDismissesKeyboard(.interactively)
        }
        .navigationTitle("这一块石头")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if isEditingNote {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("完成") { commitNote() }
                        .font(TypeStyle.label)
                        .foregroundStyle(palette.seal)
                }
            }
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("完成") { commitNote() }
                    .font(TypeStyle.label)
                    .foregroundStyle(palette.seal)
            }
        }
        .task(id: route) { load() }
        .sheet(isPresented: $showShareSheet) {
            ShareCardSheet(content: shareContent) {
                showShareSheet = false
            }
            .environment(preferences)
        }
        .onDisappear {
            hintTask?.cancel()
            hintTask = nil
            if isEditingNote {
                commitNote(silently: true)
            }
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
        let text = wisdom?.text ?? Wisdom.placeholder.text
        return Text(text)
            .font(text.count <= 22 ? TypeStyle.statement : TypeStyle.statementCompact)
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
            shareButton
            Button {
                toggleFavorite()
            } label: {
                HStack(spacing: 5) {
                    GrugIcon(isFavorite ? .sealFilled : .seal, size: 15)
                    Text(isFavorite ? "已收进石匣" : "收进石匣")
                        .font(TypeStyle.label)
                }
                .foregroundStyle(isFavorite ? palette.seal : palette.soft)
                .padding(.horizontal, 8)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(isFavorite ? "已收进石匣，轻点取消" : "收进石匣")
        }
    }

    private var shareButton: some View {
        Button {
            if isEditingNote { commitNote() }
            isDoodling = false
            showShareSheet = true
        } label: {
            HStack(spacing: 5) {
                GrugIcon(.share, size: 15)
                Text("分享")
                    .font(TypeStyle.label)
            }
            .foregroundStyle(palette.seal)
            .padding(.horizontal, 8)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("把这块石头做成分享卡片")
    }

    private var shareContent: ShareCardContent {
        ShareCardContent(
            wisdomText: wisdom?.text ?? Wisdom.placeholder.text,
            themeTitle: wisdom?.theme.title ?? "",
            dateLine: DateLabels.fullDay(route.displayDate ?? Date()),
            noteText: trimmedNote,
            drawing: doodleDrawing
        )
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
                        .foregroundStyle(palette.seal)
                        .frame(minWidth: 44, minHeight: 44, alignment: .trailing)
                        .contentShape(Rectangle())
                } else {
                    Button(trimmedNote.isEmpty ? "写一句" : "改一改") {
                        beginEditingNote()
                    }
                    .font(TypeStyle.label)
                    .foregroundStyle(palette.soft)
                    .frame(minWidth: 44, minHeight: 44, alignment: .trailing)
                    .contentShape(Rectangle())
                }
            }

            if isEditingNote {
                TextField("想说什么，就写一句。", text: $noteText, axis: .vertical)
                    .lineLimit(2...8)
                    .font(TypeStyle.body)
                    .foregroundStyle(palette.ink)
                    .focused($noteFocused)
                    .padding(14)
            } else {
                Button { beginEditingNote() } label: {
                    Text(trimmedNote.isEmpty ? "还没写，点这里记一句。" : trimmedNote)
                        .font(TypeStyle.body)
                        .foregroundStyle(trimmedNote.isEmpty ? palette.soft : palette.ink)
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                        .padding(14)
                }
                .buttonStyle(.plain)
            }

            if let savedHint {
                Text(savedHint)
                    .font(TypeStyle.footnote)
                    .foregroundStyle(palette.seal)
                    .transition(.opacity)
            }
        }
        .padding(18)
        .background(
            SketchCardBackground(
                fill: palette.card.opacity(0.78),
                border: palette.ink.opacity(0.26),
                lineWidth: 1.8,
                seed: 0.8
            )
            .padding(4)
        )
    }

    // MARK: - 涂鸦

    private var hasDoodle: Bool { !doodleDrawing.strokes.isEmpty }

    private var doodleBlock: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Text("涂鸦")
                    .font(TypeStyle.sectionTitle)
                    .foregroundStyle(palette.ink)
                if hasDoodle {
                    Text("已涂鸦")
                        .font(TypeStyle.label)
                        .foregroundStyle(palette.seal)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(
                            SketchFrame(wobble: 1.3, seed: 2.9)
                                .stroke(palette.seal.opacity(0.50), style: StrokeStyle(lineWidth: 1.3, lineCap: .round))
                        )
                }
                Spacer()
                if canEditDoodle {
                    Button {
                        if isEditingNote { commitNote() }
                        if reduceMotion {
                            isDoodling.toggle()
                        } else {
                            withAnimation(.easeInOut(duration: 0.18)) { isDoodling.toggle() }
                        }
                    } label: {
                        HStack(spacing: 5) {
                            GrugIcon(isDoodling ? .chevronUp : .pen, size: 15)
                            Text(isDoodling ? "收起画布" : (hasDoodle ? "继续涂鸦" : "补一笔"))
                                .font(TypeStyle.label)
                        }
                        .foregroundStyle(isDoodling ? palette.seal : palette.soft)
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(isDoodling ? "收起涂鸦画布" : "打开涂鸦画布")
                }
            }

            if isDoodling && canEditDoodle {
                DoodlePad(
                    initialDrawing: doodleDrawing,
                    revision: doodleRevision,
                    style: .embedded,
                    canvasHeight: 230,
                    isEditable: true,
                    showsToolsByDefault: true,
                    ensureRecord: { ensureRecord() },
                    onSave: { record, drawing in
                        doodleDrawing = drawing
                        WisdomRepository(context: modelContext).setDoodle(drawing, on: record)
                        let todayDayNumber = DailyWisdom(calendar: .autoupdatingCurrent).dayNumber(of: Date())
                        if record.dayNumber == todayDayNumber {
                            WidgetDoodleCache.sync(drawing: drawing, dayNumber: record.dayNumber)
                        }
                    },
                    onCollapse: {
                        if reduceMotion {
                            isDoodling = false
                        } else {
                            withAnimation(.easeInOut(duration: 0.18)) { isDoodling = false }
                        }
                        NotificationCenter.default.post(name: .shelfNeedsReload, object: nil)
                    }
                )
            } else if hasDoodle {
                DoodlePreview(drawing: doodleDrawing, tintColor: palette.ink, padding: 12)
                    .frame(height: 196)
                    .background(
                        SketchFrame(wobble: 2.2, seed: 1.5)
                            .fill(palette.card.opacity(0.80))
                    )
                    .clipShape(SketchFrame(wobble: 2.2, seed: 1.5))
                    .overlay(
                        SketchBorder(
                            color: palette.ink.opacity(0.28),
                            lineWidth: 1.6,
                            wobble: 2.2,
                            seed: 1.5
                        )
                    )
                    .accessibilityLabel("这块石头上的涂鸦")
            } else {
                Text(canEditDoodle ? "这块石头上还没有笔迹。" : "这条是从「再翻一句」收进来的，等它轮到某一天时就能在当天画上笔迹。")
                    .font(TypeStyle.footnote)
                    .foregroundStyle(palette.soft)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(16)
                    .background(
                        SketchCardBackground(
                            fill: palette.card.opacity(0.68),
                            border: palette.ink.opacity(0.18),
                            lineWidth: 1.4,
                            seed: 6.9
                        )
                        .padding(3)
                    )
            }
        }
    }

    // MARK: - 动作

    /// 严格校验目标记录的 wisdomID，防止随手翻到的收藏项误覆盖其他日期的涂鸦。
    private func ensureRecord() -> WisdomRecord? {
        if let targetRecord { return targetRecord }
        let repo = WisdomRepository(context: modelContext)
        if let dayNumber = route.dayNumber, let existing = repo.record(forDay: dayNumber), existing.wisdomID == route.wisdomID {
            targetRecord = existing
            return existing
        }
        if let date = route.displayDate,
           repo.daily.wisdom(on: date).id == route.wisdomID {
            let record = repo.openPast(date: date)
            targetRecord = record
            return record
        }
        return nil
    }

    private func load() {
        guard !loaded else { return }
        loaded = true

        let repo = WisdomRepository(context: modelContext)
        let targetID = route.wisdomID

        if let dayNum = route.dayNumber {
            targetRecord = repo.record(forDay: dayNum)
        } else {
            var recordDescriptor = FetchDescriptor<WisdomRecord>(
                predicate: #Predicate { $0.wisdomID == targetID },
                sortBy: [SortDescriptor(\WisdomRecord.lastSeenAt, order: .reverse)]
            )
            recordDescriptor.fetchLimit = 1
            targetRecord = (try? modelContext.fetch(recordDescriptor))?.first
        }

        let shelfItem = repo.shelfItem(for: targetID)
        isFavorite = shelfItem != nil

        if let record = targetRecord, !record.noteText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            noteText = record.noteText
        } else if let shelfItem, !shelfItem.caption.isEmpty {
            noteText = shelfItem.caption
        } else {
            noteText = targetRecord?.noteText ?? ""
        }

        doodleDrawing = targetRecord?.drawing ?? PKDrawing()
        doodleRevision += 1
    }

    private func beginEditingNote() {
        isDoodling = false
        if reduceMotion {
            isEditingNote = true
        } else {
            withAnimation(.easeInOut(duration: 0.15)) { isEditingNote = true }
        }
        noteFocused = true
    }

    private func toggleFavorite() {
        let repo = WisdomRepository(context: modelContext)
        if isFavorite {
            repo.removeFromShelf(wisdomID: route.wisdomID)
            isFavorite = false
            flash("已从石匣移出")
        } else {
            repo.addToShelf(
                wisdomID: route.wisdomID,
                caption: trimmedNote,
                savedOnDay: route.displayDate ?? targetRecord?.day
            )
            isFavorite = true
            flash("已收进石匣")
        }
        NotificationCenter.default.post(name: .shelfNeedsReload, object: nil)
        if preferences.hapticsEnabled {
            UIImpactFeedbackGenerator(style: .soft).impactOccurred()
        }
    }

    private func commitNote(silently: Bool = false) {
        let trimmed = trimmedNote
        noteText = trimmed
        let repo = WisdomRepository(context: modelContext)

        if let target = targetRecord {
            repo.setNote(trimmed, on: target)
        } else if repo.isOnShelf(wisdomID: route.wisdomID) {
            repo.setShelfCaption(trimmed, forWisdomID: route.wisdomID)
        } else if !trimmed.isEmpty {
            repo.addToShelf(wisdomID: route.wisdomID, caption: trimmed, savedOnDay: route.displayDate)
            isFavorite = true
        }

        NotificationCenter.default.post(name: .shelfNeedsReload, object: nil)
        if reduceMotion {
            isEditingNote = false
        } else {
            withAnimation(.easeInOut(duration: 0.15)) { isEditingNote = false }
        }
        noteFocused = false
        if !silently {
            flash("随感存下了")
        }
    }

    private func flash(_ text: String) {
        hintTask?.cancel()
        if reduceMotion {
            savedHint = text
        } else {
            withAnimation(.easeInOut(duration: 0.15)) { savedHint = text }
        }
        hintTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(1.6))
            guard !Task.isCancelled else { return }
            if reduceMotion {
                if savedHint == text { savedHint = nil }
            } else {
                withAnimation(.easeOut(duration: 0.2)) {
                    if savedHint == text { savedHint = nil }
                }
            }
        }
    }
}

#Preview {
    NavigationStack {
        StoneDetailView(route: StoneDetailRoute(wisdomID: 0, dayNumber: nil, displayDate: Date()))
    }
    .environment(PreferencesStore(defaults: UserDefaults(suiteName: "preview") ?? .standard))
    .modelContainer(XiaoShiJiModelContainer.preview)
}
