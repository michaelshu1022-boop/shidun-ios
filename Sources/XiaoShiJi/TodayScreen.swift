//
//  TodayScreen.swift
//
//  「小石记」极简 Grug v4 每日手帐单纸面主屏：
//   · 干净温暖的纯手绘纸面（无落石粒干扰），保持舒缓慢节奏微动效；
//   · 极简手绘顶栏：左侧「小石记」+ 慢速叠石动效，右侧涂鸦态撤销 / 贴照片 / 完成，
//     常态手绘画笔 / 贴照片 PhotosPicker / 月历入口 + 最右招牌手绘涂黑圆点（10 套纸色条）；
//   · 上半屏自适应大画布创作舞台（360–440pt）：涂鸦与物理拍立得照片同台融合，
//     明确双态（摆图态：手指落照片即拖拽/快滑散落/磁吸，点空白纸面即开画；
//     涂鸦态：全纸面直画，照片柔化锁定不挡笔；底部左缘极简手绘「涂鸦 | 摆图」切换胶囊一键互切）；
//   · 中部纯净手写每日一句 + 极简手写落款「小石记 M.d」（无系统等宽数字、无分类标签）+ 无框随感；
//   · 底部固定 Grug 横向手绘日历条：月历入口 + 每天随机不重样的手绘小图标 GrugDailyDoodleIcon +
//     微倾手写日期数字 + 当前选中日高竖波浪手绘分享框 + 最右慢速日出「明天 / 日出 / 再见 / 小石」。
//

import SwiftUI
import SwiftData
import UIKit
import Observation
import PencilKit
import PhotosUI

@MainActor
struct TodayScreen: View {

    @Environment(\.modelContext) private var modelContext
    @Environment(PreferencesStore.self) private var preferences
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @Namespace private var stripNamespace

    @State private var daily = DailyWisdom(calendar: .autoupdatingCurrent)
    @State private var selectedDate: Date = Calendar.autoupdatingCurrent.startOfDay(for: Date())
    @State private var activeRecord: WisdomRecord?
    @State private var lastLoadedDayNumber: Int?
    @State private var pageDirection: Int = 1

    // 语音朗读与轻提示
    @State private var speaker = GrugQuoteSpeaker()
    @State private var toast: GrugToastState?
    @State private var toastTask: Task<Void, Never>?
    @State private var errorText: String?

    // 创作舞台单次星芒动效
    @State private var stageSparkleTrigger = 0
    @State private var showStageSparkle = false
    @State private var stageSparkleTask: Task<Void, Never>?

    // 10 套纸色快切条
    @State private var showPalettePicker = false

    // 极简随感
    @State private var noteDraft: String = ""
    @State private var isEditingNote = false
    @FocusState private var noteFocused: Bool

    // 开放画布：涂鸦 + 物理照片同台融合（双态明确 + 拖拽照片期间自动锁滚动）
    @State private var isDoodling = false
    @State private var isDraggingPhoto = false
    @State private var activeDrawing = PKDrawing()
    @State private var doodleRevision = 0
    @State private var doodleUndoTrigger = 0
    @State private var canUndoDoodle = false
    @State private var doodleSyncTask: Task<Void, Never>?
    @State private var activePhotoFilenames: [String] = []
    @State private var pickedPhotoItems: [PhotosPickerItem] = []
    @State private var showPhotoLibraryPicker = false
    @State private var showCameraPicker = false
    @State private var photoImportTask: Task<Void, Never>?

    // 弹窗
    @State private var showShareSheet = false
    @State private var showReminderSheet = false
    @State private var reminderScheduler = ReminderScheduler()

    // 底部横向手绘日历条数据（默认近 30 天，左端「更早」可按 30 天增量展开全部历史）与轻弹反馈状态
    @State private var historyWindowDays: Int = 30
    @State private var recentStrip: [CalendarStripDay] = []
    @State private var stripPulseDay: Int?
    @State private var stripPulseTask: Task<Void, Never>?

    /// 底部日期条与翻页统一舒缓弹性弹簧
    private var stripSwitchSpring: Animation {
        .spring(response: 0.48, dampingFraction: 0.78)
    }

    /// 涂鸦 / 摆图双态柔弹切换弹簧（带轻微自然回弹，告别僵硬瞬切）
    private var stageModeSpring: Animation {
        .spring(response: 0.44, dampingFraction: 0.72)
    }

    /// 舒缓面板展开动效节奏
    private var slowPanelSpring: Animation {
        .spring(response: 0.62, dampingFraction: 0.84)
    }

    private var surfaceSwitchAnimation: Animation {
        .easeInOut(duration: 0.55)
    }

    /// 像轻轻翻动纸质手帐的方向性翻页过渡（尊重系统减弱动态效果）
    private var pageFlipTransition: AnyTransition {
        if reduceMotion {
            return .opacity
        }
        let horizontalShift = CGFloat(pageDirection) * 16
        return .asymmetric(
            insertion: .opacity.combined(with: .offset(x: horizontalShift)),
            removal: .opacity.combined(with: .offset(x: -horizontalShift))
        )
    }

    private var palette: SurfacePalette {
        SurfacePalette(surface: preferences.surface, colorScheme: colorScheme)
    }

    private var todayDayNumber: Int {
        daily.dayNumber(of: Date())
    }

    private var activeDayNumber: Int {
        daily.dayNumber(of: selectedDate)
    }

    private var isViewingToday: Bool {
        activeDayNumber == todayDayNumber
    }

    private var activeWisdom: Wisdom {
        if let record = activeRecord, let found = WisdomLibrary.wisdom(id: record.wisdomID) {
            return found
        }
        return daily.wisdom(on: selectedDate)
    }

    private var hasDoodle: Bool {
        !activeDrawing.strokes.isEmpty
    }

    private var hasPhotos: Bool {
        !activePhotoFilenames.isEmpty
    }

    private var displayNote: String {
        (activeRecord?.noteText ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var notePlaceholder: String {
        isViewingToday ? "写一句今天的记事…" : "给这一天写一句记事…"
    }

    private var isSpeakingActiveQuote: Bool {
        let trimmed = activeWisdom.text.trimmingCharacters(in: .whitespacesAndNewlines)
        return speaker.isSpeaking && speaker.speakingText == trimmed
    }

    private var statementRole: GrugTextRole {
        GrugFont.statementRole(for: activeWisdom.text)
    }

    var body: some View {
        GeometryReader { geo in
            let fullHeight = geo.size.height + geo.safeAreaInsets.top + geo.safeAreaInsets.bottom
            let stageWidth = max(220, geo.size.width - Metrics.pagePadding * 2)
            let stageHeight = max(360, min(440, fullHeight * 0.47))
            let stageSize = CGSize(width: stageWidth, height: stageHeight)

            ZStack {
                PaperBackground(colorScheme: colorScheme, surface: preferences.surface)

                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 18) {
                        topChromeBar

                        if showPalettePicker {
                            surfacePickerBar
                                .transition(
                                    reduceMotion
                                        ? .opacity
                                        : .move(edge: .top).combined(with: .opacity)
                                )
                        }

                        if let errorText {
                            errorBanner(errorText)
                        }

                        // 主画布 + 语录随感页：随日期切换轻柔方向性翻页，无纵向跳动
                        ZStack(alignment: .top) {
                            VStack(alignment: .leading, spacing: 18) {
                                // 上半屏：自适应宽敞大画布（涂鸦 + 物理照片统一开放手帐舞台）
                                creativeStage(stageHeight: stageHeight)

                                // 中部：纯净手写每日一句 + 极简落款「小石记 M.d」+ 无框手写随感
                                wisdomAndNoteBlock
                            }
                            .id(activeDayNumber)
                            .transition(pageFlipTransition)
                        }
                    }
                    .padding(.horizontal, Metrics.pagePadding)
                    .padding(.top, 6)
                    .padding(.bottom, 26)
                }
                .scrollDisabled(isDoodling || isDraggingPhoto)
                .scrollDismissesKeyboard(.interactively)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .onAppear {
                WidgetDoodleCache.updateCanvasSize(stageSize)
                if isViewingToday && hasDoodle {
                    WidgetDoodleCache.sync(
                        drawing: activeDrawing,
                        dayNumber: activeDayNumber,
                        canvasSize: stageSize
                    )
                }
            }
            .onChange(of: stageSize) { _, nextSize in
                WidgetDoodleCache.updateCanvasSize(nextSize)
                if isViewingToday && hasDoodle {
                    WidgetDoodleCache.sync(
                        drawing: activeDrawing,
                        dayNumber: activeDayNumber,
                        canvasSize: nextSize
                    )
                }
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                bottomCalendarBar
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
        }
        .animation(
            reduceMotion ? .none : surfaceSwitchAnimation,
            value: preferences.surface
        )
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("完成") { commitNote() }
                    .font(GrugFont.label)
                    .foregroundStyle(palette.seal)
            }
        }
        .task(priority: .userInitiated) {
            bootstrapTodayIfNeeded()
            await syncRemindersIfEnabled()
        }
        .onDisappear {
            flushPendingDoodleSyncIfNeeded()
            syncTodayWidgets()
            cancelTransientTasks()
            speaker.stop()
        }
        .onChange(of: scenePhase) { _, newPhase in
            switch newPhase {
            case .active:
                handleForegroundRefresh()
                Task { await syncRemindersIfEnabled() }
            case .inactive:
                flushPendingDoodleSyncIfNeeded()
            case .background:
                flushPendingDoodleSyncIfNeeded()
                syncTodayWidgets()
            @unknown default:
                flushPendingDoodleSyncIfNeeded()
                syncTodayWidgets()
            }
        }
        .onChange(of: pickedPhotoItems) { _, newItems in
            guard !newItems.isEmpty else { return }
            let items = newItems
            pickedPhotoItems = []
            photoImportTask?.cancel()
            photoImportTask = Task { @MainActor in
                var loadedData: [Data] = []
                for item in items {
                    guard !Task.isCancelled else { return }
                    if let data = try? await item.loadTransferable(type: Data.self) {
                        loadedData.append(data)
                    }
                }
                guard !Task.isCancelled, !loadedData.isEmpty else { return }
                addPhotoDataList(loadedData)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in
            handleForegroundRefresh()
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) { _ in
            handleForegroundRefresh()
        }
        .onReceive(NotificationCenter.default.publisher(for: .jumpToToday)) { _ in
            selectJournalDate(Date(), logIfToday: true)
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
        .photosPicker(
            isPresented: $showPhotoLibraryPicker,
            selection: $pickedPhotoItems,
            maxSelectionCount: 6,
            matching: .images
        )
        .fullScreenCover(isPresented: $showCameraPicker) {
            CameraImagePicker(
                onCapture: { capturedData in
                    showCameraPicker = false
                    addPhotoDataList([capturedData])
                },
                onCancel: {
                    showCameraPicker = false
                }
            )
            .ignoresSafeArea()
        }
    }

    // MARK: - 1. 极简手绘顶栏（直觉顺手 + 慢节奏微动效）

    private var topChromeBar: some View {
        HStack(spacing: 4) {
            Button {
                if preferences.hapticsEnabled {
                    UIImpactFeedbackGenerator(style: .soft).impactOccurred()
                }
                if !isViewingToday {
                    selectJournalDate(Date())
                }
            } label: {
                HStack(spacing: 6) {
                    Text("小石记")
                        .font(GrugFont.sectionTitle)
                        .foregroundStyle(palette.ink)
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)

                    GrugLottieView(
                        .buddyIdle,
                        loopMode: .loop,
                        speed: 0.62,
                        tintColor: palette.ink,
                        isPaused: isDoodling || isDraggingPhoto
                    )
                    .frame(width: 28, height: 28)
                    .allowsHitTesting(false)

                    if !isViewingToday {
                        Text("回今天")
                            .font(GrugFont.micro)
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                            .foregroundStyle(palette.soft.opacity(0.86))
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3)
                            .background(
                                SketchFrame(wobble: 1.1, seed: 2.6)
                                    .stroke(palette.ink.opacity(0.24), style: StrokeStyle(lineWidth: 1.1, lineCap: .round))
                            )
                            .transition(.opacity)
                    }
                }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.grugPress)
            .accessibilityLabel(isViewingToday ? "小石记" : "小石记，轻点回到今天")

            Spacer(minLength: 4)

            HStack(spacing: 2) {
                if isDoodling {
                    Button {
                        doodleUndoTrigger &+= 1
                        if preferences.hapticsEnabled {
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        }
                    } label: {
                        GrugIcon(.undo, size: 19, lineWidth: 1.85)
                            .foregroundStyle(canUndoDoodle ? palette.ink : palette.soft.opacity(0.32))
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.grugPress)
                    .disabled(!canUndoDoodle)
                    .accessibilityLabel("撤销上一笔")

                    Button {
                        finishDoodling()
                    } label: {
                        GrugIcon(.check, size: 19, lineWidth: 2.0)
                            .foregroundStyle(palette.seal)
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.grugPress)
                    .accessibilityLabel("画好了，退出涂鸦")
                } else {
                    Menu {
                        Button {
                            openCameraForPhoto()
                        } label: {
                            Label("拍一张", systemImage: "camera")
                        }

                        Button {
                            showPhotoLibraryPicker = true
                        } label: {
                            Label("从相册选", systemImage: "photo.on.rectangle")
                        }
                    } label: {
                        GrugIcon(.photo, size: 19, lineWidth: 1.65)
                            .foregroundStyle(palette.ink.opacity(0.86))
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                    }
                    .accessibilityLabel("拍照片或从相册选图贴进这一天")
                }

                // 最右侧固定：复刻 Grug 截图右上角手绘涂黑圆点，轻点展开 10 套纸色与轻量偏好
                Button {
                    if reduceMotion {
                        showPalettePicker.toggle()
                    } else {
                        withAnimation(slowPanelSpring) {
                            showPalettePicker.toggle()
                        }
                    }
                    if preferences.hapticsEnabled {
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    }
                } label: {
                    ZStack {
                        SketchScribbledDot()
                            .stroke(
                                palette.ink,
                                style: StrokeStyle(lineWidth: 2.0, lineCap: .round, lineJoin: .round)
                            )
                            .frame(width: 22, height: 22)
                            .rotationEffect(.degrees(showPalettePicker && !reduceMotion ? 18 : 0))
                    }
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.grugPress)
                .accessibilityLabel(showPalettePicker ? "收起纸面颜色与偏好面板" : "切换纸面颜色与偏好")
                .accessibilityAddTraits(showPalettePicker ? .isSelected : [])
            }
        }
    }

    // MARK: - 10 套手绘纸色圆点快切条

    private var surfacePickerBar: some View {
        VStack(spacing: 8) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(Array(PaperSurface.allCases.enumerated()), id: \.element.id) { idx, surface in
                        let previewPalette = SurfacePalette(surface: surface, colorScheme: colorScheme)
                        let selected = preferences.surface == surface
                        let seed = CGFloat(idx) * 1.47 + 0.9
                        Button {
                            selectSurface(surface)
                        } label: {
                            VStack(spacing: 4) {
                                ZStack {
                                    if selected {
                                        // 柔和手绘双圈光环：替代生硬方框，贴合鹅卵石圆点形态并随切换流体滑移
                                        SketchCircle(wobble: 1.45, seed: seed + 3.1)
                                            .fill(palette.ink.opacity(palette.isDark ? 0.14 : 0.08))
                                            .overlay {
                                                SketchCircle(wobble: 1.45, seed: seed + 3.1)
                                                    .stroke(
                                                        palette.ink.opacity(0.90),
                                                        style: StrokeStyle(lineWidth: 2.0, lineCap: .round, lineJoin: .round)
                                                    )
                                            }
                                            .frame(width: 38, height: 38)
                                            .matchedGeometryEffect(id: "activeSurfaceRing", in: stripNamespace)
                                    }

                                    SketchCircle(wobble: 1.25, seed: seed)
                                        .fill(previewPalette.background)
                                        .frame(width: 28, height: 28)
                                        .overlay {
                                            SketchCircle(wobble: 1.25, seed: seed)
                                                .stroke(
                                                    previewPalette.ink.opacity(selected ? 0.85 : 0.45),
                                                    style: StrokeStyle(lineWidth: selected ? 1.5 : 1.25, lineCap: .round, lineJoin: .round)
                                                )
                                        }
                                        .scaleEffect(selected ? 1.04 : 0.98)

                                    SketchCircle(wobble: 0.45, seed: seed + 2.1)
                                        .fill(previewPalette.ink)
                                        .frame(width: 7.5, height: 7.5)
                                        .scaleEffect(selected ? 1.16 : 1.0)
                                }
                                .frame(width: 44, height: 40)

                                VStack(spacing: 2) {
                                    Text(surface.title)
                                        .font(GrugFont.micro)
                                        .lineLimit(1)
                                        .fixedSize(horizontal: true, vertical: false)
                                        .foregroundStyle(selected ? palette.ink : palette.soft.opacity(0.84))

                                    if selected {
                                        SketchUnderline(seed: seed + 4.3)
                                            .stroke(
                                                palette.ink.opacity(0.76),
                                                style: StrokeStyle(lineWidth: 1.6, lineCap: .round)
                                            )
                                            .frame(width: 18, height: 3)
                                            .matchedGeometryEffect(id: "activeSurfaceUnderline", in: stripNamespace)
                                    } else {
                                        Color.clear
                                            .frame(width: 18, height: 3)
                                    }
                                }
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.grugPress)
                        .accessibilityLabel("纸面：\(surface.title)，\(surface.subtitle)")
                        .accessibilityAddTraits(selected ? .isSelected : [])
                    }
                }
                .padding(.horizontal, 6)
                .padding(.top, 6)
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    Button {
                        showPalettePicker = false
                        showReminderSheet = true
                    } label: {
                        HStack(spacing: 4) {
                            GrugIcon(.bell, size: 13, lineWidth: 1.55)
                            Text(preferences.reminderEnabled ? "每日提醒 · 已开" : "每日提醒")
                                .font(GrugFont.micro)
                                .lineLimit(1)
                                .fixedSize(horizontal: true, vertical: false)
                        }
                        .foregroundStyle(palette.ink.opacity(0.86))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(
                            SketchFrame(wobble: 1.1, seed: 1.9)
                                .stroke(
                                    preferences.reminderEnabled ? palette.seal.opacity(0.55) : palette.ink.opacity(0.22),
                                    style: StrokeStyle(lineWidth: 1.1, lineCap: .round)
                                )
                        )
                    }
                    .buttonStyle(.grugPress)

                    Button {
                        preferences.usesHandDrawnStatusBar.toggle()
                        if preferences.hapticsEnabled {
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        }
                    } label: {
                        Text(preferences.usesHandDrawnStatusBar ? "手绘状态栏 · 开" : "手绘状态栏 · 关")
                            .font(GrugFont.micro)
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                            .foregroundStyle(preferences.usesHandDrawnStatusBar ? palette.ink.opacity(0.86) : palette.soft)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(
                                SketchFrame(wobble: 1.1, seed: 5.2)
                                    .stroke(
                                        preferences.usesHandDrawnStatusBar ? palette.seal.opacity(0.50) : palette.ink.opacity(0.18),
                                        style: StrokeStyle(lineWidth: 1.1, lineCap: .round)
                                    )
                            )
                    }
                    .buttonStyle(.grugPress)
                    .accessibilityLabel(preferences.usesHandDrawnStatusBar ? "手绘状态栏已开启，轻点切回系统状态栏" : "当前为系统状态栏，轻点开启手绘状态栏")
                }
                .padding(.horizontal, 8)
                .padding(.bottom, 6)
            }
        }
        .background(
            SketchCardBackground(
                fill: palette.card.opacity(0.68),
                border: palette.ink.opacity(0.22),
                lineWidth: 1.35,
                seed: 2.8
            )
            .padding(2)
        )
    }

    private func selectSurface(_ surface: PaperSurface) {
        if reduceMotion {
            preferences.surface = surface
        } else {
            withAnimation(surfaceSwitchAnimation) {
                preferences.surface = surface
            }
        }
        if preferences.hapticsEnabled {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
        }
    }

    private func errorBanner(_ message: String) -> some View {
        HStack(spacing: 8) {
            Text(message)
                .grugText(.caption)
                .foregroundStyle(palette.ink)
            Spacer()
            Button("知道了") { errorText = nil }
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

    // MARK: - 2. 上半屏开放统一创作舞台（自适应大画布 + 涂鸦 / 摆图直觉双态）

    private var showStageModeCapsule: Bool {
        hasPhotos
    }

    private func creativeStage(stageHeight: CGFloat) -> some View {
        ZStack(alignment: .top) {
            // 空状态：安静通透大纸面 + 慢速手绘引导（点纸面即开画，顶栏一键贴照片）
            if !isDoodling && !hasDoodle && !hasPhotos {
                emptyCreativeStage(stageHeight: stageHeight)
                    .transition(.opacity)
                    .zIndex(0)
            }

            // 底层涂鸦与空白纸面点按开画层（摆图态呈现 1:1 像素锁定单色笔迹；点照片外的空白纸面直接进入涂鸦态）
            if !isDoodling && (hasDoodle || hasPhotos) {
                doodleBackdropLayer(stageHeight: stageHeight)
                    .transition(.opacity)
                    .zIndex(0)
            }

            // 同台物理照片层：摆图态手指落照片直接拖拽/快滑散落/磁吸（期间自动锁外层滚动）；涂鸦态柔化锁定在纸面底层不挡笔
            if hasPhotos {
                PhotoStackView(
                    dayNumber: activeDayNumber,
                    filenames: activePhotoFilenames,
                    palette: palette,
                    isInteractive: !isDoodling,
                    onAddPhotos: { addPhotoDataList($0) },
                    onRemovePhoto: { removePhoto(filename: $0) },
                    onCycleOrder: { reorderPhotos($0) },
                    onPhysicsEvent: nil,
                    onDragStateChange: { dragging in
                        isDraggingPhoto = dragging
                    }
                )
                .frame(maxWidth: .infinity)
                .frame(height: stageHeight)
                .allowsHitTesting(!isDoodling)
                .zIndex(1)
            }

            // 涂鸦态无边框大纸面直画层：照片保持原位柔化锁定不挡笔，可绕着或跨照片自由涂鸦
            if isDoodling {
                DoodlePad(
                    initialDrawing: activeDrawing,
                    revision: doodleRevision,
                    style: .inlineGrug,
                    canvasHeight: stageHeight,
                    isEditable: true,
                    showsToolsByDefault: false,
                    undoTrigger: doodleUndoTrigger,
                    ensureRecord: { ensureActiveRecord() },
                    onSave: { record, newDrawing in
                        activeDrawing = newDrawing
                        let repo = WisdomRepository(context: modelContext, daily: daily)
                        repo.setDoodle(newDrawing, on: record, syncCalendar: false)
                        scheduleDoodleSideEffectsSync(dayNumber: record.dayNumber)
                    },
                    onUndoStateChange: { canUndo in
                        canUndoDoodle = canUndo
                    },
                    onClear: {
                        showToast("画布已清空，点右上角撤销可找回", icon: .undo)
                    }
                )
                .transition(.opacity)
                .zIndex(2)
            }

            // 舞台左下角极简手绘双态切换胶囊（仅在有照片或处于涂鸦态时浮现，与右下角控件/工具条零碰撞）
            if showStageModeCapsule {
                stageModeCapsule
                    .padding(.leading, 4)
                    .padding(.bottom, 6)
                    .frame(
                        maxWidth: .infinity,
                        minHeight: stageHeight,
                        maxHeight: stageHeight,
                        alignment: .bottomLeading
                    )
                    .transition(
                        reduceMotion
                            ? .opacity
                            : .opacity.combined(with: .scale(scale: 0.94, anchor: .bottomLeading))
                    )
                    .zIndex(3)
            }
        }
        .frame(maxWidth: .infinity, minHeight: stageHeight, alignment: .top)
        .animation(reduceMotion ? .none : stageModeSpring, value: isDoodling)
        .overlay(alignment: .center) {
            if showStageSparkle {
                GrugLottieView(
                    .sparkle,
                    loopMode: .playOnce,
                    speed: 0.80,
                    tintColor: palette.seal,
                    playTrigger: stageSparkleTrigger
                )
                .frame(width: 96, height: 96)
                .allowsHitTesting(false)
            }
        }
    }

    /// 舞台底部极简 Grug 手绘双态切换胶囊：`涂鸦` | `摆图`（无照片涂鸦时右侧显示 `完成`），一眼明确当前手势语义。
    private var stageModeCapsule: some View {
        HStack(spacing: 3) {
            stageModeSegment(
                title: "涂鸦",
                icon: .pen,
                isSelected: isDoodling,
                accentColor: palette.seal,
                seed: 2.1,
                accessibilityLabel: isDoodling ? "当前处于涂鸦模式" : "切换到涂鸦模式"
            ) {
                if !isDoodling {
                    enterDoodling()
                }
            }

            stageModeSegment(
                title: hasPhotos ? "摆图" : "完成",
                icon: hasPhotos ? .photo : .check,
                isSelected: !isDoodling,
                accentColor: palette.ink,
                seed: 5.3,
                accessibilityLabel: hasPhotos
                    ? (!isDoodling ? "当前处于摆图模式，手指落照片即可拖拽或磁吸" : "保存涂鸦并切换回摆图模式")
                    : "保存并完成涂鸦"
            ) {
                if isDoodling {
                    finishDoodling()
                }
            }
        }
        .padding(.horizontal, 4)
        .padding(.vertical, 3)
        .fixedSize(horizontal: true, vertical: false)
        .background(
            SketchFrame(wobble: 1.35, seed: 3.7)
                .fill(palette.background.opacity(0.90))
        )
        .overlay(
            SketchFrame(wobble: 1.35, seed: 3.7)
                .stroke(
                    palette.ink.opacity(0.24),
                    style: StrokeStyle(lineWidth: 1.2, lineCap: .round, lineJoin: .round)
                )
        )
        .shadow(color: palette.ink.opacity(palette.isDark ? 0.22 : 0.06), radius: 5, y: 2)
        .opacity(isDraggingPhoto ? 0.30 : 1.0)
        .allowsHitTesting(!isDraggingPhoto)
        .animation(reduceMotion ? .none : stageModeSpring, value: isDoodling)
        .animation(reduceMotion ? .none : .easeOut(duration: 0.22), value: isDraggingPhoto)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("画布模式切换")
    }

    private func stageModeSegment(
        title: String,
        icon: GrugIconKind,
        isSelected: Bool,
        accentColor: Color,
        seed: CGFloat,
        accessibilityLabel: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 5) {
                GrugIcon(icon, size: icon == .photo ? 13.5 : 12.5, lineWidth: isSelected ? 1.8 : 1.55)
                    .foregroundStyle(isSelected ? accentColor : palette.soft.opacity(0.76))
                    .scaleEffect(isSelected ? 1.06 : 0.94)
                    .rotationEffect(.degrees(isSelected ? (icon == .pen ? -6 : 3) : 0))
                Text(title)
                    .font(GrugFont.micro)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
                    .foregroundStyle(isSelected ? palette.ink : palette.soft.opacity(0.76))
            }
            .fixedSize(horizontal: true, vertical: false)
            .scaleEffect(isSelected ? 1.02 : 0.97)
            .padding(.horizontal, 11)
            .frame(minHeight: 30)
            .background {
                if isSelected {
                    ZStack {
                        SketchFrame(wobble: 1.2, seed: seed)
                            .fill(palette.card.opacity(0.96))
                        SketchFrame(wobble: 1.2, seed: seed)
                            .fill(accentColor.opacity(palette.isDark ? 0.16 : 0.08))
                    }
                    .overlay(
                        SketchFrame(wobble: 1.2, seed: seed)
                            .stroke(
                                accentColor.opacity(0.80),
                                style: StrokeStyle(lineWidth: 1.55, lineCap: .round, lineJoin: .round)
                            )
                    )
                    .matchedGeometryEffect(id: "stageModeActivePill-\(activeDayNumber)", in: stripNamespace)
                }
            }
            .frame(minWidth: 44, minHeight: 34)
            .contentShape(Rectangle())
        }
        .buttonStyle(.grugPress)
        .accessibilityLabel(accessibilityLabel)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func doodleBackdropLayer(stageHeight: CGFloat) -> some View {
        ZStack(alignment: .topLeading) {
            Color.clear
                .contentShape(Rectangle())
                .onTapGesture {
                    enterDoodling()
                }

            if hasDoodle {
                DoodlePreview(
                    drawing: activeDrawing,
                    palette: palette,
                    padding: 0,
                    preserveCanvasCoordinates: true
                )
                .frame(maxWidth: .infinity)
                .frame(height: stageHeight)
                .allowsHitTesting(false)
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: stageHeight)
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel(hasDoodle ? "手帐涂鸦画作，轻点空白纸面继续涂鸦" : "手帐空白纸面，轻点开始涂鸦")
    }

    private func emptyCreativeStage(stageHeight: CGFloat) -> some View {
        Button {
            enterDoodling()
        } label: {
            VStack(spacing: 10) {
                GrugLottieView(
                    .drawHint,
                    loopMode: .loop,
                    speed: 0.72,
                    tintColor: palette.soft.opacity(0.74),
                    isPaused: isDoodling || isDraggingPhoto
                )
                .frame(width: 66, height: 66)
                .allowsHitTesting(false)

                Text("点纸面画两笔，或右上角贴照片")
                    .grugText(.caption)
                    .foregroundStyle(palette.soft.opacity(0.76))
            }
            .frame(maxWidth: .infinity)
            .frame(height: stageHeight)
            .contentShape(Rectangle())
        }
        .buttonStyle(.grugPress)
        .accessibilityLabel("空白手帐画布，轻点开始涂鸦，或点击右上角贴照片")
    }

    private func enterDoodling() {
        if isEditingNote { commitNote() }
        let apply = {
            isDraggingPhoto = false
            canUndoDoodle = false
            isDoodling = true
        }
        if reduceMotion {
            apply()
        } else {
            withAnimation(stageModeSpring) {
                apply()
            }
        }
        if preferences.hapticsEnabled {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
        }
    }

    private func finishDoodling() {
        doodleSyncTask?.cancel()
        doodleSyncTask = nil

        let apply = {
            isDraggingPhoto = false
            isDoodling = false
        }
        if reduceMotion {
            apply()
        } else {
            withAnimation(stageModeSpring) {
                apply()
            }
        }

        if isViewingToday {
            WidgetDoodleCache.sync(drawing: activeDrawing, dayNumber: activeDayNumber)
        }
        let repo = WisdomRepository(context: modelContext, daily: daily)
        repo.syncCalendarIndex()
        reloadHistoryStrip()

        if hasDoodle {
            triggerStageSparkle()
            if preferences.hapticsEnabled {
                UIImpactFeedbackGenerator(style: .soft).impactOccurred()
            }
        } else if preferences.hapticsEnabled {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
        }
    }

    // MARK: - 3. 中部纯净语录 + 极简落款「小石记 M.d」+ 无框手写随感

    private var wisdomAndNoteBlock: some View {
        VStack(alignment: .leading, spacing: 14) {
            SketchUnderline(seed: 6.4)
                .stroke(
                    palette.ink.opacity(0.14),
                    style: StrokeStyle(lineWidth: 1.15, lineCap: .round)
                )
                .frame(width: 72, height: 3)
                .padding(.bottom, 2)

            VStack(alignment: .leading, spacing: 8) {
                Text(activeWisdom.text)
                    .font(GrugFont.statementFont(for: activeWisdom.text))
                    .lineSpacing(GrugFont.lineSpacing(for: statementRole))
                    .tracking(GrugFont.tracking(for: statementRole))
                    .foregroundStyle(palette.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentTransition(.opacity)

                if let gloss = activeWisdom.gloss, !gloss.isEmpty {
                    Text(gloss)
                        .grugText(.body)
                        .foregroundStyle(palette.ink.opacity(0.68))
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentTransition(.opacity)
                }
            }
            .contentShape(Rectangle())
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            .accessibilityHint("长按可抄下来、听朗读或做成分享卡片")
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
                    openShareSheet()
                } label: {
                    Label("做成分享卡片", systemImage: "square.and.arrow.up")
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

            // 方案 B 极简纯手写落款：「《出处》 · 小石记 M.d」或「小石记 M.d」
            Text(signatureLine)
                .font(GrugFont.caption)
                .foregroundStyle(palette.soft.opacity(0.88))
                .rotationEffect(.degrees(Self.dateTiltDegrees(forDayNumber: activeDayNumber) * 0.7))

            // 极简无框手写随感区
            noteSection
                .padding(.top, 2)
        }
    }

    private var signatureLine: String {
        let base = "小石记 \(Self.dotDate(selectedDate))"
        if let source = activeWisdom.source, !source.isEmpty {
            return "\(source) · \(base)"
        }
        return base
    }

    private var noteSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            if isEditingNote {
                VStack(alignment: .leading, spacing: 6) {
                    TextField(notePlaceholder, text: $noteDraft, axis: .vertical)
                        .lineLimit(1...6)
                        .grugText(.note)
                        .foregroundStyle(palette.ink)
                        .focused($noteFocused)
                        .submitLabel(.done)
                        .onSubmit { commitNote() }

                    HStack(spacing: 10) {
                        SketchUnderline(seed: 5.1)
                            .stroke(palette.ink.opacity(0.28), style: StrokeStyle(lineWidth: 1.4, lineCap: .round))
                            .frame(height: 4)

                        Button("完成") {
                            commitNote()
                        }
                        .font(GrugFont.label)
                        .foregroundStyle(palette.seal)
                        .frame(minWidth: 44, minHeight: 36, alignment: .trailing)
                        .contentShape(Rectangle())
                        .buttonStyle(.grugPress)
                    }
                }
            } else {
                Button {
                    beginEditingNote()
                } label: {
                    Text(displayNote.isEmpty ? notePlaceholder : displayNote)
                        .grugText(.note)
                        .foregroundStyle(displayNote.isEmpty ? palette.soft.opacity(0.52) : palette.ink.opacity(0.88))
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, minHeight: 36, alignment: .leading)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.grugPress)
                .accessibilityLabel(displayNote.isEmpty ? "记事空白，轻点写一句今天的记事" : "今日记事：\(displayNote)，轻点编辑")
            }
        }
    }

    private func beginEditingNote() {
        isDoodling = false
        isDraggingPhoto = false
        noteDraft = activeRecord?.noteText ?? ""
        if reduceMotion {
            isEditingNote = true
        } else {
            withAnimation(.easeInOut(duration: 0.34)) { isEditingNote = true }
        }
        noteFocused = true
    }

    private func commitNote() {
        let trimmed = noteDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        let hadExistingRecord = activeRecord != nil
        if !trimmed.isEmpty || hadExistingRecord {
            if let target = ensureActiveRecord() {
                let repo = WisdomRepository(context: modelContext, daily: daily)
                repo.setNote(trimmed, on: target)
                reloadHistoryStrip()
                NotificationCenter.default.post(name: .shelfNeedsReload, object: nil)
            }
        }
        if reduceMotion {
            isEditingNote = false
        } else {
            withAnimation(.easeInOut(duration: 0.34)) { isEditingNote = false }
        }
        noteFocused = false
    }

    // MARK: - 4. 底部 Menu Bar = Grug 横向手绘日历条（流体波浪框滑移 + 每日随机手绘小图标 + 纯手写日期数字）

    private var bottomCalendarBar: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(alignment: .bottom, spacing: 12) {
                    // 最左侧「更早」手绘翻页槽：按 30 天增量展开更早历史，不限 30 天
                    if historyWindowDays < 3650 {
                        earlierHistorySlot(proxy: proxy)
                            .id("earlier-slot")
                    }

                    // 历史至今日日期序列
                    ForEach(recentStrip) { item in
                        calendarBarItem(item)
                            .id(item.dayNumber)
                    }

                    // 最右侧明日等待槽（慢速日出 + 四行叠字）
                    tomorrowWaitingSlot
                        .id("tomorrow-slot")
                }
                .frame(height: 86, alignment: .bottom)
                .animation(reduceMotion ? .none : stripSwitchSpring, value: activeDayNumber)
                .animation(
                    reduceMotion ? .none : .spring(response: 0.36, dampingFraction: 0.62),
                    value: stripPulseDay
                )
                .padding(.horizontal, Metrics.pagePadding)
                .padding(.top, 12)
                .padding(.bottom, 8)
            }
            .frame(height: 106)
            .onAppear {
                proxy.scrollTo(activeDayNumber, anchor: .center)
            }
            .onChange(of: activeDayNumber) { _, newDay in
                if reduceMotion {
                    proxy.scrollTo(newDay, anchor: .center)
                } else {
                    withAnimation(stripSwitchSpring) {
                        proxy.scrollTo(newDay, anchor: .center)
                    }
                }
            }
            .onChange(of: recentStrip.count) { oldCount, newCount in
                // 仅在首次填充日历条时居中滚动至当日，避免点击「更早」展开时被拉回今天
                guard oldCount == 0, newCount > 0 else { return }
                let targetDay = activeDayNumber
                Task { @MainActor in
                    await Task.yield()
                    proxy.scrollTo(targetDay, anchor: .center)
                }
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: 106)
        .background(
            LinearGradient(
                colors: [
                    palette.background.opacity(0.0),
                    palette.background.opacity(0.90),
                    palette.background.opacity(0.98)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea(edges: .bottom)
            .allowsHitTesting(false)
        )
        .accessibilityElement(children: .contain)
        .accessibilityLabel("底部手绘日历条")
    }

    private func earlierHistorySlot(proxy: ScrollViewProxy) -> some View {
        Button {
            let anchorDay = recentStrip.first?.dayNumber
            historyWindowDays = min(3650, historyWindowDays + 30)
            reloadHistoryStrip()
            if preferences.hapticsEnabled {
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
            }
            if let anchorDay {
                if reduceMotion {
                    proxy.scrollTo(anchorDay, anchor: .trailing)
                } else {
                    withAnimation(stripSwitchSpring) {
                        proxy.scrollTo(anchorDay, anchor: .trailing)
                    }
                }
            }
        } label: {
            VStack(spacing: 6) {
                ZStack {
                    SketchFrame(wobble: 1.2, seed: 4.9)
                        .stroke(
                            palette.ink.opacity(0.28),
                            style: StrokeStyle(lineWidth: 1.3, lineCap: .round, lineJoin: .round, dash: [4, 3])
                        )
                        .frame(width: 34, height: 34)
                    GrugIcon(.history, size: 16, lineWidth: 1.55)
                        .foregroundStyle(palette.soft.opacity(0.84))
                }
                .frame(width: 38, height: 38)

                Text("更早")
                    .font(GrugFont.micro)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                    .foregroundStyle(palette.soft.opacity(0.82))
            }
            .frame(width: 46, height: 82)
            .contentShape(Rectangle())
        }
        .buttonStyle(.grugPress)
        .accessibilityLabel("展开更早 30 天的手帐记录")
    }

    private func calendarBarItem(_ item: CalendarStripDay) -> some View {
        let isSelected = item.dayNumber == activeDayNumber
        let isPulsing = !reduceMotion && stripPulseDay == item.dayNumber

        return Button {
            if isSelected {
                openShareSheet()
            } else {
                selectJournalDate(item.date)
            }
        } label: {
            ZStack {
                // 未选中态：每日随机不重样手绘小图标 + 内容手绘小墨点 + 微倾纯手写 M.d 日期
                VStack(spacing: 6) {
                    ZStack(alignment: .topTrailing) {
                        GrugDailyDoodleIcon(dayNumber: item.dayNumber, size: 20, lineWidth: 1.65)
                            .foregroundStyle(
                                palette.ink.opacity(item.hasAnyContent ? 0.92 : 0.60)
                            )
                            .rotationEffect(.degrees(GrugDailyDoodleKind.tiltDegrees(forDayNumber: item.dayNumber)))

                        if item.hasAnyContent {
                            SketchCircle(wobble: 0.45, seed: CGFloat(item.dayNumber % 17) + 1.1)
                                .fill(item.hasPhotos ? palette.seal : palette.ink)
                                .frame(width: 6, height: 6)
                                .offset(x: 5, y: -2)
                        }
                    }
                    .frame(width: 38, height: 38)

                    Text(Self.dotDate(item.date))
                        .font(GrugFont.micro)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                        .foregroundStyle(
                            palette.ink.opacity(item.hasAnyContent ? 0.88 : 0.64)
                        )
                        .rotationEffect(.degrees(Self.dateTiltDegrees(forDayNumber: item.dayNumber)))
                }
                .scaleEffect(isSelected ? 0.76 : 1.0)
                .opacity(isSelected ? 0 : 1)
                .allowsHitTesting(false)

                // 选中态：居中分享箭头 + 底部手绘微笑弧线
                VStack(spacing: 11) {
                    GrugIcon(.share, size: 21, lineWidth: 2.0)
                        .foregroundStyle(palette.ink)

                    SketchSmileArcShape()
                        .stroke(
                            palette.ink.opacity(0.92),
                            style: StrokeStyle(lineWidth: 1.9, lineCap: .round)
                        )
                        .frame(width: 24, height: 8)
                }
                .padding(.top, 2)
                .scaleEffect(isSelected ? (isPulsing ? 1.07 : 1.0) : 0.72)
                .opacity(isSelected ? 1 : 0)
                .allowsHitTesting(false)
            }
            .frame(width: isSelected ? 54 : 46, height: 82)
            .background {
                if isSelected {
                    ZStack {
                        SketchWavyCapsule()
                            .fill(palette.background.opacity(0.38))

                        SketchWavyCapsule()
                            .stroke(
                                palette.ink,
                                style: StrokeStyle(lineWidth: 2.1, lineCap: .round, lineJoin: .round)
                            )
                    }
                    .matchedGeometryEffect(id: "activeDayCapsule", in: stripNamespace)
                    .scaleEffect(isPulsing ? 1.045 : 1.0)
                }
            }
            .offset(y: isSelected && !reduceMotion ? (isPulsing ? -3.0 : -1.0) : 0)
            .contentShape(Rectangle())
        }
        .buttonStyle(.grugPress)
        .zIndex(isSelected ? 1 : 0)
        .accessibilityLabel(
            isSelected
                ? "\(DateLabels.day(item.date))，当前选中，轻点做成分享卡片"
                : "\(DateLabels.day(item.date))\(item.hasAnyContent ? "，留有手帐记录" : "")"
        )
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var tomorrowWaitingSlot: some View {
        Button {
            if preferences.hapticsEnabled {
                UIImpactFeedbackGenerator(style: .soft).impactOccurred()
            }
            showToast("明天太阳升起，新的一页会来", icon: .sunrise)
        } label: {
            VStack(spacing: 2) {
                GrugLottieView(
                    .sunrise,
                    loopMode: .loop,
                    speed: 0.68,
                    tintColor: palette.soft.opacity(0.65),
                    isPaused: isDoodling || isDraggingPhoto
                )
                .frame(width: 24, height: 14)
                .allowsHitTesting(false)

                Text("明天\n日出\n再见\n小石")
                    .font(GrugFont.micro)
                    .lineSpacing(1.5)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(palette.soft.opacity(0.82))
            }
            .frame(width: 48, height: 82)
            .contentShape(Rectangle())
        }
        .buttonStyle(.grugPress)
        .accessibilityLabel("明天日出再见小石")
    }

    // MARK: - 分享卡片内容

    private var shareContent: ShareCardContent {
        let loadedPhotos: [UIImage] = activePhotoFilenames.prefix(3).compactMap { filename in
            JournalPhotoStore.loadImage(filename: filename, dayNumber: activeDayNumber)
        }
        return ShareCardContent(
            wisdomText: activeWisdom.text,
            wisdomGloss: activeWisdom.gloss,
            wisdomSource: activeWisdom.source,
            themeTitle: "",
            dateLine: DateLabels.fullDay(selectedDate),
            noteText: displayNote,
            drawing: activeDrawing,
            photoImage: loadedPhotos.first,
            photoImages: loadedPhotos,
            photoCount: activePhotoFilenames.count
        )
    }

    // MARK: - 交互动作

    private func openShareSheet() {
        flushPendingDoodleSyncIfNeeded()
        if isEditingNote { commitNote() }
        isDoodling = false
        isDraggingPhoto = false
        showShareSheet = true
    }

    private func copyActiveWisdom() {
        var lines: [String] = [activeWisdom.text]
        if let gloss = activeWisdom.gloss, !gloss.isEmpty {
            lines.append(gloss)
        }
        if let source = activeWisdom.source, !source.isEmpty {
            lines.append("—— \(source)")
        }
        UIPasteboard.general.string = lines.joined(separator: "\n")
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
            withAnimation(slowPanelSpring) {
                toast = next
            }
        }
        toastTask?.cancel()
        toastTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(2.4))
            guard !Task.isCancelled else { return }
            if reduceMotion {
                toast = nil
            } else {
                withAnimation(.easeOut(duration: 0.38)) {
                    toast = nil
                }
            }
        }
    }

    private func triggerStageSparkle() {
        stageSparkleTrigger &+= 1
        showStageSparkle = true
        stageSparkleTask?.cancel()
        stageSparkleTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(1250))
            guard !Task.isCancelled else { return }
            showStageSparkle = false
        }
    }

    private func scheduleDoodleSideEffectsSync(dayNumber: Int) {
        doodleSyncTask?.cancel()
        doodleSyncTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(250))
            guard !Task.isCancelled else { return }
            doodleSyncTask = nil
            let repo = WisdomRepository(context: modelContext, daily: daily)
            repo.syncCalendarIndex()
            if dayNumber == activeDayNumber && dayNumber == todayDayNumber {
                WidgetDoodleCache.sync(drawing: activeDrawing, dayNumber: dayNumber)
            }
            reloadHistoryStrip()
        }
    }

    private func flushPendingDoodleSyncIfNeeded() {
        guard doodleSyncTask != nil else { return }
        doodleSyncTask?.cancel()
        doodleSyncTask = nil
        let repo = WisdomRepository(context: modelContext, daily: daily)
        repo.syncCalendarIndex()
        if isViewingToday {
            WidgetDoodleCache.sync(drawing: activeDrawing, dayNumber: activeDayNumber)
        }
        reloadHistoryStrip()
    }

    /// 统一同步今日的照片、涂鸦与日历索引至桌面小组件（启动、切后台与回前台时兜底执行）。
    private func syncTodayWidgets() {
        let repo = WisdomRepository(context: modelContext, daily: daily)
        let todayNum = todayDayNumber
        if isViewingToday {
            WidgetPhotoCache.sync(filenames: activePhotoFilenames, dayNumber: todayNum)
            WidgetDoodleCache.sync(drawing: activeDrawing, dayNumber: todayNum)
        } else if let todayRecord = repo.record(forDay: todayNum) {
            WidgetPhotoCache.sync(filenames: todayRecord.photoFilenames, dayNumber: todayNum)
            WidgetDoodleCache.sync(drawing: todayRecord.drawing ?? PKDrawing(), dayNumber: todayNum)
        }
        repo.syncCalendarIndex()
    }

    private func scheduleStripPulseRelease(for dayNumber: Int) {
        stripPulseTask?.cancel()
        stripPulseTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(140))
            guard !Task.isCancelled else { return }
            withAnimation(.spring(response: 0.36, dampingFraction: 0.62)) {
                if stripPulseDay == dayNumber {
                    stripPulseDay = nil
                }
            }
        }
    }

    private func cancelTransientTasks() {
        toastTask?.cancel()
        toastTask = nil
        stageSparkleTask?.cancel()
        stageSparkleTask = nil
        photoImportTask?.cancel()
        photoImportTask = nil
        stripPulseTask?.cancel()
        stripPulseTask = nil
        doodleSyncTask?.cancel()
        doodleSyncTask = nil
    }

    // MARK: - 照片增删、拍照与排序

    private func openCameraForPhoto() {
        if isEditingNote { commitNote() }
        Task { @MainActor in
            switch await CameraAccessHelper.requestAccessIfNeeded() {
            case .authorized:
                showCameraPicker = true
            case .unavailable:
                showToast("当前设备暂时打不开相机，试试从相册选图吧。", icon: .photo, isError: true)
            case .denied:
                showToast("请在系统设置里允许「小石记」使用相机，或从相册选图。", icon: .photo, isError: true)
            }
        }
    }

    private func addPhotoDataList(_ dataList: [Data]) {
        guard !dataList.isEmpty else { return }
        if isEditingNote { commitNote() }
        guard let record = ensureActiveRecord() else {
            errorText = "没能存下照片，稍后再试。"
            return
        }

        let targetDay = record.dayNumber
        Task { @MainActor in
            var savedFilenames: [String] = []
            savedFilenames.reserveCapacity(dataList.count)
            for data in dataList {
                if let filename = await JournalPhotoStore.saveAsync(imageData: data, dayNumber: targetDay) {
                    savedFilenames.append(filename)
                }
            }

            guard !savedFilenames.isEmpty else {
                showToast("这张图片没读出来，换一张试试。", icon: .close, isError: true)
                return
            }

            let repo = WisdomRepository(context: modelContext, daily: daily)
            guard let targetRecord = repo.record(forDay: targetDay) ?? (activeDayNumber == targetDay ? ensureActiveRecord() : nil) else {
                return
            }

            for filename in savedFilenames {
                repo.addPhoto(filename: filename, to: targetRecord, syncCalendar: false)
            }
            repo.syncCalendarIndex()

            let updatedFilenames = targetRecord.photoFilenames
            if targetDay == todayDayNumber {
                WidgetPhotoCache.sync(filenames: updatedFilenames, dayNumber: targetDay)
            }

            if activeDayNumber == targetDay {
                let apply = {
                    isDoodling = false
                    isDraggingPhoto = false
                    activePhotoFilenames = updatedFilenames
                }
                if reduceMotion {
                    apply()
                } else {
                    withAnimation(slowPanelSpring) {
                        apply()
                    }
                }
                triggerStageSparkle()
            }

            reloadHistoryStrip()
            if preferences.hapticsEnabled {
                UIImpactFeedbackGenerator(style: .soft).impactOccurred()
            }
        }
    }

    private func removePhoto(filename: String) {
        JournalPhotoStore.delete(filename: filename, dayNumber: activeDayNumber)
        let repo = WisdomRepository(context: modelContext, daily: daily)
        if let record = activeRecord {
            repo.removePhoto(filename: filename, from: record, syncCalendar: false)
            repo.syncCalendarIndex()
            let updated = record.photoFilenames
            if record.dayNumber == todayDayNumber {
                WidgetPhotoCache.sync(filenames: updated, dayNumber: record.dayNumber)
            }
            let apply = {
                if updated.isEmpty {
                    isDraggingPhoto = false
                }
                activePhotoFilenames = updated
            }
            if reduceMotion {
                apply()
            } else {
                withAnimation(.easeInOut(duration: 0.42)) { apply() }
            }
        }
        reloadHistoryStrip()
    }

    private func reorderPhotos(_ filenames: [String]) {
        let repo = WisdomRepository(context: modelContext, daily: daily)
        if let record = activeRecord {
            repo.reorderPhotos(filenames, on: record, syncCalendar: false)
            if record.dayNumber == todayDayNumber {
                WidgetPhotoCache.sync(filenames: filenames, dayNumber: record.dayNumber)
            }
        }
        activePhotoFilenames = filenames
    }

    // MARK: - 日期切换与数据加载

    private func bootstrapTodayIfNeeded() {
        let now = Date()
        let currentDay = daily.dayNumber(of: now)
        if lastLoadedDayNumber == nil {
            selectJournalDate(now, logIfToday: true, animated: false)
            lastLoadedDayNumber = currentDay
        } else if recentStrip.isEmpty {
            reloadHistoryStrip()
        }
    }

    private func handleForegroundRefresh() {
        let now = Date()
        let currentDay = daily.dayNumber(of: now)
        if lastLoadedDayNumber != currentDay {
            lastLoadedDayNumber = currentDay
            selectJournalDate(now, logIfToday: true)
        } else {
            reloadHistoryStrip()
        }
    }

    private func ensureActiveRecord() -> WisdomRecord? {
        if let activeRecord, activeRecord.dayNumber == activeDayNumber {
            return activeRecord
        }
        let repo = WisdomRepository(context: modelContext, daily: daily)
        let created: WisdomRecord
        if isViewingToday {
            created = repo.openToday(now: Date())
        } else {
            created = repo.openPast(date: selectedDate)
        }
        activeRecord = created
        return created
    }

    private func selectJournalDate(_ date: Date, logIfToday: Bool = false, animated: Bool = true) {
        let calendar = daily.calendar
        let normalized = calendar.startOfDay(for: date)
        let todayStart = calendar.startOfDay(for: Date())
        // 不允许选未来日期
        let clamped = normalized > todayStart ? todayStart : normalized
        let targetDayNumber = daily.dayNumber(of: clamped)
        let previousDayNumber = activeDayNumber

        if targetDayNumber == previousDayNumber && lastLoadedDayNumber != nil && !logIfToday {
            if isEditingNote { commitNote() }
            if isDoodling { finishDoodling() }
            return
        }

        flushPendingDoodleSyncIfNeeded()
        if isEditingNote { commitNote() }
        if speaker.isSpeaking { speaker.stop() }

        let repo = WisdomRepository(context: modelContext, daily: daily)
        let fetchedRecord: WisdomRecord?
        if targetDayNumber == todayDayNumber {
            let todayRec = repo.openToday(now: Date())
            if logIfToday {
                repo.logReading(record: todayRec, startedAt: Date())
            }
            fetchedRecord = todayRec
        } else {
            fetchedRecord = repo.record(forDay: targetDayNumber)
        }

        let nextDrawing = fetchedRecord?.drawing ?? PKDrawing()
        let nextPhotos = fetchedRecord?.photoFilenames ?? []
        let nextNote = fetchedRecord?.noteText ?? ""

        let needsStripReload = recentStrip.isEmpty
            || !recentStrip.contains(where: { $0.dayNumber == targetDayNumber })
            || (recentStrip.count > historyWindowDays && targetDayNumber != recentStrip.first?.dayNumber)
        let refreshedStrip = needsStripReload
            ? buildHistoryStrip(
                activeDay: targetDayNumber,
                activeDate: clamped,
                activeRecordOverride: fetchedRecord
            )
            : nil

        // 先确定翻页方向（切向更新日期 +1，切向更早日期 -1），再统一驱动弹簧转场
        if targetDayNumber != previousDayNumber {
            pageDirection = targetDayNumber > previousDayNumber ? 1 : -1
        }

        let shouldAnimate = animated && !reduceMotion
        let update = {
            if isDoodling { isDoodling = false }
            if isDraggingPhoto { isDraggingPhoto = false }
            if canUndoDoodle { canUndoDoodle = false }
            selectedDate = clamped
            activeRecord = fetchedRecord
            activeDrawing = nextDrawing
            doodleRevision &+= 1
            activePhotoFilenames = nextPhotos
            noteDraft = nextNote
            errorText = nil
            if let refreshedStrip, refreshedStrip != recentStrip {
                recentStrip = refreshedStrip
            }
            if shouldAnimate {
                stripPulseDay = targetDayNumber
            } else {
                stripPulseDay = nil
            }
        }

        if shouldAnimate {
            withAnimation(stripSwitchSpring) {
                update()
            }
            scheduleStripPulseRelease(for: targetDayNumber)
        } else {
            update()
        }

        if preferences.hapticsEnabled && animated {
            let feedback = UISelectionFeedbackGenerator()
            feedback.prepare()
            feedback.selectionChanged()
        }

        if logIfToday {
            if targetDayNumber == todayDayNumber {
                WidgetPhotoCache.sync(filenames: nextPhotos, dayNumber: targetDayNumber)
                WidgetDoodleCache.sync(drawing: nextDrawing, dayNumber: targetDayNumber)
            }
            repo.syncCalendarIndex()
        }
    }

    private func reloadHistoryStrip() {
        let items = buildHistoryStrip(
            activeDay: activeDayNumber,
            activeDate: selectedDate,
            activeRecordOverride: activeRecord
        )
        if recentStrip != items {
            recentStrip = items
        }
    }

    private func buildHistoryStrip(
        activeDay: Int,
        activeDate: Date,
        activeRecordOverride: WisdomRecord?
    ) -> [CalendarStripDay] {
        let calendar = daily.calendar
        let todayStart = calendar.startOfDay(for: Date())
        let windowDays = max(30, historyWindowDays)
        let cutoff = calendar.date(byAdding: .day, value: -(windowDays + 1), to: todayStart) ?? todayStart
        let descriptor = FetchDescriptor<WisdomRecord>(
            predicate: #Predicate { $0.day >= cutoff }
        )
        let fetched = (try? modelContext.fetch(descriptor)) ?? []
        let byDay = Dictionary(
            fetched.map { ($0.dayNumber, $0) },
            uniquingKeysWith: { _, latest in latest }
        )

        var items: [CalendarStripDay] = (-(windowDays - 1)...0).compactMap { offset in
            guard let date = calendar.date(byAdding: .day, value: offset, to: todayStart) else { return nil }
            let dayNum = daily.dayNumber(of: date)
            let record = byDay[dayNum]
            return makeStripDay(dayNumber: dayNum, date: date, record: record)
        }

        // 若当前选中了窗口更早之前的某天，也把该天插在条头，确保底部中央始终呈现当前日的大波浪分享框
        if !items.contains(where: { $0.dayNumber == activeDay }) {
            let olderRecord = activeRecordOverride
                ?? WisdomRepository(context: modelContext, daily: daily).record(forDay: activeDay)
            items.insert(makeStripDay(dayNumber: activeDay, date: activeDate, record: olderRecord), at: 0)
        }

        return items
    }

    private func makeStripDay(dayNumber: Int, date: Date, record: WisdomRecord?) -> CalendarStripDay {
        let hasNote = !(record?.noteText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true)
        let hasDoodle = (record?.strokeCount ?? 0) > 0
        let hasPhotos = record?.hasPhotos ?? false
        return CalendarStripDay(
            dayNumber: dayNumber,
            date: date,
            hasNote: hasNote,
            hasDoodle: hasDoodle,
            hasPhotos: hasPhotos
        )
    }

    /// 每次回前台，若每日提醒开着就把未来 14 天重排一次，不弹窗要权限。
    private func syncRemindersIfEnabled() async {
        guard preferences.reminderEnabled else { return }
        await reminderScheduler.refreshPermission()
        guard reminderScheduler.permission == .authorized else { return }
        await reminderScheduler.reschedule(enabled: true, minutes: preferences.reminderMinutes)
    }

    /// Grug 风格极简点分日期：`M.d`（如 `12.27`）。
    private static func dotDate(_ date: Date) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = Calendar.autoupdatingCurrent.timeZone
        let parts = calendar.dateComponents([.month, .day], from: date)
        let month = parts.month ?? 1
        let day = parts.day ?? 1
        return "\(month).\(day)"
    }

    /// 给手写日期数字赋予极微妙的自然纸面倾角（-1.8° ... +1.8°），强化手绘质感。
    private static func dateTiltDegrees(forDayNumber dayNumber: Int) -> Double {
        sin(Double(dayNumber) * 1.913 + 0.47) * 1.8
    }
}

// MARK: - 轻提示状态、手绘微笑弧线与底部日历条模型

private struct GrugToastState: Equatable, Sendable {
    let id = UUID()
    let message: String
    let icon: GrugIconKind
    let isError: Bool
}

/// 底部选中日大波浪框内的小手绘微笑弧线（复刻 Grug 截图细节）。
private struct SketchSmileArcShape: Shape, Sendable {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        guard rect.width > 4, rect.height > 2 else { return p }
        p.move(to: CGPoint(x: rect.minX + 1.0, y: rect.minY + rect.height * 0.22))
        p.addQuadCurve(
            to: CGPoint(x: rect.maxX - 1.0, y: rect.minY + rect.height * 0.16),
            control: CGPoint(x: rect.midX + 0.6, y: rect.maxY + 0.8)
        )
        return p
    }
}

private struct CalendarStripDay: Identifiable, Equatable, Sendable {
    let dayNumber: Int
    let date: Date
    let hasNote: Bool
    let hasDoodle: Bool
    let hasPhotos: Bool

    var id: Int { dayNumber }
    var hasAnyContent: Bool { hasNote || hasDoodle || hasPhotos }
}

// MARK: - 兼容保留（供 StoneDetailView.swift 保持编译，主屏不再渲染任何分类标签）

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

#Preview {
    TodayScreen()
        .environment(PreferencesStore(defaults: UserDefaults(suiteName: "preview") ?? .standard))
        .modelContainer(XiaoShiJiModelContainer.preview)
}
