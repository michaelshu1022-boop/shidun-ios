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
import PencilKit

@Observable
@MainActor
final class TodayModel {
    var preview: PreviewStone?
    var savedWisdomIDs: Set<Int> = []
    var readDays: Int = 0
    var readVisits: Int = 0
    var mood: AliyiMood = .calm
    var errorText: String?

    func refresh(using context: ModelContext) {
        let repo = WisdomRepository(context: context)
        let stats = repo.readingStats()
        readDays = stats.days
        readVisits = stats.visits
        savedWisdomIDs = Self.shelfIDs(in: context)
    }

    static func shelfIDs(in context: ModelContext) -> Set<Int> {
        let descriptor = FetchDescriptor<StoneShelfItem>()
        let items = (try? context.fetch(descriptor)) ?? []
        return Set(items.map { $0.wisdomID })
    }
}

@MainActor
struct TodayScreen: View {

    @Environment(\.modelContext) private var modelContext
    @Environment(PreferencesStore.self) private var preferences
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var model = TodayModel()
    @State private var daily = DailyWisdom(calendar: .autoupdatingCurrent)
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
    @State private var showShareSheet = false
    @State private var showReminderSheet = false

    // 每日提醒（离线本地通知）
    @State private var reminderScheduler = ReminderScheduler()

    // 涂鸦
    @State private var isDoodling = false

    /// 今天这张卡有没有画过（「已涂鸦」小标记用；strokeCount 不会从磁盘读二进制）。
    private var hasDoodle: Bool { (todayRecord?.strokeCount ?? 0) > 0 }

    private var palette: SurfacePalette { SurfacePalette(colorScheme: colorScheme) }

    private var isPreviewing: Bool { model.preview != nil }

    private var fallbackTodayWisdom: Wisdom { daily.today() }

    /// 当前展示的语录 ID（预览优先，否则今日记录，加载前用纯值兜底，避免在 body 里分配临时 @Model）。
    private var activeWisdomID: Int {
        if let preview = model.preview { return preview.wisdomID }
        if let todayRecord { return todayRecord.wisdomID }
        return fallbackTodayWisdom.id
    }

    private var activeWisdom: Wisdom {
        WisdomLibrary.wisdom(id: activeWisdomID) ?? fallbackTodayWisdom
    }

    private var activeDate: Date {
        if let preview = model.preview { return preview.day }
        if let todayRecord { return todayRecord.day }
        return Date()
    }

    /// 稳定的卡片文本标识，避免在默认今日状态下每次重绘生成新 UUID 引起闪烁与焦点丢失。
    private var activeStatementIdentity: String {
        if let preview = model.preview {
            return "preview-\(preview.id.uuidString)"
        }
        return "today-\(todayRecord?.dayNumber ?? daily.dayNumber(of: Date()))-\(activeWisdomID)"
    }

    /// 当前这张卡是否已在石匣里（以石匣集合 + 记录状态保持一致）。
    private var isFavoriteOnActive: Bool {
        if model.preview != nil {
            return model.savedWisdomIDs.contains(activeWisdomID)
        }
        return (todayRecord?.isFavorite ?? false) || model.savedWisdomIDs.contains(activeWisdomID)
    }

    var body: some View {
        ZStack {
            PaperBackground(colorScheme: colorScheme)

            ScrollView {
                VStack(spacing: Metrics.sectionGap) {
                    header
                    if let errorText = model.errorText {
                        errorBanner(errorText)
                    }
                    if isPreviewing { previewBanner }
                    stoneCard
                    if !isPreviewing {
                        if isDoodling { doodlePad }
                        noteSection
                    }
                    footrow
                }
                .padding(.horizontal, Metrics.pagePadding)
                .padding(.top, 16)
                .padding(.bottom, 32)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("完成") { commitNote() }
                    .font(TypeStyle.label)
                    .foregroundStyle(palette.seal)
            }
        }
        .task(priority: .userInitiated) {
            refreshTodayIfNeeded()
        }
        .onDisappear {
            bubbleTask?.cancel()
            bubbleTask = nil
        }
        .onChange(of: scenePhase) { _, newPhase in
            if newPhase == .active {
                refreshTodayIfNeeded()
                refreshReminderSchedule()
            }
        }
        .onChange(of: todayRecord?.noteText) { _, newValue in
            if !isEditingNote { noteDraft = newValue ?? "" }
        }
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in
            refreshTodayIfNeeded()
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) { _ in
            refreshTodayIfNeeded()
        }
        .onReceive(NotificationCenter.default.publisher(for: .pastDayChosen)) { note in
            guard let date = note.object as? Date else { return }
            showPast(date: date)
        }
        .onReceive(NotificationCenter.default.publisher(for: .shelfNeedsReload)) { _ in
            model.refresh(using: modelContext)
            if let todayRecord {
                if !isEditingNote {
                    noteDraft = todayRecord.noteText
                }
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .jumpToToday)) { _ in
            goBackToToday()
            refreshTodayIfNeeded()
        }
        .sheet(isPresented: $showPastSheet) {
            PastDaysSheet()
                .environment(preferences)
        }
        .sheet(isPresented: $showShareSheet) {
            ShareCardSheet(content: shareContent) {
                showShareSheet = false
            }
        }
        .sheet(isPresented: $showReminderSheet) {
            ReminderSettingsSheet {
                showReminderSheet = false
            }
            .environment(preferences)
        }
    }

    /// 每日提醒：每次回到前台就按现在的设置重排一遍，
    /// 所以跨天、改时间、刚刚给了权限，都能自己跟上。
    private func refreshReminderSchedule() {
        let enabled = preferences.reminderEnabled
        let minutes = preferences.reminderMinutes
        Task { @MainActor in
            await reminderScheduler.reschedule(enabled: enabled, minutes: minutes)
        }
    }

    /// 今天这张分享卡片的内容：这一句、分类、日期，以及已涂的鸦和写的随感。
    private var shareContent: ShareCardContent {
        ShareCardContent(
            wisdomText: activeWisdom.text,
            themeTitle: activeWisdom.theme.title,
            dateLine: Self.shareDateFormatter.string(from: model.dayDate),
            noteText: (todayRecord?.noteText ?? "").trimmingCharacters(in: .whitespacesAndNewlines),
            drawing: todayRecord?.drawing ?? PKDrawing()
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

    // MARK: - 头部

    private var header: some View {
        VStack(spacing: Metrics.itemGap) {
            // 气泡参与正常垂直布局，避免在窄屏或大字号下被 ScrollView 顶部裁切。
            ZStack {
                if let bubble {
                    Text(bubble)
                        .font(TypeStyle.footnote.weight(.medium))
                        .foregroundStyle(palette.ink)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(
                            SketchCardBackground(
                                fill: palette.card,
                                border: palette.ink.opacity(0.35),
                                lineWidth: 1.6,
                                seed: 1.7
                            )
                        )
                        .padding(4)
                        .transition(
                            reduceMotion
                                ? .opacity
                                : .scale(scale: 0.9, anchor: .bottom).combined(with: .opacity)
                        )
                        .accessibilityLabel("阿砾说：\(bubble)")
                }
            }
            .frame(minHeight: 34)

            Button {
                pokeAliyi()
            } label: {
                Aliyi(
                    size: 92,
                    mood: model.mood,
                    lineColor: palette.ink,
                    bodyColor: Palette.stone.opacity(colorScheme == .dark ? 0.30 : 0.22),
                    blinkTrigger: nudge
                )
                .padding(.vertical, 4)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("阿砾，\(model.mood.spokenName)")
            .accessibilityHint("轻点阿砾，听它说一句")
            .sensoryFeedback(.impact(flexibility: .soft), trigger: nudge) { _, _ in
                preferences.hapticsEnabled
            }

            Text(DateLabels.dayWithWeekday(activeDate))
                .font(TypeStyle.footnote)
                .foregroundStyle(palette.soft)
                .monospacedDigit()
        }
    }

    private func pokeAliyi() {
        nudge += 1
        let line = AliyiVoice.nextLine(after: bubble)
        if reduceMotion {
            bubble = line
        } else {
            withAnimation(.spring(duration: 0.28, bounce: 0.35)) { bubble = line }
        }
        if !isPreviewing { model.mood = .giggle }
        AccessibilityNotification.Announcement("阿砾说：\(line)").post()
        bubbleTask?.cancel()
        bubbleTask = Task { @MainActor in
            guard !Task.isCancelled else { return }
            try? await Task.sleep(for: .seconds(3.2))
            guard !Task.isCancelled else { return }
            if reduceMotion {
                bubble = nil
            } else {
                withAnimation(.easeOut(duration: 0.2)) { bubble = nil }
            }
            if !isPreviewing { model.mood = .calm }
        }
    }

    // MARK: - 提示与预览横幅

    private func errorBanner(_ message: String) -> some View {
        HStack(spacing: 8) {
            Text(message)
                .font(TypeStyle.footnote)
                .foregroundStyle(palette.ink)
            Spacer()
            Button("知道了") { model.errorText = nil }
                .font(TypeStyle.label)
                .foregroundStyle(palette.seal)
                .frame(minWidth: 44, minHeight: 36)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(palette.seal.opacity(0.10))
        )
    }

    private var previewBanner: some View {
        HStack(spacing: 8) {
            Text(model.preview?.bannerText ?? "")
                .font(TypeStyle.label)
                .foregroundStyle(palette.seal)
            Spacer()
            Button("回到今天") { goBackToToday() }
                .font(TypeStyle.label)
                .foregroundStyle(palette.soft)
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 2)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(palette.seal.opacity(0.08))
        )
    }

    // MARK: - 石头卡片

    private var stoneCard: some View {
        VStack(alignment: .leading, spacing: 20) {
            Text(activeWisdom.text)
                .font(statementFont)
                .foregroundStyle(palette.ink)
                .lineSpacing(8)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityAddTraits(.isHeader)
                .id(activeStatementIdentity)

            // 语录下面随手划一道，像用铅笔勾了一下重点
            SketchUnderline(seed: 0.9)
                .stroke(palette.ink.opacity(0.22), style: StrokeStyle(lineWidth: 2.0, lineCap: .round))
                .frame(height: 6)
                .padding(.trailing, 70)

            Text(model.preview?.footnote ?? "今天的这一块，只属于今天。")
                .font(TypeStyle.footnote)
                .foregroundStyle(palette.soft)

            SketchUnderline(seed: 4.3)
                .stroke(palette.ink.opacity(0.20), style: StrokeStyle(lineWidth: 1.8, lineCap: .round))
                .frame(height: 6)

            HStack(spacing: Metrics.itemGap) {
                ThemeChip(title: activeWisdom.theme.title, palette: palette)
                if hasDoodle {
                    Text("已涂鸦")
                        .font(TypeStyle.label)
                        .foregroundStyle(palette.seal)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(
                            SketchFrame(wobble: 1.4, seed: 2.9)
                                .stroke(palette.seal.opacity(0.45), style: StrokeStyle(lineWidth: 1.3, lineCap: .round))
                        )
                        .accessibilityLabel("这一块已经涂鸦")
                }
                Spacer()
                if !isPreviewing {
                    Button {
                        if isDoodling && isEditingNote { commitNote() }
                        withAnimation(.easeInOut(duration: 0.18)) { isDoodling.toggle() }
                    } label: {
                        Label(isDoodling ? "收起涂鸦" : (hasDoodle ? "继续涂鸦" : "随手涂鸦"),
                              systemImage: isDoodling ? "chevron.up.circle" : "scribble.variable")
                            .font(TypeStyle.label)
                            .foregroundStyle(isDoodling ? palette.seal : palette.soft)
                            .frame(minHeight: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(isDoodling ? "收起涂鸦画布" : "打开涂鸦画布")
                }
                favoriteButton
                shareButton
                reminderButton
            }
        }
        .padding(Metrics.cardPadding)
        .background(
            SketchCardBackground(
                fill: palette.card,
                border: palette.ink.opacity(0.28),
                lineWidth: 2.0,
                seed: 0.4
            )
            .padding(6)
        )
        .overlay(alignment: .topLeading) {
            // 石头顶上那一小撮「手画的角」，像随手给石头圈了个记号
            SketchUnderline(seed: 2.1)
                .stroke(palette.seal.opacity(0.55), style: StrokeStyle(lineWidth: 2.2, lineCap: .round))
                .frame(width: 46, height: 7)
                .offset(x: 22, y: 9)
                .accessibilityHidden(true)
        }
    }

    private var statementFont: Font {
        activeWisdom.text.count <= 22 ? TypeStyle.statement : TypeStyle.statementCompact
    }

    private var reminderButton: some View {
        Button {
            showReminderSheet = true
        } label: {
            Image(systemName: preferences.reminderEnabled ? "bell.fill" : "bell")
                .font(TypeStyle.label)
                .foregroundStyle(preferences.reminderEnabled ? palette.seal : palette.soft)
                .padding(.horizontal, 10)
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(preferences.reminderEnabled ? "每日提醒已开，轻点可改时间" : "设置每日提醒")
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
        .accessibilityLabel("把今天这一句做成分享卡片")
    }

    private var favoriteButton: some View {
        Button {
            toggleFavoriteOnActive()
        } label: {
            Label(
                isFavoriteOnActive ? "已收进石匣" : "收进石匣",
                systemImage: isFavoriteOnActive ? "seal.fill" : "seal"
            )
            .font(TypeStyle.label)
            .foregroundStyle(isFavoriteOnActive ? palette.seal : palette.soft)
            .padding(.horizontal, 8)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(isFavoriteOnActive ? "已收进石匣，轻点取消" : "收进石匣")
    }

    private func toggleFavoriteOnActive() {
        let repo = WisdomRepository(context: modelContext, daily: daily)
        if let preview = model.preview {
            let id = preview.wisdomID
            if model.savedWisdomIDs.contains(id) {
                repo.removeFromShelf(wisdomID: id)
            } else {
                let caption = preview.dayNumber.flatMap { repo.record(forDay: $0)?.noteText } ?? ""
                repo.addToShelf(wisdomID: id, caption: caption, savedOnDay: preview.day)
            }
        } else if let todayRecord {
            if reduceMotion {
                repo.toggleFavorite(record: todayRecord)
            } else {
                withAnimation(.snappy(duration: 0.2)) { repo.toggleFavorite(record: todayRecord) }
            }
        }
        model.refresh(using: modelContext)
        NotificationCenter.default.post(name: .shelfNeedsReload, object: nil)
        if preferences.hapticsEnabled {
            UIImpactFeedbackGenerator(style: .soft).impactOccurred()
        }
    }

    // MARK: - 随手涂鸦

    /// 画布只在要画的时候才出现：卡片上一个入口，点开下面多出一张纸。
    private var doodlePad: some View {
        DoodlePad(
            initialDrawing: todayRecord?.drawing ?? PKDrawing(),
            ensureRecord: {
                if let todayRecord { return todayRecord }
                let repo = WisdomRepository(context: modelContext, daily: daily)
                let record = repo.openToday()
                todayRecord = record
                return record
            },
            onSave: { record, drawing in
                WisdomRepository(context: modelContext, daily: daily).setDoodle(drawing, on: record)
            },
            onCollapse: {
                withAnimation(.easeInOut(duration: 0.18)) { isDoodling = false }
            }
        )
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
                        .foregroundStyle(palette.seal)
                        .frame(minWidth: 44, minHeight: 44, alignment: .trailing)
                        .contentShape(Rectangle())
                } else {
                    Button(displayNote.isEmpty ? "写一句" : "改一改") { beginEditingNote() }
                        .font(TypeStyle.label)
                        .foregroundStyle(palette.soft)
                        .frame(minWidth: 44, minHeight: 44, alignment: .trailing)
                        .contentShape(Rectangle())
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
                        SketchCardBackground(
                            fill: palette.card,
                            border: palette.ink.opacity(0.30),
                            lineWidth: 1.6,
                            seed: 3.3
                        )
                        .padding(3)
                    )
                Button { beginEditingNote() } label: {
                    Text(displayNote.isEmpty ? "今天想给自己的这句话留点什么？" : displayNote)
                        .font(TypeStyle.body)
                        .foregroundStyle(displayNote.isEmpty ? palette.soft : palette.ink)
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                        .padding(14)
                        .background(
                            SketchCardBackground(
                                fill: palette.card,
                                border: palette.ink.opacity(0.22),
                                lineWidth: 1.5,
                                seed: 5.1
                            )
                            .padding(3)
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
        if reduceMotion {
            isEditingNote = true
        } else {
            withAnimation(.easeInOut(duration: 0.15)) { isEditingNote = true }
        }
        noteFocused = true
    }

    private func commitNote() {
        guard let todayRecord else {
            isEditingNote = false
            noteFocused = false
            return
        }
        let trimmed = noteDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        WisdomRepository(context: modelContext, daily: daily).setNote(trimmed, on: todayRecord)
        NotificationCenter.default.post(name: .shelfNeedsReload, object: nil)
        if reduceMotion {
            isEditingNote = false
        } else {
            withAnimation(.easeInOut(duration: 0.15)) { isEditingNote = false }
        }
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
                        .frame(maxWidth: .infinity, minHeight: 44)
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
                    if isEditingNote { commitNote() }
                    showPastSheet = true
                } label: {
                    Label("回看往日", systemImage: "clock.arrow.circlepath")
                        .font(TypeStyle.label)
                        .foregroundStyle(palette.ink)
                        .frame(maxWidth: .infinity, minHeight: 44)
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

    /// 首次打开或跨午夜切回前台时刷新今日卡片，只在真正新打开或跨天时记一次阅读流水。
    private func refreshTodayIfNeeded() {
        let now = Date()
        let currentDayNumber = daily.dayNumber(of: now)
        guard todayRecord?.dayNumber != currentDayNumber else {
            model.refresh(using: modelContext)
            return
        }

        if isEditingNote { commitNote() }
        let repository = WisdomRepository(context: modelContext, daily: daily)
        let record = repository.openToday(now: now)
        todayRecord = record
        isDoodling = false
        noteDraft = record.noteText
        model.preview = nil
        model.mood = .calm
        repository.logReading(record: record, startedAt: now)
        model.refresh(using: modelContext)
        NotificationCenter.default.post(name: .shelfNeedsReload, object: nil)
    }

    /// 「再翻一句」：随机看另一条作为临时预览，不动今天的副本。
    private func flipOne() {
        if isEditingNote { commitNote() }
        let currentID = activeWisdomID
        let todayID = todayRecord?.wisdomID ?? daily.today().id
        let pool = WisdomLibrary.all.filter { $0.id != currentID && $0.id != todayID }
        guard let pick = pool.randomElement() else { return }
        let update = {
            model.preview = PreviewStone(
                wisdomID: pick.id,
                day: Date(),
                dayNumber: nil,
                kind: .flipped,
                footnote: "随手翻到的另一块，不是今天的那一块。"
            )
            model.mood = .thinking
        }
        if reduceMotion {
            update()
        } else {
            withAnimation(.easeInOut(duration: 0.18)) { update() }
        }
    }

    /// 从「回看往日」里选了一天：读它（没有记录就现场落一份），作为临时预览。
    private func showPast(date: Date) {
        if isEditingNote { commitNote() }
        let repo = WisdomRepository(context: modelContext, daily: daily)
        let record = repo.openPast(date: date)
        repo.logReading(record: record)
        if !repo.save() {
            model.errorText = "没记下这一天，稍后再试。"
        } else {
            model.errorText = nil
        }
        model.refresh(using: modelContext)
        NotificationCenter.default.post(name: .shelfNeedsReload, object: nil)
        let update = {
            model.preview = PreviewStone(
                wisdomID: record.wisdomID,
                day: record.day,
                dayNumber: record.dayNumber,
                kind: .past,
                footnote: "这一天，原来是这样的一句话。"
            )
            model.mood = .calm
        }
        if reduceMotion {
            update()
        } else {
            withAnimation(.easeInOut(duration: 0.18)) { update() }
        }
    }

    private func goBackToToday() {
        let update = {
            model.preview = nil
            model.mood = .calm
        }
        if reduceMotion {
            update()
        } else {
            withAnimation(.easeInOut(duration: 0.18)) { update() }
        }
        model.refresh(using: modelContext)
    }
}

// MARK: - 临时预览的那块石头

struct PreviewStone: Identifiable, Sendable {
    enum Kind: Sendable {
        case flipped
        case past
    }

    let id = UUID()
    let wisdomID: Int
    let day: Date
    let dayNumber: Int?
    let kind: Kind
    let footnote: String

    var bannerText: String {
        switch kind {
        case .flipped: return "随手一翻"
        case .past: return "往日 · \(DateLabels.day(day))"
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
            .accessibilityLabel("分类：\(title)")
    }
}

// MARK: - 回看往日

/// 最近 30 天里挑一天打开。只列「今天及之前」，不提前看未来。
@MainActor
struct PastDaysSheet: View {

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Environment(\.colorScheme) private var colorScheme

    @State private var recordsByDayNumber: [Int: WisdomRecord] = [:]
    @State private var savedWisdomIDs: Set<Int> = []
    @State private var daily = DailyWisdom(calendar: .autoupdatingCurrent)

    private var palette: SurfacePalette { SurfacePalette(colorScheme: colorScheme) }

    private var days: [(day: Date, dayNumber: Int, record: WisdomRecord?)] {
        let calendar = daily.calendar
        let today = calendar.startOfDay(for: Date())
        return (1...30).compactMap { offset in
            guard let date = calendar.date(byAdding: .day, value: -offset, to: today) else { return nil }
            let dayNum = daily.dayNumber(of: date)
            return (date, dayNum, recordsByDayNumber[dayNum])
        }
    }

    var body: some View {
        NavigationStack {
            ZStack {
                PaperBackground(colorScheme: colorScheme)
                ScrollView {
                    LazyVStack(spacing: 10) {
                        ForEach(days, id: \.dayNumber) { item in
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
                        .foregroundStyle(palette.seal)
                }
            }
        }
        .task { loadRecords() }
    }

    private func pastRow(_ date: Date, record: WisdomRecord?) -> some View {
        let wisdom = record?.wisdom ?? daily.wisdom(on: date)
        let isFavorited = (record?.isFavorite == true) || savedWisdomIDs.contains(wisdom.id)
        let statusLabel = [
            record != nil ? "已读" : nil,
            isFavorited ? "已收进石匣" : nil
        ].compactMap { $0 }.joined(separator: "，")

        return Button {
            NotificationCenter.default.post(name: .pastDayChosen, object: date)
            dismiss()
        } label: {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(DateLabels.day(date))
                        .font(TypeStyle.label)
                        .foregroundStyle(palette.soft)
                        .monospacedDigit()
                    Spacer()
                    if record != nil {
                        Image(systemName: "eye")
                            .font(.caption2)
                            .foregroundStyle(palette.soft)
                            .accessibilityHidden(true)
                    }
                    if isFavorited {
                        Image(systemName: "seal.fill")
                            .font(.caption2)
                            .foregroundStyle(palette.seal)
                            .accessibilityHidden(true)
                    }
                }
                Text(wisdom.text)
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
        .accessibilityElement(children: .combine)
        .accessibilityLabel(
            statusLabel.isEmpty
                ? "\(DateLabels.day(date))，\(wisdom.text)"
                : "\(DateLabels.day(date))，\(statusLabel)，\(wisdom.text)"
        )
    }

    private func loadRecords() {
        let calendar = daily.calendar
        let cutoff = calendar.date(byAdding: .day, value: -31, to: calendar.startOfDay(for: Date())) ?? Date()
        let descriptor = FetchDescriptor<WisdomRecord>(
            predicate: #Predicate { $0.day >= cutoff }
        )
        let fetched = (try? modelContext.fetch(descriptor)) ?? []
        recordsByDayNumber = Dictionary(uniqueKeysWithValues: fetched.map { ($0.dayNumber, $0) })
        savedWisdomIDs = TodayModel.shelfIDs(in: modelContext)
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
