//
//  PhotoStackView.swift
//  小石记 · XiaoShiJi
//
//  手帐实体照片堆组件：
//  - 最多展示顶层 4 张微倾堆叠的拍立得照片（确定性倾角序列 0° / -5.5° / +4.5° / -3° +
//    错位偏移 + 柔和纸面投影 + 手绘 SketchFrame 纸框 + 顶部半透明 SketchTape 和纸胶带）；
//  - 轻点或轻滑顶层照片，顶层拍立得弹性飞偏并切至堆底（调用 onCycleOrder），配轻触觉反馈；
//  - 右下角极简手写张数标（如 1/3）、原生 PhotosPicker 继续叠图、展开大图拍立得与删除确认；
//  - 空状态退化为轻盈的手绘虚线小入口，不喧宾夺主。
//

import SwiftUI
import PhotosUI
import UIKit

@MainActor
public struct PhotoStackView: View {

    public let dayNumber: Int
    public let filenames: [String]
    public let palette: SurfacePalette
    public let onAddPhotos: @MainActor ([Data]) -> Void
    public let onRemovePhoto: @MainActor (String) -> Void
    public let onCycleOrder: @MainActor ([String]) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var loadedImages: [String: UIImage] = [:]
    @State private var pickerItems: [PhotosPickerItem] = []
    @State private var isLoadingPicker = false

    // 顶层拍立得交互物理状态
    @State private var dragOffset: CGSize = .zero
    @State private var flyOutOffset: CGSize = .zero
    @State private var flyOutRotation: Double = 0
    @State private var flyOutOpacity: Double = 1.0
    @State private var isCycling = false
    @State private var cycleTask: Task<Void, Never>?
    @State private var pickerLoadTask: Task<Void, Never>?

    // 当前看到的是第几张（用于手写 1/3 计数）
    @State private var cycleStep: Int = 0
    @State private var showingViewer = false
    @State private var viewerInitialFilename: String?

    private static let maxVisibleCount = 4
    private static let layerAngles: [Double] = [0.0, -5.5, 4.5, -3.0]
    private static let layerOffsets: [CGSize] = [
        CGSize(width: 0, height: 0),
        CGSize(width: -7, height: 5),
        CGSize(width: 8, height: 9),
        CGSize(width: -5, height: 13)
    ]
    private static let layerScales: [CGFloat] = [1.0, 0.968, 0.936, 0.904]

    public init(
        dayNumber: Int,
        filenames: [String],
        palette: SurfacePalette,
        onAddPhotos: @escaping @MainActor ([Data]) -> Void,
        onRemovePhoto: @escaping @MainActor (String) -> Void,
        onCycleOrder: @escaping @MainActor ([String]) -> Void
    ) {
        self.dayNumber = dayNumber
        self.filenames = filenames
        self.palette = palette
        self.onAddPhotos = onAddPhotos
        self.onRemovePhoto = onRemovePhoto
        self.onCycleOrder = onCycleOrder
    }

    private var visibleFilenames: [String] {
        Array(filenames.prefix(Self.maxVisibleCount))
    }

    private var currentDisplayNumber: Int {
        guard !filenames.isEmpty else { return 0 }
        return (cycleStep % filenames.count) + 1
    }

    private var polaroidPaperColor: Color {
        palette.isDark ? Color(hex: 0xEFEAE0) : Color(hex: 0xFFFDF8)
    }

    private var polaroidBorderInk: Color {
        palette.isDark ? Color(hex: 0x2A2622).opacity(0.32) : palette.ink.opacity(0.28)
    }

    // MARK: - 主体视图

    public var body: some View {
        Group {
            if filenames.isEmpty {
                emptyEntryView
            } else {
                stackedStageView
            }
        }
        .onAppear {
            syncImages()
        }
        .onChange(of: filenames) { oldValue, newValue in
            if oldValue.count != newValue.count {
                cycleStep = 0
            }
            syncImages()
        }
        .onChange(of: dayNumber) { _, _ in
            cycleStep = 0
            dragOffset = .zero
            flyOutOffset = .zero
            flyOutRotation = 0
            flyOutOpacity = 1.0
            isCycling = false
            syncImages()
        }
        .onChange(of: pickerItems) { _, newItems in
            guard !newItems.isEmpty else { return }
            loadPickedPhotos(newItems)
        }
        .onDisappear {
            cycleTask?.cancel()
            cycleTask = nil
            pickerLoadTask?.cancel()
            pickerLoadTask = nil
        }
        .sheet(isPresented: $showingViewer) {
            PhotoStackViewerSheet(
                dayNumber: dayNumber,
                filenames: filenames,
                initialFilename: viewerInitialFilename ?? filenames.first,
                palette: palette,
                loadedImages: loadedImages,
                onRemovePhoto: { removed in
                    onRemovePhoto(removed)
                }
            )
        }
    }

    // MARK: - 空状态轻盈手绘入口

    private var emptyEntryView: some View {
        PhotosPicker(
            selection: $pickerItems,
            maxSelectionCount: 6,
            matching: .images
        ) {
            HStack(spacing: 10) {
                if isLoadingPicker {
                    GrugLottieView(.loading, loopMode: .loop, tintColor: palette.ink)
                        .frame(width: 20, height: 20)
                } else {
                    GrugIcon(.photo, size: 17, lineWidth: 1.55)
                        .foregroundStyle(palette.soft)
                }

                Text(isLoadingPicker ? "正在整理照片…" : "贴一张今日照片")
                    .grugText(.caption)
                    .foregroundStyle(palette.soft)

                Spacer(minLength: 0)

                Text("+")
                    .font(GrugFont.fixed(size: 16))
                    .foregroundStyle(palette.soft.opacity(0.8))
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 13)
            .frame(maxWidth: .infinity, minHeight: 48)
            .background(
                SketchFrame(wobble: 1.7, seed: 3.4)
                    .fill(palette.card.opacity(0.32))
            )
            .overlay(
                SketchFrame(wobble: 1.7, seed: 3.4)
                    .stroke(
                        palette.ink.opacity(0.30),
                        style: StrokeStyle(
                            lineWidth: 1.35,
                            lineCap: .round,
                            lineJoin: .round,
                            dash: [5, 5]
                        )
                    )
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.grugPress)
        .accessibilityLabel("贴一张今日照片")
    }

    // MARK: - 堆叠拍立得舞台

    private var stackedStageView: some View {
        VStack(spacing: 10) {
            ZStack {
                ForEach(Array(visibleFilenames.enumerated().reversed()), id: \.element) { index, filename in
                    let isTop = index == 0
                    let cardSeed = Self.stableSeed(for: filename)
                    let baseAngle = Self.layerAngles[min(index, Self.layerAngles.count - 1)]
                    let jitterAngle = isTop ? 0.0 : Self.microTilt(for: filename)
                    let baseOffset = Self.layerOffsets[min(index, Self.layerOffsets.count - 1)]
                    let scale = Self.layerScales[min(index, Self.layerScales.count - 1)]

                    polaroidCard(
                        filename: filename,
                        image: loadedImages[filename],
                        seed: cardSeed,
                        showsTape: isTop || index == 1,
                        isTop: isTop
                    )
                    .scaleEffect(scale)
                    .rotationEffect(
                        .degrees(
                            baseAngle
                                + jitterAngle
                                + (isTop ? Double(dragOffset.width / 17.0) + flyOutRotation : 0)
                        )
                    )
                    .offset(
                        x: baseOffset.width + (isTop ? dragOffset.width + flyOutOffset.width : 0),
                        y: baseOffset.height + (isTop ? dragOffset.height * 0.35 + flyOutOffset.height : 0)
                    )
                    .opacity(isTop ? flyOutOpacity : max(0.84, 1.0 - Double(index) * 0.04))
                    .zIndex(Double(Self.maxVisibleCount - index))
                    .allowsHitTesting(isTop)
                    .gesture(isTop ? topCardDragGesture : nil)
                    .onTapGesture {
                        guard isTop else { return }
                        if filenames.count > 1 {
                            cycleTopCard(direction: 1)
                        } else {
                            openViewer(for: filename)
                        }
                    }
                    .onLongPressGesture(minimumDuration: 0.42) {
                        guard isTop else { return }
                        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                        openViewer(for: filename)
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(
                        filenames.count > 1
                            ? "今日照片堆，第 \(currentDisplayNumber) 张，共 \(filenames.count) 张"
                            : "今日照片，共 1 张"
                    )
                    .accessibilityHint(
                        filenames.count > 1
                            ? "轻点或左右滑动翻下一张，长按查看大图或移除"
                            : "轻点查看大图或移除"
                    )
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: 236)
            .animation(
                reduceMotion
                    ? .easeOut(duration: 0.14)
                    : .spring(response: 0.38, dampingFraction: 0.76),
                value: filenames
            )

            cornerControlsRow
        }
    }

    // MARK: - 单张拍立得卡片 + 顶部手绘和纸胶带

    private func polaroidCard(
        filename: String,
        image: UIImage?,
        seed: CGFloat,
        showsTape: Bool,
        isTop: Bool
    ) -> some View {
        let cardWidth: CGFloat = 224
        let photoWidth: CGFloat = 202
        let photoHeight: CGFloat = 160

        return ZStack(alignment: .top) {
            VStack(spacing: 0) {
                Group {
                    if let image {
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFill()
                    } else {
                        ZStack {
                            palette.background.opacity(0.55)
                            GrugIcon(.photo, size: 26, lineWidth: 1.5)
                                .foregroundStyle(palette.soft.opacity(0.55))
                        }
                    }
                }
                .frame(width: photoWidth, height: photoHeight)
                .clipped()
                .clipShape(SketchFrame(wobble: 0.9, seed: seed + 1.1))
                .overlay(
                    SketchFrame(wobble: 0.9, seed: seed + 1.1)
                        .stroke(
                            polaroidBorderInk.opacity(0.6),
                            style: StrokeStyle(lineWidth: 0.9, lineCap: .round, lineJoin: .round)
                        )
                )
                .padding(.top, 11)
                .padding(.horizontal, 11)

                // 拍立得底部留白下巴
                HStack {
                    if isTop, filenames.count > 1 {
                        Text("轻点翻叠")
                            .font(GrugFont.fixed(size: 10.5))
                            .foregroundStyle(Color(hex: 0x6E665C).opacity(0.72))
                    }
                    Spacer(minLength: 0)
                    if isTop {
                        Text("\(currentDisplayNumber)/\(filenames.count)")
                            .font(GrugFont.fixed(size: 11).monospacedDigit())
                            .foregroundStyle(Color(hex: 0x5A534B).opacity(0.84))
                    }
                }
                .padding(.horizontal, 14)
                .frame(height: 28)
            }
            .frame(width: cardWidth)
            .background(
                SketchFrame(wobble: 1.75, seed: seed)
                    .fill(polaroidPaperColor)
            )
            .overlay(
                SketchFrame(wobble: 1.75, seed: seed)
                    .stroke(
                        polaroidBorderInk,
                        style: StrokeStyle(lineWidth: 1.25, lineCap: .round, lineJoin: .round)
                    )
            )
            .shadow(
                color: Color.black.opacity(palette.isDark ? (isTop ? 0.36 : 0.24) : (isTop ? 0.14 : 0.08)),
                radius: isTop ? 10 : 5,
                x: 0,
                y: isTop ? 6 : 3
            )

            // 顶部半透明手绘和纸胶带 SketchTape
            if showsTape {
                washiTapeView(seed: seed + 2.7, isTop: isTop)
                    .offset(x: isTop ? -4 : 18, y: -9)
                    .rotationEffect(.degrees(isTop ? -3.4 : 4.2))
            }
        }
    }

    private func washiTapeView(seed: CGFloat, isTop: Bool) -> some View {
        ZStack {
            SketchTape(teethCount: 5, seed: seed)
                .fill(palette.background.opacity(palette.isDark ? 0.26 : 0.42))
            SketchTape(teethCount: 5, seed: seed)
                .fill(palette.seal.opacity(isTop ? 0.24 : 0.16))
            SketchTape(teethCount: 5, seed: seed)
                .stroke(
                    palette.ink.opacity(isTop ? 0.24 : 0.14),
                    style: StrokeStyle(lineWidth: 0.9, lineCap: .round, lineJoin: .round)
                )
        }
        .frame(width: 68, height: 18)
        .allowsHitTesting(false)
    }

    // MARK: - 右下角极简手写操作条

    private var cornerControlsRow: some View {
        HStack(spacing: 8) {
            Spacer(minLength: 0)

            // 展开大图 / 删除单张入口
            Button {
                if let top = filenames.first {
                    openViewer(for: top)
                }
            } label: {
                HStack(spacing: 5) {
                    GrugIcon(.search, size: 13, lineWidth: 1.6)
                    Text("查看大图")
                        .grugText(.micro)
                }
                .foregroundStyle(palette.soft)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .frame(minHeight: 34)
                .background(
                    SketchFrame(wobble: 1.2, seed: 5.1)
                        .fill(palette.card.opacity(0.62))
                )
                .overlay(
                    SketchFrame(wobble: 1.2, seed: 5.1)
                        .stroke(
                            palette.ink.opacity(0.24),
                            style: StrokeStyle(lineWidth: 1.2, lineCap: .round, lineJoin: .round)
                        )
                )
                .contentShape(Rectangle())
            }
            .buttonStyle(.grugPress)
            .accessibilityLabel("查看全屏大图与管理照片")

            // 原生 PhotosPicker 继续叠图
            PhotosPicker(
                selection: $pickerItems,
                maxSelectionCount: 6,
                matching: .images
            ) {
                HStack(spacing: 5) {
                    if isLoadingPicker {
                        GrugLottieView(.loading, loopMode: .loop, tintColor: palette.ink)
                            .frame(width: 15, height: 15)
                    } else {
                        GrugIcon(.photo, size: 13, lineWidth: 1.6)
                    }
                    Text(isLoadingPicker ? "载入中" : "再叠一张")
                        .grugText(.micro)
                }
                .foregroundStyle(palette.ink)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .frame(minHeight: 34)
                .background(
                    SketchFrame(wobble: 1.2, seed: 7.3)
                        .fill(palette.card.opacity(0.74))
                )
                .overlay(
                    SketchFrame(wobble: 1.2, seed: 7.3)
                        .stroke(
                            palette.ink.opacity(0.32),
                            style: StrokeStyle(lineWidth: 1.25, lineCap: .round, lineJoin: .round)
                        )
                )
                .contentShape(Rectangle())
            }
            .buttonStyle(.grugPress)
            .accessibilityLabel("继续添加照片到今天的照片堆")

            // 右下角手写张数标（如 1/3）
            Text("\(currentDisplayNumber)/\(filenames.count)")
                .font(GrugFont.fixed(size: 12).monospacedDigit())
                .foregroundStyle(palette.ink.opacity(0.84))
                .padding(.horizontal, 9)
                .padding(.vertical, 6)
                .frame(minHeight: 34)
                .background(
                    SketchFrame(wobble: 1.1, seed: 9.2)
                        .fill(palette.seal.opacity(0.12))
                )
                .overlay(
                    SketchFrame(wobble: 1.1, seed: 9.2)
                        .stroke(
                            palette.ink.opacity(0.24),
                            style: StrokeStyle(lineWidth: 1.15, lineCap: .round, lineJoin: .round)
                        )
                )
                .accessibilityLabel("当前第 \(currentDisplayNumber) 张，共 \(filenames.count) 张")
        }
    }

    // MARK: - 拖动手势与翻叠物理动效

    private var topCardDragGesture: some Gesture {
        DragGesture(minimumDistance: 10)
            .onChanged { value in
                guard !isCycling else { return }
                if filenames.count > 1 {
                    dragOffset = value.translation
                } else {
                    // 单张时轻柔回弹阻力
                    dragOffset = CGSize(
                        width: value.translation.width * 0.22,
                        height: value.translation.height * 0.22
                    )
                }
            }
            .onEnded { value in
                guard !isCycling else { return }
                let passedThreshold = abs(value.translation.width) > 54
                    || abs(value.predictedEndTranslation.width) > 105
                if filenames.count > 1, passedThreshold {
                    let direction: CGFloat = (value.translation.width >= 0) ? 1 : -1
                    cycleTopCard(direction: direction)
                } else {
                    if reduceMotion {
                        dragOffset = .zero
                    } else {
                        withAnimation(.spring(response: 0.32, dampingFraction: 0.72)) {
                            dragOffset = .zero
                        }
                    }
                }
            }
    }

    private func cycleTopCard(direction: CGFloat) {
        guard filenames.count > 1, !isCycling else { return }
        isCycling = true
        UIImpactFeedbackGenerator(style: .light).impactOccurred()

        let currentOrder = filenames
        var reordered = Array(currentOrder.dropFirst())
        if let first = currentOrder.first {
            reordered.append(first)
        }

        if reduceMotion {
            dragOffset = .zero
            flyOutOffset = .zero
            flyOutRotation = 0
            flyOutOpacity = 1.0
            cycleStep += 1
            onCycleOrder(reordered)
            isCycling = false
            return
        }

        withAnimation(.easeOut(duration: 0.16)) {
            flyOutOffset = CGSize(width: direction * 170, height: -18)
            flyOutRotation = Double(direction) * 14.0
            flyOutOpacity = 0.76
            dragOffset = .zero
        }

        cycleTask?.cancel()
        cycleTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(165))
            guard !Task.isCancelled else { return }

            withAnimation(.spring(response: 0.36, dampingFraction: 0.78)) {
                cycleStep += 1
                onCycleOrder(reordered)
                flyOutOffset = .zero
                flyOutRotation = 0
                flyOutOpacity = 1.0
            }

            try? await Task.sleep(for: .milliseconds(120))
            guard !Task.isCancelled else { return }
            isCycling = false
        }
    }

    // MARK: - 图片读取与 PhotosPicker 异步导入

    private func syncImages() {
        let validSet = Set(filenames)
        loadedImages = loadedImages.filter { validSet.contains($0.key) }

        for filename in filenames where loadedImages[filename] == nil {
            if let image = JournalPhotoStore.loadImage(filename: filename, dayNumber: dayNumber) {
                loadedImages[filename] = image
            }
        }
    }

    private func loadPickedPhotos(_ items: [PhotosPickerItem]) {
        pickerLoadTask?.cancel()
        isLoadingPicker = true

        pickerLoadTask = Task { @MainActor in
            var datas: [Data] = []
            datas.reserveCapacity(items.count)

            for item in items {
                if Task.isCancelled { break }
                if let data = try? await item.loadTransferable(type: Data.self), !data.isEmpty {
                    datas.append(data)
                }
            }

            guard !Task.isCancelled else { return }
            pickerItems = []
            isLoadingPicker = false

            if !datas.isEmpty {
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                onAddPhotos(datas)
            }
        }
    }

    private func openViewer(for filename: String) {
        viewerInitialFilename = filename
        showingViewer = true
    }

    // MARK: - 确定性抖动工具

    private static func stableSeed(for filename: String) -> CGFloat {
        var acc: UInt64 = 14_695_981_039_346_656_037
        for byte in filename.utf8 {
            acc ^= UInt64(byte)
            acc = acc &* 1_099_511_628_211
        }
        return CGFloat(acc % 997) / 47.0
    }

    private static func microTilt(for filename: String) -> Double {
        let seed = stableSeed(for: filename)
        return Double(sin(seed * 1.7)) * 1.15
    }
}

// MARK: - 全屏拍立得大图查看器（含删除确认）

@MainActor
private struct PhotoStackViewerSheet: View {

    let dayNumber: Int
    let filenames: [String]
    let initialFilename: String?
    let palette: SurfacePalette
    let loadedImages: [String: UIImage]
    let onRemovePhoto: @MainActor (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var selectedFilename: String = ""
    @State private var confirmingDelete = false

    private var currentIndex: Int {
        filenames.firstIndex(of: selectedFilename) ?? 0
    }

    private var polaroidPaperColor: Color {
        palette.isDark ? Color(hex: 0xEFEAE0) : Color(hex: 0xFFFDF8)
    }

    var body: some View {
        ZStack {
            palette.background.ignoresSafeArea()
            PaperGrain(color: palette.grain, density: 48).ignoresSafeArea()

            VStack(spacing: 16) {
                topBar

                if filenames.isEmpty {
                    Spacer()
                    Text("今天的照片都收起来了")
                        .grugText(.body)
                        .foregroundStyle(palette.soft)
                    Spacer()
                } else {
                    TabView(selection: $selectedFilename) {
                        ForEach(filenames, id: \.self) { filename in
                            fullscreenPolaroidPage(for: filename)
                                .tag(filename)
                        }
                    }
                    .tabViewStyle(.page(indexDisplayMode: .never))
                    .onChange(of: selectedFilename) { _, _ in
                        confirmingDelete = false
                    }

                    bottomBar
                }
            }
            .padding(.horizontal, Metrics.pagePadding)
            .padding(.top, 18)
            .padding(.bottom, 28)
        }
        .onAppear {
            if let initialFilename, filenames.contains(initialFilename) {
                selectedFilename = initialFilename
            } else {
                selectedFilename = filenames.first ?? ""
            }
        }
        .onChange(of: filenames) { _, updated in
            if updated.isEmpty {
                dismiss()
            } else if !updated.contains(selectedFilename) {
                selectedFilename = updated.first ?? ""
            }
        }
    }

    private var topBar: some View {
        HStack {
            Text(
                filenames.isEmpty
                    ? "今日照片"
                    : "第 \(currentIndex + 1) / \(filenames.count) 张"
            )
            .grugText(.sectionTitle)
            .foregroundStyle(palette.ink)
            .monospacedDigit()

            Spacer()

            Button {
                dismiss()
            } label: {
                GrugIcon(.close, size: 18, lineWidth: 1.8)
                    .foregroundStyle(palette.soft)
                    .frame(minWidth: 44, minHeight: 44, alignment: .trailing)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.grugPress)
            .accessibilityLabel("关闭大图预览")
        }
    }

    private func fullscreenPolaroidPage(for filename: String) -> some View {
        let image = loadedImages[filename] ?? JournalPhotoStore.loadImage(filename: filename, dayNumber: dayNumber)

        return VStack {
            Spacer(minLength: 10)

            ZStack(alignment: .top) {
                VStack(spacing: 0) {
                    Group {
                        if let image {
                            Image(uiImage: image)
                                .resizable()
                                .scaledToFit()
                        } else {
                            ZStack {
                                palette.background.opacity(0.5)
                                GrugIcon(.photo, size: 36, lineWidth: 1.5)
                                    .foregroundStyle(palette.soft)
                            }
                            .frame(height: 260)
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: 420)
                    .clipShape(SketchFrame(wobble: 1.1, seed: 2.3))
                    .overlay(
                        SketchFrame(wobble: 1.1, seed: 2.3)
                            .stroke(
                                Color(hex: 0x2A2622).opacity(0.16),
                                style: StrokeStyle(lineWidth: 1.0, lineCap: .round, lineJoin: .round)
                            )
                    )
                    .padding(.top, 14)
                    .padding(.horizontal, 14)

                    Spacer(minLength: 28)
                        .frame(height: 34)
                }
                .background(
                    SketchFrame(wobble: 2.0, seed: 1.7)
                        .fill(polaroidPaperColor)
                )
                .overlay(
                    SketchFrame(wobble: 2.0, seed: 1.7)
                        .stroke(
                            palette.ink.opacity(0.28),
                            style: StrokeStyle(lineWidth: 1.35, lineCap: .round, lineJoin: .round)
                        )
                )
                .shadow(
                    color: Color.black.opacity(palette.isDark ? 0.42 : 0.16),
                    radius: 16,
                    y: 8
                )

                ZStack {
                    SketchTape(teethCount: 6, seed: 4.5)
                        .fill(palette.background.opacity(palette.isDark ? 0.28 : 0.46))
                    SketchTape(teethCount: 6, seed: 4.5)
                        .fill(palette.seal.opacity(0.24))
                    SketchTape(teethCount: 6, seed: 4.5)
                        .stroke(
                            palette.ink.opacity(0.26),
                            style: StrokeStyle(lineWidth: 0.9, lineCap: .round, lineJoin: .round)
                        )
                }
                .frame(width: 84, height: 22)
                .rotationEffect(.degrees(-2.6))
                .offset(y: -11)
            }
            .rotationEffect(.degrees(-1.2))
            .padding(.horizontal, 6)

            Spacer(minLength: 10)
        }
    }

    private var bottomBar: some View {
        Group {
            if confirmingDelete {
                HStack(spacing: 12) {
                    Text("确定拿掉这张照片？")
                        .grugText(.caption)
                        .foregroundStyle(palette.ink)

                    Spacer(minLength: 4)

                    Button {
                        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.18)) {
                            confirmingDelete = false
                        }
                    } label: {
                        Text("留着")
                            .grugText(.label)
                            .foregroundStyle(palette.soft)
                            .padding(.horizontal, 14)
                            .frame(minHeight: 40)
                            .background(
                                SketchFrame(wobble: 1.3, seed: 3.1)
                                    .stroke(palette.ink.opacity(0.28), lineWidth: 1.3)
                            )
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.grugPress)

                    Button {
                        let target = selectedFilename
                        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                        confirmingDelete = false
                        onRemovePhoto(target)
                    } label: {
                        Text("拿掉")
                            .grugText(.label)
                            .foregroundStyle(palette.background)
                            .padding(.horizontal, 16)
                            .frame(minHeight: 40)
                            .background(
                                SketchCardBackground(
                                    fill: palette.seal,
                                    border: palette.seal,
                                    lineWidth: 1.4,
                                    seed: 6.2
                                )
                            )
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.grugPress)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(
                    SketchCardBackground(
                        fill: palette.card.opacity(0.84),
                        border: palette.seal.opacity(0.45),
                        lineWidth: 1.45,
                        seed: 5.7
                    )
                )
            } else {
                HStack {
                    if filenames.count > 1 {
                        Text("左右滑动翻看")
                            .grugText(.caption)
                            .foregroundStyle(palette.soft)
                    }

                    Spacer(minLength: 8)

                    Button {
                        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.18)) {
                            confirmingDelete = true
                        }
                    } label: {
                        HStack(spacing: 6) {
                            GrugIcon(.trash, size: 15, lineWidth: 1.6)
                            Text("移除这张")
                                .grugText(.label)
                        }
                        .foregroundStyle(palette.seal)
                        .padding(.horizontal, 14)
                        .frame(minHeight: 44)
                        .background(
                            SketchCardBackground(
                                fill: palette.card.opacity(0.76),
                                border: palette.seal.opacity(0.48),
                                lineWidth: 1.4,
                                seed: 8.1
                            )
                        )
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.grugPress)
                    .accessibilityLabel("移除当前照片")
                }
            }
        }
    }
}

// MARK: - 预览

#Preview("PhotoStackView 空状态") {
    PhotoStackView(
        dayNumber: 20_814,
        filenames: [],
        palette: SurfacePalette(surface: .lavender, colorScheme: .light),
        onAddPhotos: { _ in },
        onRemovePhoto: { _ in },
        onCycleOrder: { _ in }
    )
    .padding(24)
    .background(Palette.lavenderPaper)
}
