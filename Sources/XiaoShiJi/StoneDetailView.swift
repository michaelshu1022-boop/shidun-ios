//
//  StoneDetailView.swift
//
//  一块石头的详情：从石匣或历史时间线点进来都到这里。
//  传入纯值路由 StoneDetailRoute（不持有活的 SwiftData @Model），
//  因此取消收藏删除 StoneShelfItem 时绝不会触发 SwiftData 失效对象崩溃。
//  全量路由至 GrugFont、9 套 SurfacePalette、长按语录交互与 GrugLottieView(.sparkle)。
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
    @FocusState private var noteFocused: Bool

    // 涂鸦
    @State private var isDoodling = false
    @State private var doodleDrawing = PKDrawing()
    @State private var doodleRevision = 0
    @State private var showShareSheet = false

    // 语音朗读 + 浮层轻提示 + 星芒动效
    @State private var speaker = GrugQuoteSpeaker()
    @State private var toastMessage: String?
    @State private var toastIcon: GrugIconKind = .check
    @State private var toastIsError = false
    @State private var toastTask: Task<Void, Never>?

    @State private var favoriteSparkleTrigger = 0
    @State private var showFavoriteSparkle = false
    @State private var favoriteSparkleTask: Task<Void, Never>?

    @State private var doodleSparkleTrigger = 0
    @State private var showDoodleSparkle = false
    @State private var doodleSparkleTask: Task<Void, Never>?

    private var palette: SurfacePalette {
        SurfacePalette(surface: preferences.surface, colorScheme: colorScheme)
    }
    private var wisdom: Wisdom? { WisdomLibrary.wisdom(id: route.wisdomID) }
    private var quoteText: String { wisdom?.text ?? Wisdom.placeholder.text }
    private var trimmedNote: String {
        noteText.trimmingCharacters(in: .whitespacesAndNewlines)
    }
    private var isSpeakingCurrentQuote: Bool {
        speaker.isSpeaking && speaker.speakingText == quoteText.trimmingCharacters(in: .whitespacesAndNewlines)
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
        ZStack(alignment: .bottom) {
            PaperBackground(colorScheme: colorScheme, surface: preferences.surface)

            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    if let day = route.displayDate { dateLine(day) }
                    statement
                    if isSpeakingCurrentQuote {
                        speakingPill
                    }
                    metaRow
                    doodleBlock
                    SketchUnderline(seed: 2.7)
                        .stroke(palette.ink.opacity(0.20), style: StrokeStyle(lineWidth: 1.8, lineCap: .round))
                        .frame(height: 6)
                    noteBlock
                }
                .padding(.horizontal, Metrics.pagePadding)
                .padding(.top, 16)
                .padding(.bottom, 56)
            }
            .scrollDisabled(isDoodling)
            .scrollDismissesKeyboard(.interactively)

            if let toastMessage {
                GrugToastBanner(
                    message: toastMessage,
                    icon: toastIcon,
                    palette: palette,
                    isError: toastIsError
                )
                .padding(.horizontal, Metrics.pagePadding)
                .padding(.bottom, 22)
                .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
                .allowsHitTesting(false)
            }
        }
        .navigationTitle("这一块石头")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if isEditingNote {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("完成") { commitNote() }
                        .font(GrugFont.label)
                        .foregroundStyle(palette.seal)
                }
            }
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("完成") { commitNote() }
                    .font(GrugFont.label)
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
            toastTask?.cancel()
            toastTask = nil
            favoriteSparkleTask?.cancel()
            favoriteSparkleTask = nil
            doodleSparkleTask?.cancel()
            doodleSparkleTask = nil
            speaker.stop()
            if isEditingNote {
                commitNote(silently: true)
            }
            NotificationCenter.default.post(name: .shelfNeedsReload, object: nil)
        }
    }

    // MARK: - 内容

    private func dateLine(_ date: Date) -> some View {
        Text(DateLabels.dayWithWeekday(date))
            .grugText(.caption)
            .foregroundStyle(palette.soft)
    }

    private var statement: some View {
        let text = quoteText
        return VStack(alignment: .leading, spacing: 8) {
            Text(text)
                .grugStatement(for: text)
                .foregroundStyle(palette.ink)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)

            if let gloss = wisdom?.gloss, !gloss.isEmpty {
                Text(gloss)
                    .grugText(.body)
                    .foregroundStyle(palette.ink.opacity(0.68))
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            if let source = wisdom?.source, !source.isEmpty {
                Text(source)
                    .font(GrugFont.caption)
                    .foregroundStyle(palette.soft.opacity(0.88))
            }
        }
        .contentShape(Rectangle())
        .contextMenu {
                Button {
                    copyQuote(text)
                } label: {
                    Label("抄下来", systemImage: "doc.on.doc")
                }

                Button {
                    toggleSpeak(text)
                } label: {
                    Label(
                        isSpeakingCurrentQuote ? "停下来" : "念给我听",
                        systemImage: isSpeakingCurrentQuote ? "speaker.slash" : "speaker.wave.2"
                    )
                }

                Button {
                    toggleFavorite()
                } label: {
                    Label(
                        isFavorite ? "移出石匣" : "收进石匣",
                        systemImage: isFavorite ? "bookmark.slash" : "bookmark"
                    )
                }

                Button {
                    openShareSheet()
                } label: {
                    Label("做成分享卡片", systemImage: "square.and.arrow.up")
                }
            }
            .accessibilityAddTraits(.isHeader)
            .accessibilityHint("长按语录可抄下来、念给你听、收藏或做成分享卡片")
    }

    private var speakingPill: some View {
        Button {
            speaker.stop()
            showToast("先停下来了。", icon: .speaker)
        } label: {
            HStack(spacing: 6) {
                GrugIcon(.speaker, size: 14)
                    .foregroundStyle(palette.seal)
                Text("正在轻声念给你听 · 点一下停下")
                    .grugText(.label)
                    .foregroundStyle(palette.ink)
            }
            .padding(.horizontal, 12)
            .frame(minHeight: 38)
            .background(
                SketchCardBackground(
                    fill: palette.card.opacity(0.84),
                    border: palette.seal.opacity(0.55),
                    lineWidth: 1.4,
                    seed: 3.1
                )
                .padding(2)
            )
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.grugPress)
        .transition(.opacity)
        .accessibilityLabel("停止朗读")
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
                        .grugText(.label)
                }
                .foregroundStyle(isFavorite ? palette.seal : palette.soft)
                .padding(.horizontal, 8)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.grugPress)
            .overlay {
                if showFavoriteSparkle {
                    GrugLottieView(
                        .sparkle,
                        loopMode: .playOnce,
                        tintColor: palette.seal,
                        playTrigger: favoriteSparkleTrigger
                    )
                    .frame(width: 72, height: 72)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                }
            }
            .accessibilityLabel(isFavorite ? "已收进石匣，轻点取消" : "收进石匣")
        }
    }

    private var shareButton: some View {
        Button {
            openShareSheet()
        } label: {
            HStack(spacing: 5) {
                GrugIcon(.share, size: 15)
                Text("分享")
                    .grugText(.label)
            }
            .foregroundStyle(palette.seal)
            .padding(.horizontal, 8)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.grugPress)
        .accessibilityLabel("把这块石头做成分享卡片")
    }

    private var shareContent: ShareCardContent {
        ShareCardContent(
            wisdomText: quoteText,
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
                    .grugText(.sectionTitle)
                    .foregroundStyle(palette.ink)
                Spacer()
                if isEditingNote {
                    Button("完成") { commitNote() }
                        .font(GrugFont.label)
                        .foregroundStyle(palette.seal)
                        .frame(minWidth: 44, minHeight: 44, alignment: .trailing)
                        .contentShape(Rectangle())
                        .buttonStyle(.grugPress)
                } else {
                    Button(trimmedNote.isEmpty ? "写一句" : "改一改") {
                        beginEditingNote()
                    }
                    .font(GrugFont.label)
                    .foregroundStyle(palette.soft)
                    .frame(minWidth: 44, minHeight: 44, alignment: .trailing)
                    .contentShape(Rectangle())
                    .buttonStyle(.grugPress)
                }
            }

            if isEditingNote {
                TextField("想说什么，就写一句。", text: $noteText, axis: .vertical)
                    .lineLimit(2...8)
                    .font(GrugFont.note)
                    .foregroundStyle(palette.ink)
                    .focused($noteFocused)
                    .padding(14)
            } else {
                Button { beginEditingNote() } label: {
                    Text(trimmedNote.isEmpty ? "还没写，点这里记一句。" : trimmedNote)
                        .grugText(.note)
                        .foregroundStyle(trimmedNote.isEmpty ? palette.soft : palette.ink)
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                        .padding(14)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.grugPress)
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
                    .grugText(.sectionTitle)
                    .foregroundStyle(palette.ink)
                if hasDoodle {
                    Text("已涂鸦")
                        .grugText(.label)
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
                        if isDoodling {
                            finishDoodling()
                        } else {
                            if reduceMotion {
                                isDoodling = true
                            } else {
                                withAnimation(.easeInOut(duration: 0.18)) { isDoodling = true }
                            }
                        }
                    } label: {
                        HStack(spacing: 5) {
                            GrugIcon(isDoodling ? .check : .pen, size: 15)
                            Text(isDoodling ? "画好了" : (hasDoodle ? "继续涂鸦" : "补一笔"))
                                .grugText(.label)
                        }
                        .foregroundStyle(isDoodling ? palette.seal : palette.soft)
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.grugPress)
                    .accessibilityLabel(isDoodling ? "画好了，收起涂鸦画布" : "打开涂鸦画布")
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
                        finishDoodling()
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
                    .grugText(.caption)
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
        .overlay(alignment: .center) {
            if showDoodleSparkle {
                GrugLottieView(
                    .sparkle,
                    loopMode: .playOnce,
                    tintColor: palette.seal,
                    playTrigger: doodleSparkleTrigger
                )
                .frame(width: 108, height: 108)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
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

    private func openShareSheet() {
        if isEditingNote { commitNote() }
        isDoodling = false
        showShareSheet = true
    }

    private func copyQuote(_ text: String) {
        UIPasteboard.general.string = text
        if preferences.hapticsEnabled {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
        }
        showToast("已经抄下来了。", icon: .copy)
    }

    private func toggleSpeak(_ text: String) {
        let wasSpeakingThis = isSpeakingCurrentQuote
        speaker.toggle(text)
        if preferences.hapticsEnabled {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
        }
        if wasSpeakingThis {
            showToast("先停下来了。", icon: .speaker)
        }
    }

    private func finishDoodling() {
        if reduceMotion {
            isDoodling = false
        } else {
            withAnimation(.easeInOut(duration: 0.18)) { isDoodling = false }
        }
        NotificationCenter.default.post(name: .shelfNeedsReload, object: nil)
        if hasDoodle {
            triggerDoodleSparkle()
            if preferences.hapticsEnabled {
                UIImpactFeedbackGenerator(style: .soft).impactOccurred()
            }
            showToast("这一笔留在这块石头上了。", icon: .sparkle)
        }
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
            showToast("已从石匣移出。", icon: .seal)
        } else {
            repo.addToShelf(
                wisdomID: route.wisdomID,
                caption: trimmedNote,
                savedOnDay: route.displayDate ?? targetRecord?.day
            )
            isFavorite = true
            triggerFavoriteSparkle()
            showToast("已收进石匣。", icon: .sealFilled)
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
            showToast("随感存下了。", icon: .check)
        }
    }

    private func triggerFavoriteSparkle() {
        favoriteSparkleTask?.cancel()
        favoriteSparkleTrigger += 1
        showFavoriteSparkle = true
        let currentTrigger = favoriteSparkleTrigger
        favoriteSparkleTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(950))
            guard !Task.isCancelled, favoriteSparkleTrigger == currentTrigger else { return }
            showFavoriteSparkle = false
        }
    }

    private func triggerDoodleSparkle() {
        doodleSparkleTask?.cancel()
        doodleSparkleTrigger += 1
        showDoodleSparkle = true
        let currentTrigger = doodleSparkleTrigger
        doodleSparkleTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(950))
            guard !Task.isCancelled, doodleSparkleTrigger == currentTrigger else { return }
            showDoodleSparkle = false
        }
    }

    private func showToast(_ text: String, icon: GrugIconKind = .check, isError: Bool = false) {
        toastTask?.cancel()
        toastIcon = icon
        toastIsError = isError
        if reduceMotion {
            toastMessage = text
        } else {
            withAnimation(.easeInOut(duration: 0.18)) { toastMessage = text }
        }
        toastTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(2.0))
            guard !Task.isCancelled else { return }
            if reduceMotion {
                if toastMessage == text { toastMessage = nil }
            } else {
                withAnimation(.easeOut(duration: 0.2)) {
                    if toastMessage == text { toastMessage = nil }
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
