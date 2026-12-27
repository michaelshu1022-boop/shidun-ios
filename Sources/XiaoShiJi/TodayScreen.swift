//
//  TodayScreen.swift
//
//  「今日」——100% Grug 式全屏纯色单纸面主屏：
//   · 顶部极简手绘操作栏：Lottie 阿砾待机呼吸 + 手写日期 + 9 套纸色圆点条 / 每日提醒 / 收进石匣（星芒动效） / 分享；
//   · 上半屏直画插画舞台：与纸面融为一体，空画布循环 Lottie 铅笔引导，轻点就地开画且不与滚动抢手势，
//     点击「画好了」触发星芒并同步小组件涂鸦快照；
//   · 中下半屏无卡片语录：一纸一墨手写大字 + 长按语录交互（抄下来 / 念给我听 / 收进石匣 / 分享卡片 / 再翻一句）
//     + 手绘下划线 + 分类印记 + 「已涂鸦」手绘标 + 轻量「我的随感」；
//   · 底部 Grug 14 天横向历史缩略条 + 「日出再见」Lottie 槽位 + Grug 手绘竖椭圆分享入口。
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
    @State private var pastRecord: WisdomRecord?

    // 阿砾与语音朗读
    @State private var bubble: String?
    @State private var bubbleTask: Task<Void, Never>?
    @State private var nudge = 0
    @State private var aliyiBouncing = false
    @State private var aliyiBounceTask: Task<Void, Never>?
    @State private var speaker = GrugQuoteSpeaker()

    // 手绘轻提示与单次星芒动效
    @State private var toast: GrugToastState?
    @State private var toastTask: Task<Void, Never>?
    @State private var favoriteSparkleTrigger = 0
    @State private var showFavoriteSparkle = false
    @State private var favoriteSparkleTask: Task<Void, Never>?
    @State private var doodleSparkleTrigger = 0
    @State private var showDoodleSparkle = false
    @State private var doodleSparkleTask: Task<Void, Never>?

    // 9 套纸面换色圆点条
    @State private var showPalettePicker = false

    // 笔记
    @State private var noteDraft: String = ""
    @State private var isEditingNote = false
    @FocusState private var noteFocused: Bool

    // 回看 / 分享 / 提醒弹窗
    @State private var showPastSheet = false
    @State private var showShareSheet = false
    @State private var showReminderSheet = false
    @State private var reminderScheduler = ReminderScheduler()

    // 涂鸦（缓存当前展示石头的 PKDrawing，避免在 body 每次渲染重复从磁盘解码）
    @State private var isDoodling = false
    @State private var activeDrawing = PKDrawing()
    @State private var doodleRevision = 0

    // 底部 14 天横向往日缩略图条数据
    @State private var recentStrip: [HistoryStripDay] = []

    private var palette: SurfacePalette {
        SurfacePalette(surface: preferences.surface, colorScheme: colorScheme)
    }

    private var isPreviewing: Bool { model.preview != nil }

    private var canDoodleActive: Bool {
        if let preview = model.preview {
            return preview.kind == .past && pastRecord != nil
        }
        return true
    }

    private var hasDoodle: Bool { !activeDrawing.strokes.isEmpty }

    private var fallbackTodayWisdom: Wisdom { daily.today() }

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

    private var activeRecordForNote: WisdomRecord? {
        if let preview = model.preview {
            return preview.kind == .past ? pastRecord : nil
        }
        return todayRecord
    }

    private var activeStatementIdentity: String {
        if let preview = model.preview {
            return "preview-\(preview.id.uuidString)"
        }
        return "today-\(todayRecord?.dayNumber ?? daily.dayNumber(of: Date()))-\(activeWisdomID)"
    }

    private var isFavoriteOnActive: Bool {
        if model.preview != nil {
            return model.savedWisdomIDs.contains(activeWisdomID)
        }
        return (todayRecord?.isFavorite ?? false) || model.savedWisdomIDs.contains(activeWisdomID)
    }

    private var isSpeakingActiveQuote: Bool {
        let trimmed = activeWisdom.text.trimmingCharacters(in: .whitespacesAndNewlines)
        return speaker.isSpeaking && speaker.speakingText == trimmed
    }

    private var statementRole: GrugTextRole {
        GrugFont.statementRole(for: activeWisdom.text)
    }

    var body: some View {
        ZStack {
            PaperBackground(colorScheme: colorScheme, surface: preferences.surface)

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 20) {
                    topChromeBar

                    if showPalettePicker {
                        surfacePickerBar
                            .transition(reduceMotion ? .opacity : .move(edge: .top).combined(with: .opacity))
                    }

                    if let bubble {
                        aliiyiBubbleBanner(bubble)
                            .transition(reduceMotion ? .opacity : .scale(scale: 0.94, anchor: .topLeading).combined(with: .opacity))
                    }

                    if let errorText = model.errorText {
                        errorBanner(errorText)
                    }

                    if isPreviewing {
                        previewBanner
                    }

                    // Grug 核心：上半屏直画插画舞台（位于语录正上方，与整张纸融为一体）
                    drawingStage

                    // 中下半屏：无卡片语录正文，直接印在纸上，支持长按菜单
                    wisdomCanvasBlock

                    // 轻量「我的随感」
                    if activeRecordForNote != nil {
                        noteSection
                    }

                    // 底部 Grug 14 天横向历史缩略条 + 「日出再见」 + 竖椭圆分享入口
                    historyStripSection

                    footrow
                }
                .padding(.horizontal, Metrics.pagePadding)
                .padding(.top, 8)
                .padding(.bottom, 28)
            }
            .scrollDisabled(isDoodling)
            .scrollDismissesKeyboard(.interactively)
        }
        .overlay(alignment: .top) {
            if let toast {
                GrugToastBanner(
                    message: toast.message,
                    icon: toast.icon,
                    palette: palette,
                    isError: toast.isError
                )
                .padding(.horizontal, Metrics.pagePadding)
                .padding(.top, 8)
                .transition(reduceMotion ? .opacity : .move(edge: .top).combined(with: .opacity))
                .allowsHitTesting(false)
            }
        }
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("完成") { commitNote() }
                    .font(GrugFont.label)
                    .foregroundStyle(palette.seal)
            }
        }
        .task(priority: .userInitiated) {
            refreshTodayIfNeeded()
            await syncRemindersIfEnabled()
        }
        .onDisappear {
            cancelTransientTasks()
            speaker.stop()
        }
        .onChange(of: scenePhase) { _, newPhase in
            if newPhase == .active {
                refreshTodayIfNeeded()
                Task { await syncRemindersIfEnabled() }
            }
        }
        .onChange(of: todayRecord?.noteText) { _, newValue in
            if !isEditingNote && !isPreviewing { noteDraft = newValue ?? "" }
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
            reloadHistoryStrip()
            syncActiveNoteAndDrawingFromStore()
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
            .environment(preferences)
        }
        .sheet(isPresented: $showReminderSheet) {
            ReminderSettingsSheet {
                showReminderSheet = false
            }
            .environment(preferences)
        }
    }

    // MARK: - 顶部手绘极简栏（Lottie 阿砾 + 手写日期 + 四枚手绘按钮）

    private var topChromeBar: some View {
        HStack(spacing: 8) {
            Button {
                pokeAliyi()
            } label: {
                HStack(spacing: 8) {
                    GrugLottieView(
                        .buddyIdle,
                        loopMode: .loop,
                        tintColor: palette.ink
                    )
                    .frame(width: 40, height: 40)
                    .scaleEffect(aliyiBouncing && !reduceMotion ? 1.12 : 1.0)
                    .rotationEffect(.degrees(aliyiBouncing && !reduceMotion ? -7 : 0))
                    .animation(
                        reduceMotion ? .none : .spring(response: 0.26, dampingFraction: 0.56),
                        value: aliyiBouncing
                    )
                    .allowsHitTesting(false)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(DateLabels.day(activeDate))
                            .font(GrugFont.caption.monospacedDigit())
                            .foregroundStyle(palette.ink)
                        Text(isPreviewing ? (model.preview?.shortTag ?? "往日") : "小石记")
                            .font(GrugFont.micro)
                            .foregroundStyle(palette.soft)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.grugPress)
            .accessibilityLabel("阿砾，\(model.mood.spokenName)，\(DateLabels.dayWithWeekday(activeDate))")
            .accessibilityHint("轻点阿砾，听它说一句")
            .sensoryFeedback(.impact(flexibility: .soft), trigger: nudge) { _, _ in
                preferences.hapticsEnabled
            }

            Spacer(minLength: 4)

            HStack(spacing: 2) {
                chromeIconButton(
                    icon: .palette,
                    active: showPalettePicker,
                    label: "切换纸面颜色"
                ) {
                    if reduceMotion {
                        showPalettePicker.toggle()
                    } else {
                        withAnimation(.easeInOut(duration: 0.18)) { showPalettePicker.toggle() }
                    }
                }

                chromeIconButton(
                    icon: preferences.reminderEnabled ? .bellFilled : .bell,
                    active: preferences.reminderEnabled,
                    label: preferences.reminderEnabled ? "每日提醒已开，轻点修改时间" : "设置每日提醒"
                ) {
                    if isEditingNote { commitNote() }
                    showReminderSheet = true
                }

                chromeIconButton(
                    icon: isFavoriteOnActive ? .sealFilled : .seal,
                    active: isFavoriteOnActive,
                    label: isFavoriteOnActive ? "已收进石匣，轻点取消" : "收进石匣"
                ) {
                    toggleFavoriteOnActive()
                }
                .overlay {
                    if showFavoriteSparkle {
                        GrugLottieView(
                            .sparkle,
                            loopMode: .playOnce,
                            tintColor: palette.seal,
                            playTrigger: favoriteSparkleTrigger
                        )
                        .frame(width: 48, height: 48)
                        .allowsHitTesting(false)
                    }
                }

                // 略醒目的手绘分享按钮
                Button {
                    openShareSheet()
                } label: {
                    GrugIcon(.share, size: 19, lineWidth: 1.9)
                        .foregroundStyle(palette.ink)
                        .frame(width: 44, height: 44)
                        .background {
                            SketchCardBackground(
                                fill: palette.card.opacity(0.68),
                                border: palette.ink.opacity(0.55),
                                lineWidth: 1.5,
                                seed: 2.3
                            )
                            .padding(4)
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.grugPress)
                .accessibilityLabel("分享这一页卡片")
            }
        }
    }

    private func chromeIconButton(
        icon: GrugIconKind,
        active: Bool,
        label: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            GrugIcon(icon, size: 18, lineWidth: active ? 2.0 : 1.6)
                .foregroundStyle(active ? palette.seal : palette.ink.opacity(0.84))
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.grugPress)
        .accessibilityLabel(label)
    }

    // MARK: - Grug 招牌：9 套纸色圆点条（含晨黄 / 暖陶，即时切换一纸一墨）

    private var surfacePickerBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                ForEach(PaperSurface.allCases) { surface in
                    let previewPalette = SurfacePalette(surface: surface, colorScheme: colorScheme)
                    let selected = preferences.surface == surface
                    Button {
                        selectSurface(surface)
                    } label: {
                        VStack(spacing: 4) {
                            ZStack {
                                Circle()
                                    .fill(previewPalette.background)
                                    .frame(width: 30, height: 30)
                                    .overlay {
                                        Circle()
                                            .strokeBorder(previewPalette.ink.opacity(0.48), lineWidth: 1.4)
                                    }
                                Circle()
                                    .fill(previewPalette.ink)
                                    .frame(width: 8, height: 8)
                                if selected {
                                    SketchBorder(
                                        color: palette.seal,
                                        lineWidth: 2.0,
                                        wobble: 1.3,
                                        seed: 3.1
                                    )
                                    .frame(width: 38, height: 38)
                                }
                            }
                            .frame(width: 44, height: 40)

                            Text(surface.title)
                                .font(GrugFont.micro)
                                .foregroundStyle(selected ? palette.ink : palette.soft)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.grugPress)
                    .accessibilityLabel("纸面：\(surface.title)，\(surface.subtitle)")
                    .accessibilityAddTraits(selected ? .isSelected : [])
                }
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 6)
        }
        .background(
            SketchCardBackground(
                fill: palette.card.opacity(0.65),
                border: palette.ink.opacity(0.24),
                lineWidth: 1.4,
                seed: 2.8
            )
            .padding(2)
        )
    }

    private func selectSurface(_ surface: PaperSurface) {
        if reduceMotion {
            preferences.surface = surface
        } else {
            withAnimation(.easeInOut(duration: 0.22)) {
                preferences.surface = surface
            }
        }
        if preferences.hapticsEnabled {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
        }
    }

    // MARK: - 阿砾轻点气泡与小动作

    private func aliiyiBubbleBanner(_ text: String) -> some View {
        HStack(spacing: 8) {
            Text(text)
                .grugText(.caption)
                .foregroundStyle(palette.ink)
                .multilineTextAlignment(.leading)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(
            SketchCardBackground(
                fill: palette.card.opacity(0.85),
                border: palette.ink.opacity(0.32),
                lineWidth: 1.5,
                seed: 1.7
            )
            .padding(2)
        )
        .accessibilityLabel("阿砾说：\(text)")
    }

    private func pokeAliyi() {
        nudge += 1
        aliyiBouncing = true
        aliyiBounceTask?.cancel()
        aliyiBounceTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(260))
            guard !Task.isCancelled else { return }
            aliyiBouncing = false
        }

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
                .grugText(.caption)
                .foregroundStyle(palette.ink)
            Spacer()
            Button("知道了") { model.errorText = nil }
                .font(GrugFont.label)
                .foregroundStyle(palette.seal)
                .frame(minWidth: 44, minHeight: 36)
                .buttonStyle(.grugPress)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(
            SketchCardBackground(
                fill: palette.seal.opacity(0.10),
                border: palette.seal.opacity(0.35),
                lineWidth: 1.3,
                seed: 4.1
            )
        )
    }

    private var previewBanner: some View {
        HStack(spacing: 8) {
            Text(model.preview?.bannerText ?? "")
                .font(GrugFont.label)
                .foregroundStyle(palette.seal)
            Spacer()
            Button("回到今天") { goBackToToday() }
                .font(GrugFont.label)
                .foregroundStyle(palette.ink)
                .frame(minWidth: 44, minHeight: 40)
                .contentShape(Rectangle())
                .buttonStyle(.grugPress)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 2)
        .background(
            SketchCardBackground(
                fill: palette.ink.opacity(0.06),
                border: palette.ink.opacity(0.24),
                lineWidth: 1.4,
                seed: 5.5
            )
            .padding(2)
        )
    }

    // MARK: - Grug 上半屏直画插画舞台（与纸面融为一体，点按即地开画）

    private var drawingStage: some View {
        VStack(alignment: .leading, spacing: 8) {
            if isDoodling && canDoodleActive {
                DoodlePad(
                    initialDrawing: activeDrawing,
                    revision: doodleRevision,
                    style: .inlineGrug,
                    canvasHeight: 226,
                    isEditable: true,
                    showsToolsByDefault: false,
                    ensureRecord: { ensureDoodleTargetRecord() },
                    onSave: { record, newDrawing in
                        activeDrawing = newDrawing
                        WisdomRepository(context: modelContext, daily: daily).setDoodle(newDrawing, on: record)
                        if record.dayNumber == daily.dayNumber(of: Date()) {
                            WidgetDoodleCache.sync(drawing: newDrawing, dayNumber: record.dayNumber)
                        }
                        reloadHistoryStrip()
                    }
                )
                .overlay(alignment: .topTrailing) {
                    Button {
                        finishDoodling()
                    } label: {
                        HStack(spacing: 4) {
                            GrugIcon(.check, size: 13)
                            Text("画好了")
                                .font(GrugFont.label)
                        }
                        .foregroundStyle(palette.seal)
                        .padding(.horizontal, 10)
                        .frame(minHeight: 36)
                        .background(
                            SketchCardBackground(
                                fill: palette.background.opacity(0.92),
                                border: palette.seal.opacity(0.55),
                                lineWidth: 1.4,
                                seed: 3.9
                            )
                            .padding(2)
                        )
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.grugPress)
                    .padding(4)
                    .accessibilityLabel("完成涂鸦并恢复页面滚动")
                }
            } else {
                Button {
                    guard canDoodleActive else { return }
                    if isEditingNote { commitNote() }
                    if reduceMotion {
                        isDoodling = true
                    } else {
                        withAnimation(.easeInOut(duration: 0.18)) { isDoodling = true }
                    }
                } label: {
                    ZStack {
                        if hasDoodle {
                            DoodlePreview(drawing: activeDrawing, tintColor: palette.ink, padding: 8)
                        } else if canDoodleActive {
                            VStack(spacing: 6) {
                                GrugLottieView(
                                    .drawHint,
                                    loopMode: .loop,
                                    tintColor: palette.soft
                                )
                                .frame(width: 64, height: 64)
                                .allowsHitTesting(false)

                                Text(model.preview == nil ? "给今天画两笔" : "给这一天画两笔")
                                    .grugText(.caption)
                                    .foregroundStyle(palette.soft.opacity(0.84))
                            }
                        } else {
                            Text("随手翻到的一句")
                                .grugText(.caption)
                                .foregroundStyle(palette.soft.opacity(0.76))
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: hasDoodle ? 210 : 162)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.grugPress)
                .disabled(!canDoodleActive)
                .accessibilityLabel(hasDoodle ? "今日涂鸦画作，轻点继续画" : "空白画布，轻点开始涂鸦")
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
                .frame(width: 96, height: 96)
                .allowsHitTesting(false)
            }
        }
    }

    private func finishDoodling() {
        if reduceMotion {
            isDoodling = false
        } else {
            withAnimation(.easeInOut(duration: 0.16)) { isDoodling = false }
        }
        if let record = activeRecordForNote, record.dayNumber == daily.dayNumber(of: Date()) {
            WidgetDoodleCache.sync(drawing: activeDrawing, dayNumber: record.dayNumber)
        } else if !isPreviewing {
            let todayDayNumber = todayRecord?.dayNumber ?? daily.dayNumber(of: Date())
            WidgetDoodleCache.sync(drawing: activeDrawing, dayNumber: todayDayNumber)
        }
        if hasDoodle {
            triggerDoodleSparkle()
            if preferences.hapticsEnabled {
                UIImpactFeedbackGenerator(style: .soft).impactOccurred()
            }
        }
    }

    // MARK: - 中下半屏：无卡片语录正文 + 长按语录交互（grug press word long）

    private var wisdomCanvasBlock: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(activeWisdom.text)
                .font(GrugFont.statementFont(for: activeWisdom.text))
                .lineSpacing(GrugFont.lineSpacing(for: statementRole))
                .tracking(GrugFont.tracking(for: statementRole))
                .foregroundStyle(palette.ink)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
                .accessibilityAddTraits(.isHeader)
                .accessibilityHint("长按可抄下来、听朗读、收进石匣或做成分享卡片")
                .id(activeStatementIdentity)
                .transition(reduceMotion ? .opacity : .opacity.combined(with: .offset(y: 6)))
                .contextMenu {
                    Button {
                        copyActiveWisdom()
                    } label: {
                        Label("抄下来", systemImage: "doc.on.doc")
                    }

                    Button {
                        speaker.toggle(activeWisdom.text)
                    } label: {
                        Label(
                            isSpeakingActiveQuote ? "停下来" : "念给我听",
                            systemImage: isSpeakingActiveQuote ? "speaker.slash" : "speaker.wave.2"
                        )
                    }

                    Button {
                        toggleFavoriteOnActive()
                    } label: {
                        Label(
                            isFavoriteOnActive ? "移出石匣" : "收进石匣",
                            systemImage: isFavoriteOnActive ? "bookmark.slash" : "bookmark"
                        )
                    }

                    Button {
                        openShareSheet()
                    } label: {
                        Label("做成分享卡片", systemImage: "square.and.arrow.up")
                    }

                    Divider()

                    Button {
                        flipOne()
                    } label: {
                        Label("再翻一句", systemImage: "shuffle")
                    }
                }

            if isSpeakingActiveQuote {
                Button {
                    speaker.stop()
                } label: {
                    HStack(spacing: 6) {
                        GrugIcon(.speaker, size: 14, lineWidth: 1.6)
                        Text("正在轻声念 · 轻点停下来")
                            .font(GrugFont.label)
                    }
                    .foregroundStyle(palette.seal)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(
                        SketchFrame(wobble: 1.3, seed: 3.4)
                            .stroke(palette.seal.opacity(0.55), style: StrokeStyle(lineWidth: 1.3, lineCap: .round))
                    )
                }
                .buttonStyle(.grugPress)
                .transition(.opacity)
                .accessibilityLabel("停止朗读当前语录")
            }

            SketchUnderline(seed: 0.9)
                .stroke(palette.ink.opacity(0.28), style: StrokeStyle(lineWidth: 2.0, lineCap: .round))
                .frame(height: 6)
                .padding(.trailing, 88)

            HStack(spacing: 10) {
                ThemeChip(title: activeWisdom.theme.title, palette: palette)

                if hasDoodle && canDoodleActive {
                    Text("已涂鸦")
                        .font(GrugFont.label)
                        .foregroundStyle(palette.seal)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(
                            SketchFrame(wobble: 1.3, seed: 2.9)
                                .stroke(palette.seal.opacity(0.50), style: StrokeStyle(lineWidth: 1.3, lineCap: .round))
                        )
                        .accessibilityLabel("这一块已经涂鸦")
                }

                Spacer(minLength: 0)

                Text(model.preview?.footnote ?? "今天的这一块，只属于今天。")
                    .font(GrugFont.micro)
                    .foregroundStyle(palette.soft)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
            }
        }
        .padding(.vertical, 6)
    }

    // MARK: - 轻量「我的随感」

    private var noteSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("我的随感")
                    .grugText(.caption)
                    .foregroundStyle(palette.soft)
                Spacer()
                if isEditingNote {
                    Button("完成") { commitNote() }
                        .font(GrugFont.label)
                        .foregroundStyle(palette.seal)
                        .frame(minWidth: 44, minHeight: 36, alignment: .trailing)
                        .contentShape(Rectangle())
                        .buttonStyle(.grugPress)
                } else {
                    Button(displayNote.isEmpty ? "写一句" : "改一改") { beginEditingNote() }
                        .font(GrugFont.label)
                        .foregroundStyle(palette.soft)
                        .frame(minWidth: 44, minHeight: 36, alignment: .trailing)
                        .contentShape(Rectangle())
                        .buttonStyle(.grugPress)
                }
            }

            if isEditingNote {
                TextField("想说什么，就写一句。", text: $noteDraft, axis: .vertical)
                    .lineLimit(2...6)
                    .grugText(.note)
                    .foregroundStyle(palette.ink)
                    .focused($noteFocused)
                    .padding(12)
                    .background(
                        SketchCardBackground(
                            fill: palette.card.opacity(0.75),
                            border: palette.ink.opacity(0.32),
                            lineWidth: 1.5,
                            seed: 3.3
                        )
                        .padding(2)
                    )
            } else {
                Button { beginEditingNote() } label: {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(displayNote.isEmpty ? "想给自己留一句什么？点这里写。" : displayNote)
                            .grugText(.note)
                            .foregroundStyle(displayNote.isEmpty ? palette.soft.opacity(0.78) : palette.ink)
                            .multilineTextAlignment(.leading)
                            .frame(maxWidth: .infinity, minHeight: 36, alignment: .leading)
                        SketchUnderline(seed: 5.1)
                            .stroke(palette.ink.opacity(0.18), style: StrokeStyle(lineWidth: 1.4, lineCap: .round))
                            .frame(height: 4)
                    }
                    .padding(.vertical, 4)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.grugPress)
            }
        }
    }

    private var displayNote: String {
        (activeRecordForNote?.noteText ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func beginEditingNote() {
        isDoodling = false
        noteDraft = activeRecordForNote?.noteText ?? ""
        if reduceMotion {
            isEditingNote = true
        } else {
            withAnimation(.easeInOut(duration: 0.15)) { isEditingNote = true }
        }
        noteFocused = true
    }

    private func commitNote() {
        guard let target = activeRecordForNote else {
            isEditingNote = false
            noteFocused = false
            return
        }
        let trimmed = noteDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        WisdomRepository(context: modelContext, daily: daily).setNote(trimmed, on: target)
        NotificationCenter.default.post(name: .shelfNeedsReload, object: nil)
        if reduceMotion {
            isEditingNote = false
        } else {
            withAnimation(.easeInOut(duration: 0.15)) { isEditingNote = false }
        }
        noteFocused = false
    }

    // MARK: - 底部 Grug 14 天横向历史缩略条 + 「日出再见」 + 手绘竖椭圆分享入口

    private var historyStripSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            SketchUnderline(seed: 4.3)
                .stroke(palette.ink.opacity(0.16), style: StrokeStyle(lineWidth: 1.5, lineCap: .round))
                .frame(height: 5)

            HStack(alignment: .top, spacing: 10) {
                ScrollViewReader { proxy in
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(alignment: .top, spacing: 10) {
                            ForEach(recentStrip) { item in
                                historyStripItem(item)
                                    .id(item.id)
                            }

                            // 致敬 Grug 的 "grug back sun rise" 明日占位槽
                            VStack(spacing: 4) {
                                ZStack {
                                    SketchFrame(wobble: 1.4, seed: 7.7)
                                        .stroke(
                                            palette.ink.opacity(0.24),
                                            style: StrokeStyle(lineWidth: 1.3, lineCap: .round, dash: [4, 3])
                                        )
                                    GrugLottieView(
                                        .sunrise,
                                        loopMode: .loop,
                                        tintColor: palette.ink
                                    )
                                    .frame(width: 38, height: 28)
                                    .allowsHitTesting(false)
                                }
                                .frame(width: 48, height: 48)

                                Text("日出\n再见")
                                    .font(GrugFont.micro)
                                    .lineSpacing(1)
                                    .multilineTextAlignment(.center)
                                    .foregroundStyle(palette.soft.opacity(0.84))
                            }
                            .id("sunrise-slot")
                            .accessibilityElement(children: .combine)
                            .accessibilityLabel("明天日出再见")
                        }
                        .padding(.vertical, 4)
                        .padding(.horizontal, 2)
                    }
                    .onAppear {
                        proxy.scrollTo("sunrise-slot", anchor: .trailing)
                    }
                    .onChange(of: recentStrip.count) { _, _ in
                        proxy.scrollTo("sunrise-slot", anchor: .trailing)
                    }
                }

                // Grug 风格手绘竖椭圆大分享入口
                verticalOvalShareButton
                    .padding(.top, 2)
            }
        }
    }

    private var verticalOvalShareButton: some View {
        Button {
            openShareSheet()
        } label: {
            VStack(spacing: 4) {
                GrugIcon(.share, size: 18, lineWidth: 1.8)
                Text("分享")
                    .font(GrugFont.micro)
            }
            .foregroundStyle(palette.ink)
            .frame(width: 48, height: 70)
            .background {
                ZStack {
                    SketchVerticalOvalShape(seed: 3.7)
                        .fill(palette.card.opacity(0.76))
                    SketchVerticalOvalShape(seed: 3.7)
                        .stroke(
                            palette.ink.opacity(0.72),
                            style: StrokeStyle(lineWidth: 1.65, lineCap: .round, lineJoin: .round)
                        )
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.grugPress)
        .accessibilityLabel("做成分享卡片")
        .accessibilityHint("打开手写分享卡片，保存或分享给朋友")
    }

    private func historyStripItem(_ item: HistoryStripDay) -> some View {
        let isSelected: Bool = {
            if let preview = model.preview {
                return preview.kind == .past && preview.dayNumber == item.dayNumber
            }
            return item.isToday
        }()

        return Button {
            if item.isToday {
                goBackToToday()
            } else {
                showPast(date: item.date)
            }
        } label: {
            VStack(spacing: 5) {
                ZStack {
                    SketchCardBackground(
                        fill: isSelected ? palette.ink.opacity(0.10) : palette.card.opacity(0.45),
                        border: isSelected ? palette.ink.opacity(0.75) : palette.ink.opacity(0.22),
                        lineWidth: isSelected ? 1.8 : 1.2,
                        seed: CGFloat(item.dayNumber % 17) * 0.7
                    )

                    if let drawing = item.drawing, !drawing.strokes.isEmpty {
                        DoodlePreview(drawing: drawing, tintColor: palette.ink, padding: 5)
                    } else if item.hasRead {
                        GrugIcon(.sealFilled, size: 15, lineWidth: 1.4)
                            .foregroundStyle(isSelected ? palette.seal : palette.soft.opacity(0.75))
                    } else {
                        Circle()
                            .fill(palette.soft.opacity(0.35))
                            .frame(width: 5, height: 5)
                    }
                }
                .frame(width: 48, height: 48)

                Text(item.isToday ? "今天" : DateLabels.compactDay(item.date))
                    .font(GrugFont.micro.monospacedDigit())
                    .foregroundStyle(isSelected ? palette.ink : palette.soft)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.grugPress)
        .accessibilityLabel(item.isToday ? "今天" : DateLabels.day(item.date))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    // MARK: - 底排：再翻一句 / 全部往日 / 足迹

    private var footrow: some View {
        VStack(spacing: 14) {
            HStack(spacing: 10) {
                Button {
                    flipOne()
                } label: {
                    HStack(spacing: 6) {
                        GrugIcon(.shuffle, size: 15)
                        Text("再翻一句")
                            .font(GrugFont.label)
                    }
                    .foregroundStyle(palette.ink)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .background(
                        SketchCardBackground(
                            fill: palette.card.opacity(0.60),
                            border: palette.ink.opacity(0.24),
                            lineWidth: 1.4,
                            seed: 6.1
                        )
                        .padding(2)
                    )
                }
                .buttonStyle(.grugPress)

                Button {
                    if isEditingNote { commitNote() }
                    isDoodling = false
                    showPastSheet = true
                } label: {
                    HStack(spacing: 6) {
                        GrugIcon(.history, size: 15)
                        Text("全部往日")
                            .font(GrugFont.label)
                    }
                    .foregroundStyle(palette.ink)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .background(
                        SketchCardBackground(
                            fill: palette.card.opacity(0.60),
                            border: palette.ink.opacity(0.24),
                            lineWidth: 1.4,
                            seed: 7.4
                        )
                        .padding(2)
                    )
                }
                .buttonStyle(.grugPress)
            }

            Text("读过 \(model.readDays) 天 · 翻开 \(model.readVisits) 次")
                .font(GrugFont.micro.monospacedDigit())
                .foregroundStyle(palette.soft)
                .frame(maxWidth: .infinity, alignment: .center)
        }
    }

    // MARK: - 分享卡片内容（严格匹配当前展示石头，绝不泄漏今日随感与涂鸦）

    private var shareContent: ShareCardContent {
        let note: String
        let drawing: PKDrawing
        if let preview = model.preview {
            if preview.kind == .past {
                note = (pastRecord?.noteText ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                drawing = activeDrawing
            } else {
                note = ""
                drawing = PKDrawing()
            }
        } else {
            note = (todayRecord?.noteText ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            drawing = activeDrawing
        }
        return ShareCardContent(
            wisdomText: activeWisdom.text,
            themeTitle: activeWisdom.theme.title,
            dateLine: DateLabels.fullDay(activeDate),
            noteText: note,
            drawing: drawing
        )
    }

    // MARK: - 动作

    private func openShareSheet() {
        if isEditingNote { commitNote() }
        isDoodling = false
        showShareSheet = true
    }

    private func copyActiveWisdom() {
        UIPasteboard.general.string = activeWisdom.text
        if preferences.hapticsEnabled {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
        }
        showToast("已经抄下来了。", icon: .copy)
    }

    private func showToast(_ message: String, icon: GrugIconKind = .check, isError: Bool = false) {
        let next = GrugToastState(message: message, icon: icon, isError: isError)
        if reduceMotion {
            toast = next
        } else {
            withAnimation(.spring(response: 0.28, dampingFraction: 0.78)) {
                toast = next
            }
        }
        toastTask?.cancel()
        toastTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(2.2))
            guard !Task.isCancelled else { return }
            if reduceMotion {
                toast = nil
            } else {
                withAnimation(.easeOut(duration: 0.22)) {
                    toast = nil
                }
            }
        }
    }

    private func triggerFavoriteSparkle() {
        favoriteSparkleTrigger &+= 1
        showFavoriteSparkle = true
        favoriteSparkleTask?.cancel()
        favoriteSparkleTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(980))
            guard !Task.isCancelled else { return }
            showFavoriteSparkle = false
        }
    }

    private func triggerDoodleSparkle() {
        doodleSparkleTrigger &+= 1
        showDoodleSparkle = true
        doodleSparkleTask?.cancel()
        doodleSparkleTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(980))
            guard !Task.isCancelled else { return }
            showDoodleSparkle = false
        }
    }

    private func cancelTransientTasks() {
        bubbleTask?.cancel()
        bubbleTask = nil
        aliyiBounceTask?.cancel()
        aliyiBounceTask = nil
        toastTask?.cancel()
        toastTask = nil
        favoriteSparkleTask?.cancel()
        favoriteSparkleTask = nil
        doodleSparkleTask?.cancel()
        doodleSparkleTask = nil
    }

    private func toggleFavoriteOnActive() {
        let wasFavorite = isFavoriteOnActive
        let repo = WisdomRepository(context: modelContext, daily: daily)
        if let preview = model.preview {
            let id = preview.wisdomID
            if model.savedWisdomIDs.contains(id) {
                repo.removeFromShelf(wisdomID: id)
            } else {
                let caption = preview.kind == .past ? (pastRecord?.noteText ?? "") : ""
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
        if !wasFavorite && isFavoriteOnActive {
            triggerFavoriteSparkle()
        }
        if preferences.hapticsEnabled {
            UIImpactFeedbackGenerator(style: .soft).impactOccurred()
        }
    }

    private func ensureDoodleTargetRecord() -> WisdomRecord? {
        if let preview = model.preview {
            return preview.kind == .past ? pastRecord : nil
        }
        if let todayRecord { return todayRecord }
        let repo = WisdomRepository(context: modelContext, daily: daily)
        let record = repo.openToday()
        todayRecord = record
        return record
    }

    /// 首次打开或跨午夜切回前台时刷新今日卡片，只在真正新打开或跨天时记一次阅读流水。
    private func refreshTodayIfNeeded() {
        let now = Date()
        let currentDayNumber = daily.dayNumber(of: now)
        guard todayRecord?.dayNumber != currentDayNumber else {
            model.refresh(using: modelContext)
            if recentStrip.isEmpty { reloadHistoryStrip() }
            return
        }

        if isEditingNote { commitNote() }
        if speaker.isSpeaking { speaker.stop() }
        let repository = WisdomRepository(context: modelContext, daily: daily)
        let record = repository.openToday(now: now)
        todayRecord = record
        pastRecord = nil
        isDoodling = false
        noteDraft = record.noteText
        activeDrawing = record.drawing ?? PKDrawing()
        doodleRevision += 1
        model.preview = nil
        model.mood = .calm
        repository.logReading(record: record, startedAt: now)
        model.refresh(using: modelContext)
        reloadHistoryStrip()
        NotificationCenter.default.post(name: .shelfNeedsReload, object: nil)
    }

    private func syncActiveNoteAndDrawingFromStore() {
        if let target = activeRecordForNote {
            if !isEditingNote {
                noteDraft = target.noteText
            }
            if !isDoodling {
                activeDrawing = target.drawing ?? PKDrawing()
                doodleRevision += 1
            }
        }
    }

    private func reloadHistoryStrip() {
        let calendar = daily.calendar
        let todayStart = calendar.startOfDay(for: Date())
        let cutoff = calendar.date(byAdding: .day, value: -14, to: todayStart) ?? todayStart
        let descriptor = FetchDescriptor<WisdomRecord>(
            predicate: #Predicate { $0.day >= cutoff }
        )
        let fetched = (try? modelContext.fetch(descriptor)) ?? []
        let byDay = Dictionary(uniqueKeysWithValues: fetched.map { ($0.dayNumber, $0) })

        recentStrip = (-13...0).compactMap { offset in
            guard let date = calendar.date(byAdding: .day, value: offset, to: todayStart) else { return nil }
            let dayNum = daily.dayNumber(of: date)
            let record = byDay[dayNum]
            return HistoryStripDay(
                dayNumber: dayNum,
                date: date,
                isToday: offset == 0,
                hasRead: (record?.readCount ?? 0) > 0,
                drawing: (record?.strokeCount ?? 0) > 0 ? record?.drawing : nil
            )
        }
    }

    /// 每次回前台，若每日提醒开着就把未来 14 天重排一次，不弹窗要权限。
    private func syncRemindersIfEnabled() async {
        guard preferences.reminderEnabled else { return }
        await reminderScheduler.refreshPermission()
        guard reminderScheduler.permission == .authorized else { return }
        await reminderScheduler.reschedule(enabled: true, minutes: preferences.reminderMinutes)
    }

    /// 「再翻一句」：随机看另一条作为临时预览，不动今天的副本。
    private func flipOne() {
        if isEditingNote { commitNote() }
        if speaker.isSpeaking { speaker.stop() }
        isDoodling = false
        let currentID = activeWisdomID
        let todayID = todayRecord?.wisdomID ?? daily.today().id
        let pool = WisdomLibrary.all.filter { $0.id != currentID && $0.id != todayID }
        guard let pick = pool.randomElement() else { return }
        let update = {
            pastRecord = nil
            activeDrawing = PKDrawing()
            doodleRevision += 1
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

    /// 从底部历史条或「全部往日」里选了一天：原地无缝切换那一天的语录与画作。
    private func showPast(date: Date) {
        if isEditingNote { commitNote() }
        if speaker.isSpeaking { speaker.stop() }
        isDoodling = false
        let repo = WisdomRepository(context: modelContext, daily: daily)
        let record = repo.openPast(date: date)
        repo.logReading(record: record)
        if !repo.save() {
            model.errorText = "没记下这一天，稍后再试。"
        } else {
            model.errorText = nil
        }
        model.refresh(using: modelContext)
        reloadHistoryStrip()
        NotificationCenter.default.post(name: .shelfNeedsReload, object: nil)
        let update = {
            pastRecord = record
            noteDraft = record.noteText
            activeDrawing = record.drawing ?? PKDrawing()
            doodleRevision += 1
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
        if isEditingNote { commitNote() }
        if speaker.isSpeaking { speaker.stop() }
        isDoodling = false
        let update = {
            pastRecord = nil
            model.preview = nil
            model.mood = .calm
            noteDraft = todayRecord?.noteText ?? ""
            activeDrawing = todayRecord?.drawing ?? PKDrawing()
            doodleRevision += 1
        }
        if reduceMotion {
            update()
        } else {
            withAnimation(.easeInOut(duration: 0.18)) { update() }
        }
        model.refresh(using: modelContext)
    }
}

// MARK: - 轻提示状态与手绘竖椭圆形状

private struct GrugToastState: Equatable, Sendable {
    let id = UUID()
    let message: String
    let icon: GrugIconKind
    let isError: Bool
}

private struct SketchVerticalOvalShape: Shape, Sendable {
    let seed: CGFloat

    func path(in rect: CGRect) -> Path {
        var p = Path()
        guard rect.width > 6, rect.height > 6 else { return p }
        let w = rect.width
        let h = rect.height
        let x = rect.minX
        let y = rect.minY
        let j1 = sin(seed) * 1.1
        let j2 = cos(seed * 1.4) * 1.1

        p.move(to: CGPoint(x: x + w * 0.50 + j1, y: y + 1.4))
        p.addCurve(
            to: CGPoint(x: x + w - 1.4, y: y + h * 0.50 + j2),
            control1: CGPoint(x: x + w * 0.88, y: y + 0.8),
            control2: CGPoint(x: x + w + 0.6, y: y + h * 0.24)
        )
        p.addCurve(
            to: CGPoint(x: x + w * 0.49 - j1, y: y + h - 1.5),
            control1: CGPoint(x: x + w - 0.6, y: y + h * 0.78),
            control2: CGPoint(x: x + w * 0.84, y: y + h + 0.6)
        )
        p.addCurve(
            to: CGPoint(x: x + 1.5, y: y + h * 0.49 - j2),
            control1: CGPoint(x: x + w * 0.14, y: y + h - 0.6),
            control2: CGPoint(x: x - 0.6, y: y + h * 0.76)
        )
        p.addCurve(
            to: CGPoint(x: x + w * 0.52 + j1, y: y + 1.8),
            control1: CGPoint(x: x + 0.7, y: y + h * 0.22),
            control2: CGPoint(x: x + w * 0.16, y: y + 0.8)
        )
        return p
    }
}

// MARK: - 底部横向往日条的数据项

private struct HistoryStripDay: Identifiable {
    let dayNumber: Int
    let date: Date
    let isToday: Bool
    let hasRead: Bool
    let drawing: PKDrawing?

    var id: Int { dayNumber }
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

    var shortTag: String {
        switch kind {
        case .flipped: return "随手一翻"
        case .past: return "往日"
        }
    }
}

// MARK: - 分类印记

struct ThemeChip: View {
    let title: String
    let palette: SurfacePalette

    var body: some View {
        Text(title)
            .font(GrugFont.label)
            .foregroundStyle(palette.soft)
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(
                SketchFrame(wobble: 1.2, seed: 1.5)
                    .stroke(palette.ink.opacity(0.26), style: StrokeStyle(lineWidth: 1.2, lineCap: .round))
            )
            .accessibilityLabel("分类：\(title)")
    }
}

// MARK: - 回看往日（最近 30 天）

@MainActor
struct PastDaysSheet: View {

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Environment(\.colorScheme) private var colorScheme
    @Environment(PreferencesStore.self) private var preferences

    @State private var recordsByDayNumber: [Int: WisdomRecord] = [:]
    @State private var savedWisdomIDs: Set<Int> = []
    @State private var daily = DailyWisdom(calendar: .autoupdatingCurrent)

    private var palette: SurfacePalette {
        SurfacePalette(surface: preferences.surface, colorScheme: colorScheme)
    }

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
                PaperBackground(colorScheme: colorScheme, surface: preferences.surface)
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
                        .font(GrugFont.label)
                        .foregroundStyle(palette.seal)
                }
            }
        }
        .task { loadRecords() }
    }

    private func pastRow(_ date: Date, record: WisdomRecord?) -> some View {
        let wisdom = record?.wisdom ?? daily.wisdom(on: date)
        let isFavorited = (record?.isFavorite == true) || savedWisdomIDs.contains(wisdom.id)
        let hasDoodle = (record?.strokeCount ?? 0) > 0
        let statusLabel = [
            record != nil ? "已读" : nil,
            hasDoodle ? "已涂鸦" : nil,
            isFavorited ? "已收进石匣" : nil
        ].compactMap { $0 }.joined(separator: "，")

        return Button {
            NotificationCenter.default.post(name: .pastDayChosen, object: date)
            dismiss()
        } label: {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Text(DateLabels.day(date))
                        .font(GrugFont.label.monospacedDigit())
                        .foregroundStyle(palette.soft)
                    Spacer()
                    if hasDoodle {
                        GrugIcon(.pen, size: 13)
                            .foregroundStyle(palette.soft)
                            .accessibilityHidden(true)
                    }
                    if isFavorited {
                        GrugIcon(.sealFilled, size: 13)
                            .foregroundStyle(palette.seal)
                            .accessibilityHidden(true)
                    }
                }
                Text(wisdom.text)
                    .grugText(.body)
                    .foregroundStyle(palette.ink)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
            .background(
                SketchCardBackground(
                    fill: palette.card.opacity(0.72),
                    border: palette.ink.opacity(0.22),
                    lineWidth: 1.5,
                    seed: 6.4
                )
                .padding(3)
            )
        }
        .buttonStyle(.grugPress)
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
