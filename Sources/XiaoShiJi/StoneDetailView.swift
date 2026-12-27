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

    // 涂鸦：画布上的内容以数据形式带着，用来判断「涂过没有」和只读预览。
    @State private var isDoodling = false
    @State private var doodleDrawing = PKDrawing()
    @State private var showShareSheet = false

    private var palette: SurfacePalette { SurfacePalette(colorScheme: colorScheme) }
    private var wisdom: Wisdom? { WisdomLibrary.wisdom(id: route.wisdomID) }
    private var trimmedNote: String {
        noteText.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        ZStack {
            PaperBackground(colorScheme: colorScheme)
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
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
                Label(
                    isFavorite ? "已收进石匣" : "收进石匣",
                    systemImage: isFavorite ? "seal.fill" : "seal"
                )
                .font(TypeStyle.label)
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
            showShareSheet = true
        } label: {
            Label("分享卡片", systemImage: "square.and.arrow.up")
                .font(TypeStyle.label)
                .foregroundStyle(palette.seal)
                .padding(.horizontal, 10)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("把这块石头做成分享卡片")
    }

    /// 这张分享卡片要印的内容：语录、分类、日期，加上已画的涂鸦和写好的随感。
    private var shareContent: ShareCardContent {
        ShareCardContent(
            wisdomText: wisdom?.text ?? "",
            themeTitle: wisdom?.theme.title ?? "",
            dateLine: Self.shareDateFormatter.string(from: route.displayDate ?? Date()),
            noteText: trimmedNote,
            drawing: doodleDrawing
        )
    }

    /// 卡片上的日期：二〇二六年十二月二十六日。
    private static let shareDateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_Hans_CN")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.dateFormat = "yyyy年M月d日"
        return formatter
    }()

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
                fill: palette.card,
                border: palette.ink.opacity(0.26),
                lineWidth: 1.9,
                seed: 0.8
            )
            .padding(6)
        )
        .overlay(alignment: .topLeading) {
            SketchUnderline(seed: 3.6)
                .stroke(palette.seal.opacity(0.5), style: StrokeStyle(lineWidth: 2.0, lineCap: .round))
                .frame(width: 42, height: 6)
                .offset(x: 20, y: 8)
                .accessibilityHidden(true)
        }
    }

    // MARK: - 涂鸦

    private var hasDoodle: Bool { !doodleDrawing.strokes.isEmpty }

    /// 往期这一块石头上的涂鸦：平时只看，点开可以接着画。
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
                        .background(Capsule().fill(Palette.seal.opacity(0.12)))
                }
                Spacer()
                Button {
                    withAnimation(.easeInOut(duration: 0.18)) { isDoodling.toggle() }
                } label: {
                    Label(isDoodling ? "收起画布" : (hasDoodle ? "继续涂鸦" : "补一笔"),
                          systemImage: isDoodling ? "chevron.up.circle" : "scribble.variable")
                        .font(TypeStyle.label)
                        .foregroundStyle(isDoodling ? Palette.seal : palette.soft)
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(isDoodling ? "收起涂鸦画布" : "打开涂鸦画布")
            }

            if isDoodling {
                DoodlePad(
                    initialDrawing: doodleDrawing,
                    ensureRecord: { ensureRecord() },
                    onSave: { record, drawing in
                        doodleDrawing = drawing
                        WisdomRepository(context: modelContext).setDoodle(drawing, on: record)
                    },
                    onCollapse: {
                        withAnimation(.easeInOut(duration: 0.18)) { isDoodling = false }
                        NotificationCenter.default.post(name: .shelfNeedsReload, object: nil)
                    }
                )
            } else if hasDoodle {
                DoodlePreview(drawing: doodleDrawing, colorScheme: colorScheme)
                .frame(height: 180)
                .background(
                    SketchFrame(wobble: 2.4, seed: 1.5)
                        .fill(palette.card.opacity(0.85))
                )
                .clipShape(SketchFrame(wobble: 2.4, seed: 1.5))
                .overlay(
                    SketchBorder(
                        color: palette.ink.opacity(0.30),
                        lineWidth: 1.7,
                        wobble: 2.4,
                        seed: 1.5
                    )
                )
                .accessibilityLabel("这块石头上的涂鸦")
            } else {
                Text("这块石头上还没有笔迹。")
                    .font(TypeStyle.footnote)
                    .foregroundStyle(palette.soft)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(16)
                    .background(
                        SketchCardBackground(
                            fill: palette.card,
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

    /// 涂鸦要落在一条 WisdomRecord 上；从石匣进来还没记录时，现建一条对应日期的。
    private func ensureRecord() -> WisdomRecord? {
        if let targetRecord { return targetRecord }
        let repo = WisdomRepository(context: modelContext)
        let record: WisdomRecord
        if let dayNumber = route.dayNumber, let existing = repo.record(forDay: dayNumber) {
            record = existing
        } else if let date = route.displayDate {
            record = repo.openPast(date: date)
        } else {
            record = repo.openToday()
        }
        targetRecord = record
        return record
    }

    private func load() {
        guard !loaded else { return }
        loaded = true

        let repo = WisdomRepository(context: modelContext)
        let targetID = route.wisdomID

        // 若从历史具体某一天进入，严格按 dayNumber 取那一天，避免跨轮回串改其他日子的随感。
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

        // 把这条记录上已有的涂鸦读回画布（没有就是空）。
        doodleDrawing = targetRecord?.drawing ?? PKDrawing()
    }

    private func beginEditingNote() {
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
            // 既没有历史记录也已移出石匣时，写随感自动收进石匣以保证用户输入不丢失。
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
