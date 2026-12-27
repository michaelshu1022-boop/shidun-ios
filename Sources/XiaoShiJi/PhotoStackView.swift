//
//  PhotoStackView.swift
//  小石记 · XiaoShiJi
//
//  遵循真实物理规则的 2D 拍立得照片画布舞台：
//  - 默认成叠态：新添加的照片自动磁吸在同一叠（共享 stackGroupID），带手绘 SketchFrame 纸框、
//    顶部半透明 SketchTape 和纸胶带、微微错落倾角（-6° / +4.5° / -2.5° / +5°）与细腻叠影；
//  - 轻点堆叠：顶层照片柔和切至堆底（调用 onCycleOrder），顺滑翻看下一张；
//  - 快滑断开堆叠：在 ≥ 2 张的堆叠上快速滑动（速度 > 520pt/s 或动量预测差 > 120pt），
//    立刻触发中等触觉 + onPhysicsEvent，按滑动冲量 + 黄金角散射 + 排斥解算与旋转力矩
//    自然散落在画布安全区内（倾角 -15° ... +15°）；
//  - 自由拖拽物理：拖起时微浮（scale 1.07）、阴影加深、升至最顶，并按水平速度实时施加
//    ±18° 捏持扭矩摆动；松手按 velocity * 0.14 摩擦减速滑行，触边温柔回弹绝不越界；
//  - 真实磁吸引擎：靠近其他照片进入 < 76pt 磁吸感应场，产生 18%–45% 非线性引力牵引、
//    首次进入轻震与手绘虚弧星光提示；< 64pt 松手触发清脆刚性触觉 + 弹性弹簧精准叠合，
//    支持重新聚拢成一叠或多叠，全部排布自动持久化到当日 layout.json；
//  - 摆图态 vs 涂鸦态清晰分离：
//    · 摆图态（isInteractive == true）：卡片饱满清晰、立体纸面投影，单张拖拽采用 highPriorityGesture
//      （minimumDistance: 4）并同步回调 onDragStateChange(Bool) 配合外层 ScrollView 锁滚，确保
//      上下左右拖拽与垂直快滑散落 100% 优先触发照片物理移动；支持轻点翻叠、长按/双指/角标查看大图；
//    · 涂鸦态（isInteractive == false）：整层完全透传手势不挡笔，照片平滑柔化（opacity 0.86）+
//      极淡手绘虚框轮廓 + 柔和隐藏右下角浮标，直观提示照片已稳稳压在画纸上锁定可自由涂鸦；
//    · 空态不占位遮挡涂鸦画布。
//

import AVFoundation
import SwiftUI
import PhotosUI
import UIKit

@MainActor
public struct PhotoStackView: View {

    public let dayNumber: Int
    public let filenames: [String]
    public let palette: SurfacePalette
    public let isInteractive: Bool
    public let onAddPhotos: @MainActor ([Data]) -> Void
    public let onRemovePhoto: @MainActor (String) -> Void
    public let onCycleOrder: @MainActor ([String]) -> Void
    public let onPhysicsEvent: (@MainActor () -> Void)?
    public let onDragStateChange: (@MainActor (Bool) -> Void)?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var loadedImages: [String: UIImage] = [:]
    @State private var placementsByFilename: [String: PhotoCanvasPlacement] = [:]
    @State private var activeDrag: ActivePhotoDrag?
    @State private var magneticField: MagneticFieldState?
    @State private var isReportingDragActive = false
    @GestureState private var trackedDragFilename: String?
    @State private var scatterNonce: Int = 0

    // 堆叠轻点翻牌动效状态
    @State private var cyclingFilename: String?
    @State private var cycleOffset: CGSize = .zero
    @State private var cycleRotation: Double = 0
    @State private var cycleOpacity: Double = 1.0
    @State private var isCycling = false
    @State private var cycleTask: Task<Void, Never>?
    @State private var reboundTask: Task<Void, Never>?

    // 一键收拢按钮弹性按压回弹 & 落栈微扩回弹状态
    @State private var gatherButtonBounce: CGFloat = 1.0
    @State private var isGathering = false
    @State private var stackSettleScale: CGFloat = 1.0
    @State private var gatherTask: Task<Void, Never>?
    @State private var gatherButtonTask: Task<Void, Never>?

    // 预热磁吸轻震反馈器（避免 120Hz 拖拽帧内重复实例化造成掉帧）
    @State private var selectionFeedbackGenerator: UISelectionFeedbackGenerator?

    // 堆叠底栏轻提示：用户首次翻牌或快滑散开后柔和淡隐，保持拍立得留白克制轻盈
    @AppStorage("xiaoshiji.photoStack.hasDismissedHint") private var hasDismissedStackHint = false

    // 预览与删图 / 补充贴图弹窗
    @State private var showingViewer = false
    @State private var viewerInitialFilename: String?
    @State private var pickerItems: [PhotosPickerItem] = []
    @State private var isLoadingPicker = false
    @State private var pickerLoadTask: Task<Void, Never>?
    @State private var imageLoadTask: Task<Void, Never>?

    private static let stageCoordinateSpaceName = "XiaoShiJi.PhotoPhysicsStage"

    public init(
        dayNumber: Int,
        filenames: [String],
        palette: SurfacePalette,
        isInteractive: Bool = true,
        onAddPhotos: @escaping @MainActor ([Data]) -> Void,
        onRemovePhoto: @escaping @MainActor (String) -> Void,
        onCycleOrder: @escaping @MainActor ([String]) -> Void,
        onPhysicsEvent: (@MainActor () -> Void)? = nil,
        onDragStateChange: (@MainActor (Bool) -> Void)? = nil
    ) {
        self.dayNumber = dayNumber
        self.filenames = filenames
        self.palette = palette
        self.isInteractive = isInteractive
        self.onAddPhotos = onAddPhotos
        self.onRemovePhoto = onRemovePhoto
        self.onCycleOrder = onCycleOrder
        self.onPhysicsEvent = onPhysicsEvent
        self.onDragStateChange = onDragStateChange
    }

    /// 当前画布上的不同堆叠组数量（> 1 表示照片处于散落/分叠状态）。
    private var distinctStackGroupCount: Int {
        var groups = Set<String>()
        for filename in filenames {
            let groupID = placementsByFilename[filename]?.stackGroupID ?? PhotoPhysicsEngine.defaultStackGroupID
            groups.insert(groupID)
        }
        return groups.count
    }

    private var isScattered: Bool {
        filenames.count > 1 && distinctStackGroupCount > 1
    }

    /// 供全屏预览使用的按当前视觉层级由顶到底排列的文件列表。
    private var zOrderedFilenames: [String] {
        filenames.sorted { lhs, rhs in
            let lz = placementsByFilename[lhs]?.zOrder ?? 0
            let rz = placementsByFilename[rhs]?.zOrder ?? 0
            if lz != rz { return lz > rz }
            return lhs < rhs
        }
    }

    // MARK: - 主体视图

    public var body: some View {
        Group {
            if filenames.isEmpty {
                // 空态时不占位、不遮挡下方涂鸦画布，由主屏统一提供涂鸦与右上角贴图入口
                Color.clear
                    .frame(maxWidth: .infinity, minHeight: 1)
                    .allowsHitTesting(false)
            } else {
                physicsStageView
            }
        }
        .onAppear {
            syncImages()
            reconcilePlacements(loadFromDisk: true)
        }
        .onChange(of: filenames) { _, updated in
            if let drag = activeDrag, !updated.contains(drag.filename) {
                cancelActiveInteractions()
            } else if isGathering || gatherTask != nil {
                cancelGatherAnimations()
            }
            syncImages()
            reconcilePlacements(loadFromDisk: false)
        }
        .onChange(of: dayNumber) { _, _ in
            cancelActiveInteractions()
            syncImages()
            reconcilePlacements(loadFromDisk: true)
        }
        .onChange(of: isInteractive) { _, interactive in
            if !interactive {
                cancelActiveInteractions()
            }
        }
        .onChange(of: trackedDragFilename) { oldFilename, newFilename in
            guard newFilename == nil, oldFilename != nil else { return }
            if activeDrag?.filename == oldFilename {
                let recoverAnimation: Animation? = reduceMotion
                    ? .easeOut(duration: 0.16)
                    : .spring(response: 0.42, dampingFraction: 0.78)
                withAnimation(recoverAnimation) {
                    activeDrag = nil
                    magneticField = nil
                }
                setDragActive(false)
            } else if activeDrag == nil && isReportingDragActive {
                setDragActive(false)
            }
        }
        .onChange(of: pickerItems) { _, newItems in
            guard !newItems.isEmpty else { return }
            loadPickedPhotos(newItems)
        }
        .onDisappear {
            cancelActiveInteractions()
            pickerLoadTask?.cancel()
            pickerLoadTask = nil
            imageLoadTask?.cancel()
            imageLoadTask = nil
        }
        .sheet(isPresented: $showingViewer) {
            PhotoStackViewerSheet(
                dayNumber: dayNumber,
                filenames: zOrderedFilenames,
                initialFilename: viewerInitialFilename ?? zOrderedFilenames.first,
                palette: palette,
                loadedImages: loadedImages,
                pickerItems: $pickerItems,
                isLoadingPicker: isLoadingPicker,
                onAddCameraPhoto: { capturedData in
                    onAddPhotos([capturedData])
                },
                onRemovePhoto: { removed in
                    onRemovePhoto(removed)
                }
            )
        }
    }

    // MARK: - 2D 物理拍立得舞台

    private var physicsStageView: some View {
        GeometryReader { proxy in
            let stageSize = CGSize(
                width: max(proxy.size.width, 220),
                height: max(proxy.size.height, 220)
            )
            let metrics = PhotoStageMetrics(stageSize: stageSize, isScattered: isScattered)
            let groupLookup = buildStackGroupLookup()

            ZStack(alignment: .bottomTrailing) {
                // 物理照片层（透明背景，空白区域手势完整透传给下方涂鸦层）
                ZStack {
                    ForEach(filenames, id: \.self) { filename in
                        let placement = resolvedPlacement(for: filename)
                        let groupInfo = groupLookup[filename] ?? StackMembershipInfo(
                            groupID: placement.stackGroupID,
                            depth: 0,
                            count: 1
                        )
                        let isTopInStack = groupInfo.depth == 0
                        let isDraggingThis = activeDrag?.filename == filename
                        let isCyclingThis = cyclingFilename == filename
                        let isMagneticTarget = (magneticField?.targetGroupID == placement.stackGroupID)
                            && !isDraggingThis

                        let displayPoint = cardDisplayCenter(
                            filename: filename,
                            placement: placement,
                            groupInfo: groupInfo,
                            metrics: metrics,
                            stageSize: stageSize
                        )
                        let displayAngle = cardDisplayAngle(
                            filename: filename,
                            placement: placement,
                            groupInfo: groupInfo
                        )
                        let displayScale = cardDisplayScale(
                            groupInfo: groupInfo,
                            metrics: metrics,
                            isDragging: isDraggingThis,
                            isMagneticTarget: isMagneticTarget
                        )
                        let effectiveZ: Double = {
                            if isDraggingThis { return 10_000 + Double(placement.zOrder) }
                            if isCyclingThis { return 5_000 + Double(placement.zOrder) }
                            return Double(placement.zOrder)
                        }()

                        PolaroidCardView(
                            filename: filename,
                            image: loadedImages[filename],
                            cardSize: metrics.cardSize,
                            photoSize: metrics.photoSize,
                            chinHeight: metrics.chinHeight,
                            seed: PhotoPhysicsEngine.stableSeed(for: filename),
                            showsTape: isTopInStack || groupInfo.depth == 1,
                            isTopInStack: isTopInStack,
                            stackCount: groupInfo.count,
                            isDragging: isDraggingThis,
                            isInteractive: isInteractive,
                            showsStackHint: !hasDismissedStackHint,
                            magneticHighlightProximity: (isMagneticTarget && isTopInStack)
                                ? (magneticField?.proximity ?? 0)
                                : 0,
                            palette: palette
                        )
                        .equatable()
                        .contentShape(Rectangle())
                        .scaleEffect(displayScale)
                        .rotationEffect(.degrees(displayAngle))
                        .opacity(isCyclingThis ? cycleOpacity : max(0.86, 1.0 - Double(min(groupInfo.depth, 4)) * 0.035))
                        .allowsHitTesting(isInteractive && isTopInStack)
                        .onTapGesture {
                            guard isInteractive, isTopInStack, activeDrag == nil, !isGathering else { return }
                            if groupInfo.count > 1 {
                                cycleStackTopCard(groupID: groupInfo.groupID)
                            } else {
                                openViewer(for: filename)
                            }
                        }
                        .onLongPressGesture(minimumDuration: 0.42) {
                            guard isInteractive, isTopInStack, activeDrag == nil, !isGathering else { return }
                            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                            openViewer(for: filename)
                        }
                        .highPriorityGesture(
                            photoDragGesture(
                                filename: filename,
                                stageSize: stageSize,
                                metrics: metrics
                            ),
                            including: (isInteractive && isTopInStack) ? .all : .none
                        )
                        .simultaneousGesture(
                            photoMagnifyGesture(filename: filename),
                            including: (isInteractive && isTopInStack) ? .all : .none
                        )
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(
                            groupInfo.count > 1
                                ? "手帐照片堆，共 \(groupInfo.count) 张"
                                : "手帐拍立得照片"
                        )
                        .accessibilityHint(
                            groupInfo.count > 1
                                ? "轻点翻看下一张，快速滑动散开整叠，拖动靠近另一张可磁吸叠合，长按或双指张开查看大图"
                                : "拖动可自由摆放或靠近其他照片磁吸成叠，轻点或双指张开查看大图"
                        )
                        .position(
                            x: stageSize.width * 0.5 + displayPoint.x,
                            y: stageSize.height * 0.5 + displayPoint.y
                        )
                        .zIndex(effectiveZ)
                    }

                    // 磁吸感应场手绘虚弧 + 小墨星光提示层（完全不拦截手势）
                    if isInteractive,
                       let drag = activeDrag,
                       let field = magneticField {
                        let draggedCenter = draggedVisualCenter(
                            drag: drag,
                            field: field,
                            metrics: metrics
                        )
                        MagneticAttractionOverlay(
                            from: CGPoint(
                                x: stageSize.width * 0.5 + draggedCenter.x,
                                y: stageSize.height * 0.5 + draggedCenter.y
                            ),
                            to: CGPoint(
                                x: stageSize.width * 0.5 + field.targetAnchor.x,
                                y: stageSize.height * 0.5 + field.targetAnchor.y
                            ),
                            proximity: field.proximity,
                            palette: palette
                        )
                        .zIndex(9_500)
                        .allowsHitTesting(false)
                    }
                }
                .frame(width: stageSize.width, height: stageSize.height)
                .coordinateSpace(NamedCoordinateSpace.named(Self.stageCoordinateSpaceName))
                .compositingGroup()
                .scaleEffect(isInteractive ? 1.0 : 0.978)
                .opacity(isInteractive ? 1.0 : 0.86)
                .allowsHitTesting(isInteractive)

                // 角落极简手绘微操作按钮（涂鸦态柔和缩放淡隐不打扰，摆图态弹性浮现）
                if isInteractive {
                    cornerMicroControls
                        .padding(.trailing, 4)
                        .padding(.bottom, 2)
                        .opacity(activeDrag == nil ? 1.0 : 0.35)
                        .allowsHitTesting(activeDrag == nil)
                        .transition(
                            reduceMotion
                                ? .opacity
                                : .asymmetric(
                                    insertion: .move(edge: .bottom)
                                        .combined(with: .opacity)
                                        .combined(with: .scale(scale: 0.90, anchor: .bottomTrailing)),
                                    removal: .opacity
                                        .combined(with: .scale(scale: 0.92, anchor: .bottomTrailing))
                                )
                        )
                }
            }
            .frame(width: stageSize.width, height: stageSize.height)
            .animation(
                reduceMotion ? .easeInOut(duration: 0.16) : .spring(response: 0.44, dampingFraction: 0.76),
                value: isInteractive
            )
        }
        .frame(maxWidth: .infinity, minHeight: 240)
        .allowsHitTesting(isInteractive)
    }

    // MARK: - 角落极简手绘微按钮（一键磁吸收拢 / 展开全屏看图）

    private var cornerMicroControls: some View {
        let showsGatherButton = isScattered || isGathering
        return Group {
            if showsGatherButton {
                Button {
                    gatherAllToCenterStack()
                } label: {
                    HStack(spacing: 4) {
                        GrugIcon(.sparkle, size: 12, lineWidth: 1.6)
                        Text("收拢")
                            .grugText(.micro)
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                    }
                    .foregroundStyle(palette.ink)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .frame(minHeight: 32)
                    .background(
                        SketchFrame(wobble: 1.6, seed: 4.3)
                            .fill(palette.card.opacity(0.90))
                    )
                    .overlay(
                        SketchBorder(
                            color: palette.seal.opacity(0.62),
                            lineWidth: 1.35,
                            wobble: 1.6,
                            seed: 4.3
                        )
                    )
                    .rotationEffect(.degrees(-1.2))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.grugPress)
                .scaleEffect(gatherButtonBounce)
                .disabled(isGathering)
                .transition(reduceMotion ? .opacity : .opacity.combined(with: .scale(scale: 0.88)))
                .accessibilityLabel("一键磁吸收拢所有照片为一叠")
            }
        }
        .animation(
            reduceMotion ? .easeInOut(duration: 0.14) : .spring(response: 0.36, dampingFraction: 0.72),
            value: showsGatherButton
        )
    }

    // MARK: - 实时物理手势（快滑散落 / 自由惯性拖拽 / 磁吸吸附 / 双指看图）

    private func photoDragGesture(
        filename: String,
        stageSize: CGSize,
        metrics: PhotoStageMetrics
    ) -> some Gesture {
        DragGesture(
            minimumDistance: 4,
            coordinateSpace: NamedCoordinateSpace.named(Self.stageCoordinateSpaceName)
        )
            .updating($trackedDragFilename) { _, state, _ in
                state = filename
            }
            .onChanged { value in
                guard isInteractive, !isCycling, !showingViewer else { return }

                let currentDrag: ActivePhotoDrag
                if var existing = activeDrag, existing.filename == filename {
                    existing.translation = value.translation
                    existing.velocity = value.velocity
                    existing.torqueAngle = PhotoPhysicsEngine.torqueAngle(
                        horizontalVelocity: value.velocity.width,
                        previousAngle: existing.torqueAngle
                    )
                    if !existing.hasExitedInitialStack {
                        let travel = hypot(value.translation.width, value.translation.height)
                        if travel > PhotoPhysicsEngine.initialStackExitDistance {
                            existing.hasExitedInitialStack = true
                        }
                    }
                    currentDrag = existing
                } else {
                    setDragActive(true)
                    reboundTask?.cancel()
                    reboundTask = nil
                    if isGathering || gatherTask != nil || stackSettleScale != 1.0 {
                        cancelGatherAnimations()
                    }

                    let placement = resolvedPlacement(for: filename)
                    let groupMembers = members(inGroup: placement.stackGroupID)
                    let startOffset = stagePoint(for: placement, stageSize: stageSize, metrics: metrics)
                    promoteToTopZOrderIfNeeded(filename: filename)
                    let candidateAnchors = otherStackAnchors(
                        excludingFilename: filename,
                        stageSize: stageSize,
                        metrics: metrics
                    )
                    let feedback = selectionFeedbackGenerator ?? UISelectionFeedbackGenerator()
                    if selectionFeedbackGenerator == nil {
                        selectionFeedbackGenerator = feedback
                    }
                    feedback.prepare()

                    let initialTorque = PhotoPhysicsEngine.torqueAngle(
                        horizontalVelocity: value.velocity.width,
                        previousAngle: 0
                    )
                    currentDrag = ActivePhotoDrag(
                        filename: filename,
                        startOffset: startOffset,
                        translation: value.translation,
                        velocity: value.velocity,
                        torqueAngle: initialTorque,
                        startedStackGroupID: placement.stackGroupID,
                        startedStackCount: groupMembers.count,
                        hasExitedInitialStack: hypot(value.translation.width, value.translation.height)
                            > PhotoPhysicsEngine.initialStackExitDistance,
                        candidateAnchors: candidateAnchors
                    )
                }

                activeDrag = currentDrag

                // 复用起拖时缓存的候选锚点，实时评估 76pt 磁吸感应场（120Hz 热路径零字典分配）
                let rawCenter = rawDraggedCenter(for: currentDrag, metrics: metrics)
                let newField = PhotoPhysicsEngine.evaluateMagneticField(
                    for: rawCenter,
                    startedStackGroupID: currentDrag.startedStackGroupID,
                    hasExitedInitialStack: currentDrag.hasExitedInitialStack,
                    candidateAnchors: currentDrag.candidateAnchors
                )

                // 首次进入新的磁吸感应圈触发预热轻震
                if let newTarget = newField?.targetGroupID,
                   newTarget != magneticField?.targetGroupID {
                    selectionFeedbackGenerator?.selectionChanged()
                    selectionFeedbackGenerator?.prepare()
                }
                if magneticField != newField {
                    magneticField = newField
                }
            }
            .onEnded { value in
                guard let drag = activeDrag, drag.filename == filename else {
                    activeDrag = nil
                    magneticField = nil
                    setDragActive(false)
                    return
                }

                setDragActive(false)
                handleDragEnded(
                    drag: drag,
                    value: value,
                    stageSize: stageSize,
                    metrics: metrics
                )
            }
    }

    private func photoMagnifyGesture(filename: String) -> some Gesture {
        MagnifyGesture(minimumScaleDelta: 0.08)
            .onChanged { value in
                guard isInteractive, !isCycling, !showingViewer else { return }
                if value.magnification >= 1.18 {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    openViewer(for: filename)
                }
            }
    }

    private func handleDragEnded(
        drag: ActivePhotoDrag,
        value: DragGesture.Value,
        stageSize: CGSize,
        metrics: PhotoStageMetrics
    ) {
        let filename = drag.filename
        let isFastFlick = PhotoPhysicsEngine.isFastFlick(
            translation: value.translation,
            predictedEndTranslation: value.predictedEndTranslation,
            velocity: value.velocity
        )

        // 1) 在 ≥ 2 张的堆叠上快速滑动：立刻断开堆叠并按物理规则随机散落全画布！
        if drag.startedStackCount >= 2, isFastFlick {
            scatterStack(
                groupID: drag.startedStackGroupID,
                leadFilename: filename,
                origin: drag.startOffset,
                flickVelocity: value.velocity,
                flickTranslation: value.translation,
                stageSize: stageSize
            )
            return
        }

        let rawDropCenter = rawDraggedCenter(for: drag, metrics: metrics)
        let candidateAnchors = drag.candidateAnchors

        // 2) 松手时位于另一叠（或离开后回到原叠）的 < 64pt 磁吸扣合半径内 -> 弹性磁吸扣合！
        if let snapTarget = PhotoPhysicsEngine.findSnapTarget(
            for: rawDropCenter,
            candidateAnchors: candidateAnchors
        ) {
            let isGentleReturnToOriginStack = (snapTarget.groupID == drag.startedStackGroupID)
                && !drag.hasExitedInitialStack
            snapPhoto(
                filename: filename,
                intoGroupID: snapTarget.groupID,
                targetAnchor: snapTarget.anchor,
                stageSize: stageSize,
                triggerFullMagneticFeedback: !isGentleReturnToOriginStack
            )
            return
        }

        // 3) 自由释放：按松手瞬时速度叠加摩擦减速惯性滑行（velocity * 0.14）+ 边界阻尼轻弹
        let nextMetrics = PhotoStageMetrics(
            stageSize: stageSize,
            isScattered: willBeScatteredAfterDetaching(filename: filename)
        )
        let glideResult = PhotoPhysicsEngine.glideAndRebound(
            from: rawDropCenter,
            velocity: value.velocity,
            safeMaxX: nextMetrics.safeMaxX,
            safeMaxY: nextMetrics.safeMaxY
        )

        // 若惯性滑行恰好滑入另一张照片的 64pt 磁吸圈，自然产生滑行磁吸捕获！
        let glideCandidates = candidateAnchors.filter { $0.groupID != drag.startedStackGroupID }
        if let glideSnap = PhotoPhysicsEngine.findSnapTarget(
            for: glideResult.finalPoint,
            candidateAnchors: glideCandidates
        ) {
            snapPhoto(
                filename: filename,
                intoGroupID: glideSnap.groupID,
                targetAnchor: glideSnap.anchor,
                stageSize: stageSize,
                triggerFullMagneticFeedback: true
            )
            return
        }

        // 独立停稳（若原本在多张堆叠里被慢拖剥离，赋予独立 stackGroupID）
        var updated = resolvedPlacement(for: filename)
        if drag.startedStackCount >= 2 {
            updated.stackGroupID = PhotoPhysicsEngine.newSoloGroupID(for: filename)
        }
        updated.normX = normalizedX(for: glideResult.finalPoint.x, stageWidth: stageSize.width)
        updated.normY = normalizedY(for: glideResult.finalPoint.y, stageHeight: stageSize.height)
        updated.angle = PhotoPhysicsEngine.settledAngle(
            currentAngle: updated.angle,
            horizontalVelocity: value.velocity.width,
            filename: filename
        )
        updated.zOrder = nextTopZOrder()

        // 立刻将最终稳态写入 layout.json，避免触边回弹动画中途切天丢失位置
        var finalMap = placementsByFilename
        finalMap[filename] = updated
        if drag.startedStackCount >= 2 {
            restackGroupAngles(in: &finalMap, groupID: drag.startedStackGroupID)
        }
        persistPlacements(finalMap)

        if let wallKiss = glideResult.wallKiss, !reduceMotion {
            // 两段式物理触边轻弹：先贴边刹停（严守安全边界绝不裁切），随后阻尼回弹停稳
            var kissPlacement = updated
            kissPlacement.normX = normalizedX(for: wallKiss.x, stageWidth: stageSize.width)
            kissPlacement.normY = normalizedY(for: wallKiss.y, stageHeight: stageSize.height)

            withAnimation(.easeOut(duration: 0.14)) {
                activeDrag = nil
                magneticField = nil
                placementsByFilename[filename] = kissPlacement
                if drag.startedStackCount >= 2 {
                    restackGroupAngles(in: &placementsByFilename, groupID: drag.startedStackGroupID)
                }
            }

            reboundTask?.cancel()
            reboundTask = Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(135))
                guard !Task.isCancelled else { return }
                UIImpactFeedbackGenerator(style: .soft).impactOccurred(intensity: 0.55)
                withAnimation(.spring(response: 0.46, dampingFraction: 0.66)) {
                    placementsByFilename[filename] = updated
                }
            }
        } else {
            if glideResult.hitBoundary {
                UIImpactFeedbackGenerator(style: .soft).impactOccurred(intensity: 0.5)
            }
            let settleAnimation: Animation? = reduceMotion
                ? .easeOut(duration: 0.18)
                : .spring(response: 0.52, dampingFraction: 0.74)
            withAnimation(settleAnimation) {
                activeDrag = nil
                magneticField = nil
                placementsByFilename = finalMap
            }
        }
    }

    // MARK: - 动作：快滑断开堆叠 → 物理随机散落

    private func scatterStack(
        groupID: String,
        leadFilename: String,
        origin: CGPoint,
        flickVelocity: CGSize,
        flickTranslation: CGSize,
        stageSize: CGSize
    ) {
        let stackMembers = members(inGroup: groupID)
        guard stackMembers.count >= 2 else {
            activeDrag = nil
            magneticField = nil
            return
        }

        scatterNonce += 1
        dismissStackHintIfNeeded()
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        onPhysicsEvent?()

        // 散落后画布进入散落缩放尺度，确保每张图在安全边界内舒展分布且互不粘连
        let scatteredMetrics = PhotoStageMetrics(stageSize: stageSize, isScattered: true)
        var orderedMembers = stackMembers.map(\.filename)
        if let leadIndex = orderedMembers.firstIndex(of: leadFilename), leadIndex != 0 {
            orderedMembers.remove(at: leadIndex)
            orderedMembers.insert(leadFilename, at: 0)
        }

        let otherAnchors = otherStackAnchors(
            excludingGroupID: groupID,
            stageSize: stageSize,
            metrics: scatteredMetrics
        ).map(\.anchor)

        let scatterTargets = PhotoPhysicsEngine.scatterLayout(
            for: orderedMembers,
            otherAnchors: otherAnchors,
            origin: origin,
            flickVelocity: flickVelocity,
            flickTranslation: flickTranslation,
            safeMaxX: scatteredMetrics.safeMaxX,
            safeMaxY: scatteredMetrics.safeMaxY,
            cardWidth: scatteredMetrics.effectiveCardWidth,
            nonce: scatterNonce
        )

        var nextMap = placementsByFilename
        var topZ = nextTopZOrder()
        for memberName in orderedMembers.reversed() {
            var item = nextMap[memberName] ?? resolvedPlacement(for: memberName)
            if let target = scatterTargets[memberName] {
                item.normX = normalizedX(for: target.point.x, stageWidth: stageSize.width)
                item.normY = normalizedY(for: target.point.y, stageHeight: stageSize.height)
                item.angle = target.angle
            }
            item.stackGroupID = PhotoPhysicsEngine.newSoloGroupID(for: memberName)
            item.zOrder = topZ
            topZ += 1
            nextMap[memberName] = item
        }

        let scatterAnimation: Animation = reduceMotion
            ? .easeOut(duration: 0.22)
            : .spring(response: 0.62, dampingFraction: 0.72)

        withAnimation(scatterAnimation) {
            activeDrag = nil
            magneticField = nil
            placementsByFilename = nextMap
        }
        persistPlacements(nextMap)
    }

    // MARK: - 动作：磁吸扣合到目标照片/堆叠

    private func snapPhoto(
        filename: String,
        intoGroupID targetGroupID: String,
        targetAnchor: CGPoint,
        stageSize: CGSize,
        triggerFullMagneticFeedback: Bool
    ) {
        if triggerFullMagneticFeedback {
            UIImpactFeedbackGenerator(style: .rigid).impactOccurred()
            onPhysicsEvent?()
        } else {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
        }

        var nextMap = placementsByFilename
        let oldGroupID = nextMap[filename]?.stackGroupID
        var moving = nextMap[filename] ?? resolvedPlacement(for: filename)
        moving.stackGroupID = targetGroupID
        moving.normX = normalizedX(for: targetAnchor.x, stageWidth: stageSize.width)
        moving.normY = normalizedY(for: targetAnchor.y, stageHeight: stageSize.height)
        moving.zOrder = nextTopZOrder()
        nextMap[filename] = moving

        restackGroupAngles(in: &nextMap, groupID: targetGroupID)
        if let oldGroupID, oldGroupID != targetGroupID {
            restackGroupAngles(in: &nextMap, groupID: oldGroupID)
        }

        let snapAnimation: Animation = reduceMotion
            ? .easeOut(duration: 0.16)
            : .spring(response: 0.42, dampingFraction: 0.68)

        withAnimation(snapAnimation) {
            activeDrag = nil
            magneticField = nil
            placementsByFilename = nextMap
        }
        persistPlacements(nextMap)
    }

    // MARK: - 动作：一键磁吸收拢为一叠（按钮弹性回弹 + 错峰过冲归堆 + 落栈微扩回弹 + 双段轻触觉）

    private func gatherAllToCenterStack() {
        guard filenames.count > 1, !isGathering else { return }
        cancelActiveInteractions()
        onPhysicsEvent?()

        let ordered = zOrderedFilenames
        let groupID = PhotoPhysicsEngine.defaultStackGroupID
        var nextMap: [String: PhotoCanvasPlacement] = [:]
        for (depth, name) in ordered.enumerated() {
            nextMap[name] = PhotoCanvasPlacement(
                filename: name,
                normX: 0,
                normY: 0,
                angle: PhotoPhysicsEngine.stackAngle(forDepth: depth, filename: name),
                stackGroupID: groupID,
                zOrder: ordered.count - depth
            )
        }

        // 先行落盘终态，保证动效中途切天或退出页面也不会丢失归堆排布
        persistPlacements(nextMap)

        if reduceMotion {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            withAnimation(.easeOut(duration: 0.2)) {
                placementsByFilename = nextMap
            }
            return
        }

        // 双段轻触觉预热：启动 .light → 落堆 .soft
        let launchHaptic = UIImpactFeedbackGenerator(style: .light)
        let settleHaptic = UIImpactFeedbackGenerator(style: .soft)
        launchHaptic.prepare()
        settleHaptic.prepare()
        launchHaptic.impactOccurred()

        isGathering = true

        // 1) 「收拢」按钮点击弹性按压回弹：0.88 → 1.06 → 1.0，再柔和淡隐
        withAnimation(.easeOut(duration: 0.075)) {
            gatherButtonBounce = 0.88
        }
        gatherButtonTask?.cancel()
        gatherButtonTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(75))
            guard !Task.isCancelled else { return }
            withAnimation(.spring(response: 0.28, dampingFraction: 0.46)) {
                gatherButtonBounce = 1.06
            }

            try? await Task.sleep(for: .milliseconds(125))
            guard !Task.isCancelled else { return }
            withAnimation(.spring(response: 0.26, dampingFraction: 0.72)) {
                gatherButtonBounce = 1.0
            }

            try? await Task.sleep(for: .milliseconds(105))
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.20)) {
                isGathering = false
            }
            gatherButtonTask = nil
        }

        // 2) 错峰飞回（由底至顶，每张间隔 0.032s）+ 欠阻尼弹簧过冲回弹 + 归堆瞬间落栈微扩回弹
        let launchOrder = Array(ordered.reversed())
        let flightSpring = Animation.spring(response: 0.54, dampingFraction: 0.58)

        gatherTask?.cancel()
        gatherTask = Task { @MainActor in
            for (index, name) in launchOrder.enumerated() {
                if index > 0 {
                    try? await Task.sleep(for: .milliseconds(32))
                }
                guard !Task.isCancelled else { return }
                if let target = nextMap[name] {
                    withAnimation(flightSpring) {
                        placementsByFilename[name] = target
                    }
                }
            }

            // 等待顶张卡片飞抵栈顶瞬间（约 210ms），触发落堆轻软触觉 + 弹性落栈微扩回弹
            try? await Task.sleep(for: .milliseconds(210))
            guard !Task.isCancelled else { return }

            settleHaptic.impactOccurred(intensity: 0.85)
            withAnimation(.spring(response: 0.20, dampingFraction: 0.54)) {
                stackSettleScale = 1.045
            }

            try? await Task.sleep(for: .milliseconds(115))
            guard !Task.isCancelled else { return }
            withAnimation(.spring(response: 0.22, dampingFraction: 0.62)) {
                stackSettleScale = 0.985
            }

            try? await Task.sleep(for: .milliseconds(115))
            guard !Task.isCancelled else { return }
            withAnimation(.spring(response: 0.28, dampingFraction: 0.78)) {
                stackSettleScale = 1.0
            }
            gatherTask = nil
        }
    }

    // MARK: - 动作：轻点堆叠翻看下一张（切至堆底）

    private func cycleStackTopCard(groupID: String) {
        let groupMembers = members(inGroup: groupID)
        guard groupMembers.count > 1, !isCycling, let top = groupMembers.first else { return }

        isCycling = true
        dismissStackHintIfNeeded()
        UIImpactFeedbackGenerator(style: .light).impactOccurred()

        let applyCycle: @MainActor () -> Void = {
            var nextMap = placementsByFilename
            let minZ = groupMembers.map(\.zOrder).min() ?? 0
            for member in groupMembers {
                guard var item = nextMap[member.filename] else { continue }
                if member.filename == top.filename {
                    item.zOrder = minZ
                } else {
                    item.zOrder += 1
                }
                nextMap[member.filename] = item
            }
            restackGroupAngles(in: &nextMap, groupID: groupID)
            placementsByFilename = nextMap
            persistPlacements(nextMap)

            let updatedOrder = filenames.sorted { lhs, rhs in
                let lz = nextMap[lhs]?.zOrder ?? 0
                let rz = nextMap[rhs]?.zOrder ?? 0
                if lz != rz { return lz > rz }
                return lhs < rhs
            }
            onCycleOrder(updatedOrder)
        }

        if reduceMotion {
            applyCycle()
            isCycling = false
            return
        }

        cyclingFilename = top.filename
        withAnimation(.easeOut(duration: 0.16)) {
            cycleOffset = CGSize(width: 88, height: -14)
            cycleRotation = 11.5
            cycleOpacity = 0.78
        }

        cycleTask?.cancel()
        cycleTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(160))
            guard !Task.isCancelled else { return }

            withAnimation(.spring(response: 0.42, dampingFraction: 0.76)) {
                applyCycle()
                cycleOffset = .zero
                cycleRotation = 0
                cycleOpacity = 1.0
            }

            try? await Task.sleep(for: .milliseconds(140))
            guard !Task.isCancelled else { return }
            cyclingFilename = nil
            isCycling = false
        }
    }

    // MARK: - 坐标、倾角、缩放与堆叠分组辅助

    private func cardDisplayCenter(
        filename: String,
        placement: PhotoCanvasPlacement,
        groupInfo: StackMembershipInfo,
        metrics: PhotoStageMetrics,
        stageSize: CGSize
    ) -> CGPoint {
        if let drag = activeDrag, drag.filename == filename {
            return draggedVisualCenter(drag: drag, field: magneticField, metrics: metrics)
        }

        let anchor = stagePoint(for: placement, stageSize: stageSize, metrics: metrics)
        let stackOffset = PhotoPhysicsEngine.stackOffset(forDepth: groupInfo.depth)
        var point = CGPoint(x: anchor.x + stackOffset.width, y: anchor.y + stackOffset.height)

        // 同叠底层照片随顶层拖拽产生细腻纸面摩擦微动
        if let drag = activeDrag,
           drag.startedStackGroupID == placement.stackGroupID,
           groupInfo.depth > 0 {
            let damp = 0.11 / CGFloat(min(groupInfo.depth, 3))
            point.x += max(-10, min(10, drag.translation.width * damp))
            point.y += max(-8, min(8, drag.translation.height * damp))
        }

        // 牛顿第三定律：处于磁吸感应场的目标照片朝接近者产生柔和微倾牵引
        if let drag = activeDrag,
           let field = magneticField,
           field.targetGroupID == placement.stackGroupID {
            let dragCenter = rawDraggedCenter(for: drag, metrics: metrics)
            let vx = dragCenter.x - anchor.x
            let vy = dragCenter.y - anchor.y
            let dist = max(1, hypot(vx, vy))
            let lean = 6.0 * field.proximity * field.proximity
            point.x += (vx / dist) * lean
            point.y += (vy / dist) * lean
        }

        if cyclingFilename == filename {
            point.x += cycleOffset.width
            point.y += cycleOffset.height
        }

        return point
    }

    private func cardDisplayAngle(
        filename: String,
        placement: PhotoCanvasPlacement,
        groupInfo: StackMembershipInfo
    ) -> Double {
        if let drag = activeDrag, drag.filename == filename {
            return placement.angle * 0.35 + drag.torqueAngle
        }
        if cyclingFilename == filename {
            return placement.angle + cycleRotation
        }
        if groupInfo.count > 1 {
            return PhotoPhysicsEngine.stackAngle(forDepth: groupInfo.depth, filename: filename)
        }
        return placement.angle
    }

    private func cardDisplayScale(
        groupInfo: StackMembershipInfo,
        metrics: PhotoStageMetrics,
        isDragging: Bool,
        isMagneticTarget: Bool
    ) -> CGFloat {
        let depthTaper = max(0.90, 1.0 - CGFloat(min(groupInfo.depth, 4)) * 0.024)
        let liftFactor: CGFloat
        if isDragging {
            liftFactor = 1.07
        } else if isMagneticTarget && groupInfo.depth == 0 {
            liftFactor = 1.0 + 0.032 * (magneticField?.proximity ?? 0)
        } else {
            liftFactor = 1.0
        }
        let settleFactor: CGFloat = isDragging ? 1.0 : stackSettleScale
        return metrics.layoutScale * depthTaper * liftFactor * settleFactor
    }

    private func rawDraggedCenter(for drag: ActivePhotoDrag, metrics: PhotoStageMetrics) -> CGPoint {
        let rawX = drag.startOffset.x + drag.translation.width
        let rawY = drag.startOffset.y + drag.translation.height
        return CGPoint(
            x: PhotoPhysicsEngine.rubberBand(rawX, limit: metrics.safeMaxX + 10),
            y: PhotoPhysicsEngine.rubberBand(rawY, limit: metrics.safeMaxY + 10)
        )
    }

    private func draggedVisualCenter(
        drag: ActivePhotoDrag,
        field: MagneticFieldState?,
        metrics: PhotoStageMetrics
    ) -> CGPoint {
        let raw = rawDraggedCenter(for: drag, metrics: metrics)
        guard let field else { return raw }
        return CGPoint(
            x: raw.x + field.pullOffset.width,
            y: raw.y + field.pullOffset.height
        )
    }

    private func stagePoint(
        for placement: PhotoCanvasPlacement,
        stageSize: CGSize,
        metrics: PhotoStageMetrics
    ) -> CGPoint {
        let rawX = CGFloat(placement.normX) * stageSize.width
        let rawY = CGFloat(placement.normY) * stageSize.height
        return CGPoint(
            x: max(-metrics.safeMaxX, min(metrics.safeMaxX, rawX)),
            y: max(-metrics.safeMaxY, min(metrics.safeMaxY, rawY))
        )
    }

    private func normalizedX(for stageOffsetX: CGFloat, stageWidth: CGFloat) -> Double {
        guard stageWidth > 0 else { return 0 }
        let ratio = Double(stageOffsetX / stageWidth)
        return max(-0.42, min(0.42, ratio))
    }

    private func normalizedY(for stageOffsetY: CGFloat, stageHeight: CGFloat) -> Double {
        guard stageHeight > 0 else { return 0 }
        let ratio = Double(stageOffsetY / stageHeight)
        return max(-0.42, min(0.42, ratio))
    }

    private func buildStackGroupLookup() -> [String: StackMembershipInfo] {
        var grouped: [String: [PhotoCanvasPlacement]] = [:]
        for filename in filenames {
            let placement = resolvedPlacement(for: filename)
            grouped[placement.stackGroupID, default: []].append(placement)
        }

        var result: [String: StackMembershipInfo] = [:]
        for (groupID, members) in grouped {
            let sorted = members.sorted { lhs, rhs in
                if lhs.zOrder != rhs.zOrder { return lhs.zOrder > rhs.zOrder }
                return lhs.filename < rhs.filename
            }
            for (depth, item) in sorted.enumerated() {
                result[item.filename] = StackMembershipInfo(
                    groupID: groupID,
                    depth: depth,
                    count: sorted.count
                )
            }
        }
        return result
    }

    private func members(inGroup groupID: String) -> [PhotoCanvasPlacement] {
        filenames
            .map { resolvedPlacement(for: $0) }
            .filter { $0.stackGroupID == groupID }
            .sorted { lhs, rhs in
                if lhs.zOrder != rhs.zOrder { return lhs.zOrder > rhs.zOrder }
                return lhs.filename < rhs.filename
            }
    }

    private func otherStackAnchors(
        excludingFilename: String,
        stageSize: CGSize,
        metrics: PhotoStageMetrics
    ) -> [StackAnchorCandidate] {
        var topByGroup: [String: PhotoCanvasPlacement] = [:]
        for filename in filenames where filename != excludingFilename {
            let placement = resolvedPlacement(for: filename)
            if let existing = topByGroup[placement.stackGroupID] {
                if placement.zOrder > existing.zOrder {
                    topByGroup[placement.stackGroupID] = placement
                }
            } else {
                topByGroup[placement.stackGroupID] = placement
            }
        }
        return topByGroup.map { groupID, topPlacement in
            StackAnchorCandidate(
                groupID: groupID,
                anchor: stagePoint(for: topPlacement, stageSize: stageSize, metrics: metrics)
            )
        }
    }

    private func otherStackAnchors(
        excludingGroupID: String,
        stageSize: CGSize,
        metrics: PhotoStageMetrics
    ) -> [StackAnchorCandidate] {
        var topByGroup: [String: PhotoCanvasPlacement] = [:]
        for filename in filenames {
            let placement = resolvedPlacement(for: filename)
            guard placement.stackGroupID != excludingGroupID else { continue }
            if let existing = topByGroup[placement.stackGroupID] {
                if placement.zOrder > existing.zOrder {
                    topByGroup[placement.stackGroupID] = placement
                }
            } else {
                topByGroup[placement.stackGroupID] = placement
            }
        }
        return topByGroup.map { groupID, topPlacement in
            StackAnchorCandidate(
                groupID: groupID,
                anchor: stagePoint(for: topPlacement, stageSize: stageSize, metrics: metrics)
            )
        }
    }

    private func willBeScatteredAfterDetaching(filename: String) -> Bool {
        guard filenames.count > 1 else { return false }
        var groups = Set<String>()
        for other in filenames where other != filename {
            groups.insert(resolvedPlacement(for: other).stackGroupID)
        }
        return !groups.isEmpty
    }

    private func nextTopZOrder() -> Int {
        (placementsByFilename.values.map(\.zOrder).max() ?? 0) + 1
    }

    private func promoteToTopZOrderIfNeeded(filename: String) {
        let current = resolvedPlacement(for: filename)
        let maxOtherZ = placementsByFilename.reduce(Int.min) { acc, entry in
            entry.key == filename ? acc : max(acc, entry.value.zOrder)
        }
        guard current.zOrder <= maxOtherZ else { return }
        var promoted = current
        promoted.zOrder = maxOtherZ + 1
        placementsByFilename[filename] = promoted
    }

    private func restackGroupAngles(
        in map: inout [String: PhotoCanvasPlacement],
        groupID: String
    ) {
        let groupItems = filenames
            .compactMap { map[$0] }
            .filter { $0.stackGroupID == groupID }
            .sorted { lhs, rhs in
                if lhs.zOrder != rhs.zOrder { return lhs.zOrder > rhs.zOrder }
                return lhs.filename < rhs.filename
            }

        for (depth, item) in groupItems.enumerated() {
            var copy = item
            copy.angle = PhotoPhysicsEngine.stackAngle(forDepth: depth, filename: item.filename)
            map[item.filename] = copy
        }
    }

    private func resolvedPlacement(for filename: String) -> PhotoCanvasPlacement {
        if let existing = placementsByFilename[filename] {
            return existing
        }
        let idx = filenames.firstIndex(of: filename) ?? 0
        return PhotoCanvasPlacement(
            filename: filename,
            normX: 0,
            normY: 0,
            angle: PhotoPhysicsEngine.stackAngle(forDepth: idx, filename: filename),
            stackGroupID: PhotoPhysicsEngine.defaultStackGroupID,
            zOrder: max(1, filenames.count - idx)
        )
    }

    // MARK: - 状态对齐与持久化

    private func reconcilePlacements(loadFromDisk: Bool) {
        let validSet = Set(filenames)
        var map: [String: PhotoCanvasPlacement]

        if loadFromDisk {
            let saved = JournalPhotoStore.loadLayout(dayNumber: dayNumber)
            map = Dictionary(saved.map { ($0.filename, $0) }, uniquingKeysWith: { _, latest in latest })
        } else {
            map = placementsByFilename
        }

        let originalCount = map.count
        map = map.filter { validSet.contains($0.key) }
        var didMutate = (map.count != originalCount)

        let missing = filenames.filter { map[$0] == nil }
        if !missing.isEmpty {
            didMutate = true
            let existingGroups = Set(map.values.map(\.stackGroupID))
            let targetGroupID: String
            let targetNormX: Double
            let targetNormY: Double

            if existingGroups.count == 1,
               let onlyGroup = existingGroups.first,
               let anchor = map.values.first {
                // 已有照片整齐叠成一叠时，新照片顺滑磁吸落到这一叠顶上
                targetGroupID = onlyGroup
                targetNormX = anchor.normX
                targetNormY = anchor.normY
            } else {
                // 全新日期或已有散落态时，本次新添的照片默认磁吸在同一叠居中呈现
                targetGroupID = existingGroups.isEmpty
                    ? PhotoPhysicsEngine.defaultStackGroupID
                    : "stack-\(UUID().uuidString.prefix(8))"
                targetNormX = 0
                targetNormY = 0
            }

            var topZ = (map.values.map(\.zOrder).max() ?? 0) + 1
            for name in missing.reversed() {
                map[name] = PhotoCanvasPlacement(
                    filename: name,
                    normX: targetNormX,
                    normY: targetNormY,
                    angle: 0,
                    stackGroupID: targetGroupID,
                    zOrder: topZ
                )
                topZ += 1
            }
            restackGroupAngles(in: &map, groupID: targetGroupID)
        }

        placementsByFilename = map
        if didMutate {
            persistPlacements(map)
        }
    }

    private func persistPlacements(_ map: [String: PhotoCanvasPlacement]) {
        let ordered = filenames.compactMap { map[$0] }
        JournalPhotoStore.saveLayout(ordered, dayNumber: dayNumber)
    }

    private func dismissStackHintIfNeeded() {
        guard !hasDismissedStackHint else { return }
        if reduceMotion {
            hasDismissedStackHint = true
        } else {
            withAnimation(.easeOut(duration: 0.32)) {
                hasDismissedStackHint = true
            }
        }
    }

    private func cancelGatherAnimations() {
        gatherTask?.cancel()
        gatherTask = nil
        gatherButtonTask?.cancel()
        gatherButtonTask = nil
        isGathering = false
        gatherButtonBounce = 1.0
        stackSettleScale = 1.0
    }

    private func setDragActive(_ active: Bool) {
        guard isReportingDragActive != active else { return }
        isReportingDragActive = active
        onDragStateChange?(active)
    }

    private func cancelActiveInteractions() {
        activeDrag = nil
        magneticField = nil
        setDragActive(false)
        cyclingFilename = nil
        cycleOffset = .zero
        cycleRotation = 0
        cycleOpacity = 1.0
        isCycling = false
        cycleTask?.cancel()
        cycleTask = nil
        reboundTask?.cancel()
        reboundTask = nil
        cancelGatherAnimations()
    }

    // MARK: - 图片读取与 PhotosPicker 异步导入

    private func syncImages() {
        imageLoadTask?.cancel()
        imageLoadTask = nil

        let validSet = Set(filenames)
        loadedImages = loadedImages.filter { validSet.contains($0.key) }

        var missing: [String] = []
        for filename in filenames where loadedImages[filename] == nil {
            if let cached = JournalPhotoStore.cachedImage(filename: filename, dayNumber: dayNumber) {
                loadedImages[filename] = cached
            } else {
                missing.append(filename)
            }
        }

        guard !missing.isEmpty else { return }
        let targetDay = dayNumber
        let missingNames = missing
        imageLoadTask = Task { @MainActor in
            let fetched = await JournalPhotoStore.loadImagesAsync(filenames: missingNames, dayNumber: targetDay)
            guard !Task.isCancelled, targetDay == dayNumber else { return }
            let currentSet = Set(filenames)
            for (name, img) in fetched where currentSet.contains(name) {
                loadedImages[name] = img
            }
            imageLoadTask = nil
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
        cancelActiveInteractions()
        viewerInitialFilename = filename
        showingViewer = true
    }
}

// MARK: - 单张手绘拍立得卡片视图（Equatable 避免 120Hz 拖拽时静止卡片重复重建）

@MainActor
private struct PolaroidCardView: View, Equatable {
    let filename: String
    let image: UIImage?
    let cardSize: CGSize
    let photoSize: CGSize
    let chinHeight: CGFloat
    let seed: CGFloat
    let showsTape: Bool
    let isTopInStack: Bool
    let stackCount: Int
    let isDragging: Bool
    let isInteractive: Bool
    let showsStackHint: Bool
    let magneticHighlightProximity: CGFloat
    let palette: SurfacePalette

    nonisolated static func == (lhs: PolaroidCardView, rhs: PolaroidCardView) -> Bool {
        lhs.filename == rhs.filename
            && lhs.image === rhs.image
            && lhs.cardSize == rhs.cardSize
            && lhs.photoSize == rhs.photoSize
            && lhs.chinHeight == rhs.chinHeight
            && lhs.seed == rhs.seed
            && lhs.showsTape == rhs.showsTape
            && lhs.isTopInStack == rhs.isTopInStack
            && lhs.stackCount == rhs.stackCount
            && lhs.isDragging == rhs.isDragging
            && lhs.isInteractive == rhs.isInteractive
            && lhs.showsStackHint == rhs.showsStackHint
            && lhs.magneticHighlightProximity == rhs.magneticHighlightProximity
            && lhs.palette.isDark == rhs.palette.isDark
            && lhs.palette.inkHex == rhs.palette.inkHex
            && lhs.palette.background == rhs.palette.background
            && lhs.palette.seal == rhs.palette.seal
    }

    private var polaroidPaperColor: Color {
        palette.isDark ? Color(hex: 0xEFEAE0) : Color(hex: 0xFFFDF8)
    }

    private var polaroidBorderInk: Color {
        palette.isDark ? Color(hex: 0x2A2622).opacity(0.32) : palette.ink.opacity(0.28)
    }

    var body: some View {
        let horizontalInset = max(6, (cardSize.width - photoSize.width) * 0.5)
        let shadowOpacity: Double = {
            if !isInteractive {
                return isTopInStack ? (palette.isDark ? 0.16 : 0.06) : (palette.isDark ? 0.08 : 0.03)
            }
            if isDragging {
                return palette.isDark ? 0.48 : 0.24
            }
            if isTopInStack {
                return palette.isDark ? 0.34 : 0.14
            }
            return palette.isDark ? 0.22 : 0.08
        }()
        let shadowRadius: CGFloat = !isInteractive
            ? (isTopInStack ? 3 : 1.5)
            : (isDragging ? 16 : (isTopInStack ? 8 : 4))
        let shadowY: CGFloat = !isInteractive
            ? (isTopInStack ? 1.5 : 0.8)
            : (isDragging ? 11 : (isTopInStack ? 5 : 2.5))

        ZStack(alignment: .top) {
            VStack(spacing: 0) {
                Group {
                    if let image {
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFill()
                    } else {
                        ZStack {
                            palette.background.opacity(0.55)
                            GrugIcon(.photo, size: 22, lineWidth: 1.45)
                                .foregroundStyle(palette.soft.opacity(0.55))
                        }
                    }
                }
                .frame(width: photoSize.width, height: photoSize.height)
                .clipped()
                .clipShape(SketchFrame(wobble: 0.85, seed: seed + 1.1))
                .overlay(
                    SketchFrame(wobble: 0.85, seed: seed + 1.1)
                        .stroke(
                            polaroidBorderInk.opacity(0.55),
                            style: StrokeStyle(lineWidth: 0.85, lineCap: .round, lineJoin: .round)
                        )
                )
                .padding(.top, horizontalInset)
                .padding(.horizontal, horizontalInset)

                // 拍立得底部留白下巴：极淡单行轻提示，首次翻牌或快滑散开后自动淡隐，留出呼吸感
                HStack(spacing: 4) {
                    if isInteractive, isTopInStack, stackCount > 1, !isDragging, showsStackHint {
                        Text(cardSize.width >= 132 ? "点翻 · 滑散" : "滑散")
                            .font(GrugFont.fixed(size: 9))
                            .foregroundStyle(Color(hex: 0x6E665C).opacity(0.56))
                            .lineLimit(1)
                            .minimumScaleFactor(0.85)
                            .allowsTightening(true)
                            .transition(.opacity)
                    }
                    Spacer(minLength: 2)
                    if isTopInStack, stackCount > 1 {
                        Text("\(stackCount)叠")
                            .font(GrugFont.fixed(size: 9.5))
                            .foregroundStyle(Color(hex: 0x5A534B).opacity(isInteractive ? 0.78 : 0.56))
                            .lineLimit(1)
                    }
                }
                .padding(.horizontal, horizontalInset + 2)
                .frame(height: chinHeight)
            }
            .frame(width: cardSize.width, height: cardSize.height)
            .background(
                SketchFrame(wobble: 1.65, seed: seed)
                    .fill(polaroidPaperColor)
            )
            .overlay(
                SketchFrame(wobble: 1.65, seed: seed)
                    .stroke(
                        polaroidBorderInk,
                        style: StrokeStyle(lineWidth: 1.2, lineCap: .round, lineJoin: .round)
                    )
            )
            .overlay {
                if isInteractive, magneticHighlightProximity > 0.01 {
                    // 磁吸目标外圈轻盈虚线光晕提示
                    SketchFrame(wobble: 1.8, seed: seed + 3.9)
                        .stroke(
                            palette.seal.opacity(0.30 + 0.42 * Double(magneticHighlightProximity)),
                            style: StrokeStyle(
                                lineWidth: 1.45,
                                lineCap: .round,
                                lineJoin: .round,
                                dash: [5, 4]
                            )
                        )
                        .padding(-4)
                        .allowsHitTesting(false)
                } else if !isInteractive, isTopInStack {
                    // 涂鸦态极淡手绘虚框轮廓：柔和表明照片已压稳在画纸上锁定，可安心围绕或跨画面涂鸦
                    SketchFrame(wobble: 1.55, seed: seed + 5.1)
                        .stroke(
                            palette.ink.opacity(palette.isDark ? 0.26 : 0.20),
                            style: StrokeStyle(
                                lineWidth: 1.05,
                                lineCap: .round,
                                lineJoin: .round,
                                dash: [4.5, 4.5]
                            )
                        )
                        .padding(-3.5)
                        .allowsHitTesting(false)
                }
            }
            .shadow(
                color: Color.black.opacity(shadowOpacity),
                radius: shadowRadius,
                x: 0,
                y: shadowY
            )

            // 顶部半透明手绘和纸胶带 SketchTape
            if showsTape {
                washiTapeView(seed: seed + 2.7, isTop: isTopInStack, cardWidth: cardSize.width)
                    .offset(x: isTopInStack ? -3 : 14, y: -7)
                    .rotationEffect(.degrees(isTopInStack ? -3.2 : 4.0))
            }
        }
    }

    private func washiTapeView(seed: CGFloat, isTop: Bool, cardWidth: CGFloat) -> some View {
        let tapeWidth: CGFloat = max(48, min(62, round(cardWidth * 0.35)))
        return ZStack {
            SketchTape(teethCount: 5, seed: seed)
                .fill(palette.background.opacity(palette.isDark ? 0.26 : 0.44))
            SketchTape(teethCount: 5, seed: seed)
                .fill(palette.seal.opacity(isTop ? 0.24 : 0.15))
            SketchTape(teethCount: 5, seed: seed)
                .stroke(
                    palette.ink.opacity(isTop ? 0.24 : 0.14),
                    style: StrokeStyle(lineWidth: 0.85, lineCap: .round, lineJoin: .round)
                )
        }
        .frame(width: tapeWidth, height: 15)
        .allowsHitTesting(false)
    }
}

// MARK: - 舞台尺寸与物理数据结构

private struct PhotoStageMetrics: Sendable {
    let cardSize: CGSize
    let photoSize: CGSize
    let chinHeight: CGFloat
    let layoutScale: CGFloat
    let safeMaxX: CGFloat
    let safeMaxY: CGFloat

    var effectiveCardWidth: CGFloat { cardSize.width * layoutScale }

    init(stageSize: CGSize, isScattered: Bool) {
        // 适配 360–440pt 宽敞手帐舞台：单张拍立得宽约 min(176, stageWidth * 0.48)，
        // 并同步受限于舞台高度比例，留足大片呼吸空白便于涂鸦与快滑散落
        let baseWidth: CGFloat = min(176, max(116, min(stageSize.width * 0.48, stageSize.height * 0.48)))
        let inset: CGFloat = max(8, min(10, floor(baseWidth * 0.056)))
        let pWidth = baseWidth - inset * 2
        let pHeight = floor(pWidth * 0.80)
        let chin: CGFloat = baseWidth >= 156 ? 26 : 24
        let baseHeight = inset + pHeight + chin

        self.cardSize = CGSize(width: baseWidth, height: baseHeight)
        self.photoSize = CGSize(width: pWidth, height: pHeight)
        self.chinHeight = chin
        self.layoutScale = isScattered ? 0.84 : 1.06

        // 含 ±15° 旋转几何外包盒与顶部和纸胶带留白，确保任何角度与舞台高度都不会裁切出界
        let scaledW = baseWidth * layoutScale
        let scaledH = baseHeight * layoutScale
        let rotatedHalfW = (scaledW * 0.485 + scaledH * 0.13) + 5
        let rotatedHalfH = (scaledH * 0.485 + scaledW * 0.13) + 10

        self.safeMaxX = max(4, min(stageSize.width * 0.42, stageSize.width * 0.5 - rotatedHalfW))
        self.safeMaxY = max(4, min(stageSize.height * 0.42, stageSize.height * 0.5 - rotatedHalfH))
    }
}

private struct StackMembershipInfo: Sendable {
    let groupID: String
    let depth: Int
    let count: Int
}

private struct StackAnchorCandidate: Sendable {
    let groupID: String
    let anchor: CGPoint
}

private struct ActivePhotoDrag: Sendable {
    let filename: String
    let startOffset: CGPoint
    var translation: CGSize
    var velocity: CGSize
    var torqueAngle: Double
    let startedStackGroupID: String
    let startedStackCount: Int
    var hasExitedInitialStack: Bool
    let candidateAnchors: [StackAnchorCandidate]
}

private struct MagneticFieldState: Equatable, Sendable {
    let targetGroupID: String
    let targetAnchor: CGPoint
    let pullOffset: CGSize
    let proximity: CGFloat
    let distance: CGFloat
}

// MARK: - 2D 物理规则引擎（纯计算，确定性 & 并发安全）

private enum PhotoPhysicsEngine {

    static let defaultStackGroupID = "stack-root"

    // 核心物理参数
    static let fastFlickSpeedThreshold: CGFloat = 520
    static let fastFlickMomentumThreshold: CGFloat = 120
    static let magneticSenseRadius: CGFloat = 76
    static let magneticSnapRadius: CGFloat = 64
    static let initialStackExitDistance: CGFloat = 34
    static let momentumFrictionFactor: CGFloat = 0.14
    static let boundaryRestitution: CGFloat = 0.28
    static let maxDragTorqueDegrees: Double = 18.0
    static let maxScatterAngleDegrees: Double = 15.0

    // 成叠微微错落倾角序列（-6° / +4.5° / -2.5° / +5°）与叠层偏移
    static let stackAngles: [Double] = [-2.5, 4.5, -6.0, 5.0]
    static let stackOffsets: [CGSize] = [
        CGSize(width: 0, height: 0),
        CGSize(width: -5.0, height: 3.5),
        CGSize(width: 5.5, height: 6.0),
        CGSize(width: -3.5, height: 8.5),
        CGSize(width: 2.5, height: 10.0)
    ]

    static func stackAngle(forDepth depth: Int, filename: String) -> Double {
        let base = stackAngles[depth % stackAngles.count]
        if depth < stackAngles.count {
            return base
        }
        let jitter = (unitRandom(for: filename, salt: depth &+ 17) - 0.5) * 2.2
        return base + jitter
    }

    static func stackOffset(forDepth depth: Int) -> CGSize {
        let idx = min(max(0, depth), stackOffsets.count - 1)
        return stackOffsets[idx]
    }

    static func newSoloGroupID(for filename: String) -> String {
        "solo-\(UUID().uuidString.prefix(8))-\(stableHash(filename, salt: 3) % 997)"
    }

    /// 快滑断开堆叠判定：瞬时速度 > 520pt/s 或动量预测终点差 > 120pt。
    static func isFastFlick(
        translation: CGSize,
        predictedEndTranslation: CGSize,
        velocity: CGSize
    ) -> Bool {
        let speed = hypot(velocity.width, velocity.height)
        let momentumDelta = hypot(
            predictedEndTranslation.width - translation.width,
            predictedEndTranslation.height - translation.height
        )
        return speed > fastFlickSpeedThreshold || momentumDelta > fastFlickMomentumThreshold
    }

    /// 捏持拖拽水平速度扭矩倾角（平滑低通滤波，严格限制在 ±18° 内）。
    static func torqueAngle(horizontalVelocity: CGFloat, previousAngle: Double) -> Double {
        let target = Double(horizontalVelocity / 52.0)
        let clamped = min(maxDragTorqueDegrees, max(-maxDragTorqueDegrees, target))
        return previousAngle * 0.62 + clamped * 0.38
    }

    /// 边缘拖拽柔韧橡皮筋阻尼（拖动时也不至于飞出画布外）。
    static func rubberBand(_ value: CGFloat, limit: CGFloat) -> CGFloat {
        guard limit > 0 else { return 0 }
        let absValue = abs(value)
        if absValue <= limit { return value }
        let excess = absValue - limit
        let damped = limit + (excess * 0.24) / (1.0 + excess / 72.0)
        return value >= 0 ? damped : -damped
    }

    /// 76pt 磁吸感应场评估：非线性引力牵引（靠近时向目标中心轻拉 18%–45%）。
    static func evaluateMagneticField(
        for rawCenter: CGPoint,
        startedStackGroupID: String,
        hasExitedInitialStack: Bool,
        candidateAnchors: [StackAnchorCandidate]
    ) -> MagneticFieldState? {
        var best: (groupID: String, anchor: CGPoint, distance: CGFloat)?

        for candidate in candidateAnchors {
            if candidate.groupID == startedStackGroupID && !hasExitedInitialStack {
                continue
            }
            let dist = hypot(candidate.anchor.x - rawCenter.x, candidate.anchor.y - rawCenter.y)
            if dist < magneticSenseRadius {
                if best == nil || dist < (best?.distance ?? .greatestFiniteMagnitude) {
                    best = (candidate.groupID, candidate.anchor, dist)
                }
            }
        }

        guard let match = best else { return nil }
        let proximity = max(0, min(1, 1.0 - match.distance / magneticSenseRadius))
        // 非线性引力曲线：进入 76pt 边缘时轻拉 18%，趋近中心时平滑增强至 45%
        let pullFactor = 0.18 + 0.27 * proximity * proximity
        let pullOffset = CGSize(
            width: (match.anchor.x - rawCenter.x) * pullFactor,
            height: (match.anchor.y - rawCenter.y) * pullFactor
        )
        return MagneticFieldState(
            targetGroupID: match.groupID,
            targetAnchor: match.anchor,
            pullOffset: pullOffset,
            proximity: proximity,
            distance: match.distance
        )
    }

    /// 64pt 松手磁吸扣合目标查找。
    static func findSnapTarget(
        for dropCenter: CGPoint,
        candidateAnchors: [StackAnchorCandidate]
    ) -> (groupID: String, anchor: CGPoint)? {
        var best: (groupID: String, anchor: CGPoint, distance: CGFloat)?
        for candidate in candidateAnchors {
            let dist = hypot(candidate.anchor.x - dropCenter.x, candidate.anchor.y - dropCenter.y)
            if dist < magneticSnapRadius {
                if best == nil || dist < (best?.distance ?? .greatestFiniteMagnitude) {
                    best = (candidate.groupID, candidate.anchor, dist)
                }
            }
        }
        guard let match = best else { return nil }
        return (match.groupID, match.anchor)
    }

    /// 松手摩擦减速惯性滑行（displacement = velocity * 0.14）与画布边缘阻尼轻弹。
    static func glideAndRebound(
        from releaseCenter: CGPoint,
        velocity: CGSize,
        safeMaxX: CGFloat,
        safeMaxY: CGFloat
    ) -> (wallKiss: CGPoint?, finalPoint: CGPoint, hitBoundary: Bool) {
        let glideDX = max(-320, min(320, velocity.width * momentumFrictionFactor))
        let glideDY = max(-320, min(320, velocity.height * momentumFrictionFactor))
        let projectedX = releaseCenter.x + glideDX
        let projectedY = releaseCenter.y + glideDY

        var finalX = projectedX
        var finalY = projectedY
        var maxOverflow: CGFloat = 0

        if projectedX > safeMaxX {
            let over = projectedX - safeMaxX
            maxOverflow = max(maxOverflow, over)
            finalX = max(-safeMaxX, safeMaxX - min(over * boundaryRestitution, 24))
        } else if projectedX < -safeMaxX {
            let over = -safeMaxX - projectedX
            maxOverflow = max(maxOverflow, over)
            finalX = min(safeMaxX, -safeMaxX + min(over * boundaryRestitution, 24))
        }

        if projectedY > safeMaxY {
            let over = projectedY - safeMaxY
            maxOverflow = max(maxOverflow, over)
            finalY = max(-safeMaxY, safeMaxY - min(over * boundaryRestitution, 20))
        } else if projectedY < -safeMaxY {
            let over = -safeMaxY - projectedY
            maxOverflow = max(maxOverflow, over)
            finalY = min(safeMaxY, -safeMaxY + min(over * boundaryRestitution, 20))
        }

        let hitBoundary = maxOverflow > 0.5
        let wallKiss: CGPoint? = maxOverflow > 8
            ? CGPoint(
                x: max(-safeMaxX, min(safeMaxX, projectedX)),
                y: max(-safeMaxY, min(safeMaxY, projectedY))
            )
            : nil

        return (
            wallKiss: wallKiss,
            finalPoint: CGPoint(x: finalX, y: finalY),
            hitBoundary: hitBoundary
        )
    }

    /// 自由滑行停稳后的自然微倾角。
    static func settledAngle(
        currentAngle: Double,
        horizontalVelocity: CGFloat,
        filename: String
    ) -> Double {
        let impulseSpin = Double(horizontalVelocity) * 0.0075
        let micro = (unitRandom(for: filename, salt: 53) - 0.5) * 3.0
        let raw = currentAngle * 0.72 + impulseSpin + micro
        return max(-14.0, min(14.0, raw))
    }

    /// 快滑断开堆叠物理散落解算：
    /// 主滑动方向冲量 + 黄金角散射 + 14 轮成对排斥防重叠 + 严格安全边界钳制 + 自然倾角（-15° ... +15°）。
    static func scatterLayout(
        for members: [String],
        otherAnchors: [CGPoint],
        origin: CGPoint,
        flickVelocity: CGSize,
        flickTranslation: CGSize,
        safeMaxX: CGFloat,
        safeMaxY: CGFloat,
        cardWidth: CGFloat,
        nonce: Int
    ) -> [String: (point: CGPoint, angle: Double)] {
        guard !members.isEmpty else { return [:] }

        let vx = hypot(flickVelocity.width, flickVelocity.height) > 40
            ? flickVelocity.width
            : flickTranslation.width
        let vy = hypot(flickVelocity.width, flickVelocity.height) > 40
            ? flickVelocity.height
            : flickTranslation.height
        let vLen = max(1, hypot(vx, vy))
        let dirX = vx / vLen
        let dirY = vy / vLen
        let baseTheta = atan2(Double(dirY), Double(dirX))
        let impulseScale = min(1.35, max(0.75, Double(hypot(flickVelocity.width, flickVelocity.height) / 850.0)))

        let goldenAngle = 2.399963229728653
        let count = members.count
        var points: [CGPoint] = []
        points.reserveCapacity(count)

        for (index, name) in members.enumerated() {
            let rRand = unitRandom(for: name, salt: nonce &* 37 &+ index &* 13 &+ 7)
            let aRand = unitRandom(for: name, salt: nonce &* 59 &+ index &* 29 &+ 11)

            // 首张沿快滑方向主冲量射出，其余按黄金角 + 哈希微扰向四周自然散开
            let theta: Double
            let radialFraction: Double
            if index == 0 {
                theta = baseTheta + (aRand - 0.5) * 0.42
                radialFraction = min(0.98, 0.74 + 0.18 * rRand * impulseScale)
            } else {
                theta = baseTheta + Double(index) * goldenAngle + (aRand - 0.5) * 0.55
                let baseRadius = 0.56 + 0.36 * sqrt(Double(index) / Double(max(1, count - 1)))
                radialFraction = min(0.98, max(0.45, baseRadius + (rRand - 0.5) * 0.18))
            }

            let impulseBiasX = dirX * safeMaxX * CGFloat(0.18 * impulseScale) * (index == 0 ? 1.25 : 0.45)
            let impulseBiasY = dirY * safeMaxY * CGFloat(0.18 * impulseScale) * (index == 0 ? 1.25 : 0.45)

            let rawX = origin.x * 0.25 + CGFloat(cos(theta) * radialFraction) * safeMaxX + impulseBiasX
            let rawY = origin.y * 0.25 + CGFloat(sin(theta) * radialFraction) * safeMaxY + impulseBiasY
            points.append(
                CGPoint(
                    x: max(-safeMaxX, min(safeMaxX, rawX)),
                    y: max(-safeMaxY, min(safeMaxY, rawY))
                )
            )
        }

        // 成对排斥解算（结合 360–440pt 宽敞舞台按张数动态拉大最小排斥间距，
        // 始终跨出 76pt 磁吸场，让散落后的多张照片保留舒展呼吸感与涂鸦留白）
        let maxPossibleSpan = hypot(safeMaxX * 1.88, safeMaxY * 1.88)
        let countScale: CGFloat = count <= 3 ? 0.96 : (count == 4 ? 0.88 : 0.82)
        let minFloor: CGFloat = count <= 3 ? 96 : 88
        let desiredMinDist = min(max(minFloor, cardWidth * countScale), maxPossibleSpan * 0.76)

        for _ in 0..<16 {
            for i in 0..<count {
                for j in (i + 1)..<count {
                    let dx = points[j].x - points[i].x
                    let dy = points[j].y - points[i].y
                    let dist = hypot(dx, dy)
                    if dist < desiredMinDist {
                        let ux: CGFloat
                        let uy: CGFloat
                        if dist > 0.01 {
                            ux = dx / dist
                            uy = dy / dist
                        } else {
                            let fallbackAngle = Double(i + j + 1) * goldenAngle
                            ux = CGFloat(cos(fallbackAngle))
                            uy = CGFloat(sin(fallbackAngle))
                        }
                        let push = (desiredMinDist - dist) * 0.42
                        points[i].x -= ux * push
                        points[i].y -= uy * push
                        points[j].x += ux * push
                        points[j].y += uy * push
                    }
                }

                // 与画布上已有的其他照片也保持柔和排斥
                for other in otherAnchors {
                    let dx = points[i].x - other.x
                    let dy = points[i].y - other.y
                    let dist = hypot(dx, dy)
                    let otherClearance = desiredMinDist * 0.82
                    if dist < otherClearance, dist > 0.01 {
                        let push = (otherClearance - dist) * 0.35
                        points[i].x += (dx / dist) * push
                        points[i].y += (dy / dist) * push
                    }
                }
            }

            for i in 0..<count {
                points[i].x = max(-safeMaxX, min(safeMaxX, points[i].x))
                points[i].y = max(-safeMaxY, min(safeMaxY, points[i].y))
            }
        }

        // 基于每张图哈希 + 滑动扭矩赋予自然散落倾角（-15° ... +15°）
        var output: [String: (point: CGPoint, angle: Double)] = [:]
        for (index, name) in members.enumerated() {
            let spinRand = unitRandom(for: name, salt: nonce &* 83 &+ index &* 19 &+ 23)
            let torqueBias = Double(dirX) * (index.isMultiple(of: 2) ? 4.2 : -3.6)
            var angle = (spinRand * 2.0 - 1.0) * 12.8 + torqueBias
            if abs(angle) < 2.4 {
                angle = (angle >= 0 ? 1 : -1) * (2.6 + spinRand * 3.0)
            }
            angle = max(-maxScatterAngleDegrees, min(maxScatterAngleDegrees, angle))
            output[name] = (point: points[index], angle: angle)
        }
        return output
    }

    // MARK: - 确定性 FNV-1a 哈希与伪随机

    static func stableSeed(for filename: String) -> CGFloat {
        CGFloat(stableHash(filename, salt: 0) % 997) / 47.0
    }

    static func stableHash(_ text: String, salt: Int) -> UInt64 {
        var acc: UInt64 = 14_695_981_039_346_656_037 ^ UInt64(bitPattern: Int64(salt))
        for byte in text.utf8 {
            acc ^= UInt64(byte)
            acc = acc &* 1_099_511_628_211
        }
        return acc
    }

    static func unitRandom(for filename: String, salt: Int) -> Double {
        let h = stableHash(filename, salt: salt)
        return Double(h % 10_000) / 10_000.0
    }
}

// MARK: - 磁吸感应场手绘虚弧与小墨星光提示

@MainActor
private struct MagneticAttractionOverlay: View {
    let from: CGPoint
    let to: CGPoint
    let proximity: CGFloat
    let palette: SurfacePalette

    var body: some View {
        let dx = to.x - from.x
        let dy = to.y - from.y
        let length = max(1, hypot(dx, dy))
        let mid = CGPoint(x: (from.x + to.x) * 0.5, y: (from.y + to.y) * 0.5)
        let bow = min(22, max(8, length * 0.26))
        let control = CGPoint(
            x: mid.x + (-dy / length) * bow,
            y: mid.y + (dx / length) * bow
        )
        let curveMid = CGPoint(
            x: 0.25 * from.x + 0.5 * control.x + 0.25 * to.x,
            y: 0.25 * from.y + 0.5 * control.y + 0.25 * to.y
        )

        ZStack {
            Path { path in
                path.move(to: from)
                path.addQuadCurve(to: to, control: control)
            }
            .stroke(
                palette.seal.opacity(0.42 + 0.36 * Double(proximity)),
                style: StrokeStyle(
                    lineWidth: 1.5,
                    lineCap: .round,
                    lineJoin: .round,
                    dash: [4.5, 4.5]
                )
            )

            Circle()
                .fill(palette.seal.opacity(0.68))
                .frame(width: 4.5, height: 4.5)
                .position(to)

            GrugIcon(.sparkle, size: 13, lineWidth: 1.55)
                .foregroundStyle(palette.seal.opacity(0.75 + 0.25 * Double(proximity)))
                .scaleEffect(0.78 + 0.38 * proximity)
                .rotationEffect(.degrees(Double(proximity) * 28.0))
                .position(curveMid)
        }
    }
}

// MARK: - 全屏拍立得大图查看器（含补充贴图与删除确认）

@MainActor
private struct PhotoStackViewerSheet: View {

    let dayNumber: Int
    let filenames: [String]
    let initialFilename: String?
    let palette: SurfacePalette
    let loadedImages: [String: UIImage]
    @Binding var pickerItems: [PhotosPickerItem]
    let isLoadingPicker: Bool
    let onAddCameraPhoto: @MainActor (Data) -> Void
    let onRemovePhoto: @MainActor (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var selectedFilename: String = ""
    @State private var confirmingDelete = false
    @State private var showPhotoLibraryPicker = false
    @State private var showCameraPicker = false
    @State private var cameraNotice: String?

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

                if let cameraNotice {
                    HStack(spacing: 8) {
                        Text(cameraNotice)
                            .grugText(.caption)
                            .foregroundStyle(palette.ink)
                        Spacer(minLength: 4)
                        Button("知道了") {
                            self.cameraNotice = nil
                        }
                        .font(GrugFont.micro)
                        .foregroundStyle(palette.seal)
                        .buttonStyle(.grugPress)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(
                        SketchCardBackground(
                            fill: palette.seal.opacity(0.10),
                            border: palette.seal.opacity(0.35),
                            lineWidth: 1.25,
                            seed: 3.9
                        )
                    )
                }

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
        .photosPicker(
            isPresented: $showPhotoLibraryPicker,
            selection: $pickerItems,
            maxSelectionCount: 6,
            matching: .images
        )
        .fullScreenCover(isPresented: $showCameraPicker) {
            CameraImagePicker(
                onCapture: { capturedData in
                    showCameraPicker = false
                    onAddCameraPhoto(capturedData)
                },
                onCancel: {
                    showCameraPicker = false
                }
            )
            .ignoresSafeArea()
        }
    }

    private func openCameraFromViewer() {
        cameraNotice = nil
        Task { @MainActor in
            switch await CameraAccessHelper.requestAccessIfNeeded() {
            case .authorized:
                showCameraPicker = true
            case .unavailable:
                cameraNotice = "当前设备暂时打不开相机，试试从相册选图吧。"
            case .denied:
                cameraNotice = "请在系统设置里允许「小石记」使用相机，或从相册选图。"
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
                        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.22)) {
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
                HStack(spacing: 10) {
                    Menu {
                        Button {
                            openCameraFromViewer()
                        } label: {
                            Label("拍一张", systemImage: "camera")
                        }

                        Button {
                            showPhotoLibraryPicker = true
                        } label: {
                            Label("从相册选", systemImage: "photo.on.rectangle")
                        }
                    } label: {
                        HStack(spacing: 6) {
                            if isLoadingPicker {
                                GrugLottieView(.loading, loopMode: .loop, tintColor: palette.ink)
                                    .frame(width: 15, height: 15)
                            } else {
                                GrugIcon(.photo, size: 15, lineWidth: 1.6)
                            }
                            Text(isLoadingPicker ? "整理中…" : "再贴一张")
                                .grugText(.label)
                        }
                        .foregroundStyle(palette.ink)
                        .padding(.horizontal, 14)
                        .frame(minHeight: 44)
                        .background(
                            SketchCardBackground(
                                fill: palette.card.opacity(0.76),
                                border: palette.ink.opacity(0.32),
                                lineWidth: 1.35,
                                seed: 4.9
                            )
                        )
                        .contentShape(Rectangle())
                    }
                    .accessibilityLabel("再拍一张或从相册选照片")

                    Spacer(minLength: 8)

                    Button {
                        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.22)) {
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

// MARK: - 相机即时拍照支持（权限检查 + UIImagePickerController 封装）

enum CameraAccessResult: Sendable {
    case authorized
    case unavailable
    case denied
}

@MainActor
enum CameraAccessHelper {
    /// 检查设备相机可用性与权限状态，首次使用时弹出系统授权提示。
    static func requestAccessIfNeeded() async -> CameraAccessResult {
        guard UIImagePickerController.isSourceTypeAvailable(.camera) else {
            return .unavailable
        }
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            return .authorized
        case .notDetermined:
            let granted = await AVCaptureDevice.requestAccess(for: .video)
            return granted ? .authorized : .denied
        case .denied, .restricted:
            return .denied
        @unknown default:
            return .denied
        }
    }
}

@MainActor
struct CameraImagePicker: UIViewControllerRepresentable {

    var onCapture: @MainActor (Data) -> Void
    var onCancel: @MainActor () -> Void

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.cameraCaptureMode = .photo
        picker.allowsEditing = false
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {
        context.coordinator.parent = self
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    @MainActor
    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        var parent: CameraImagePicker

        init(parent: CameraImagePicker) {
            self.parent = parent
        }

        func imagePickerController(
            _ picker: UIImagePickerController,
            didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]
        ) {
            let capturedImage = (info[.editedImage] as? UIImage) ?? (info[.originalImage] as? UIImage)
            if let data = capturedImage?.jpegData(compressionQuality: 0.92) {
                parent.onCapture(data)
            } else {
                parent.onCancel()
            }
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            parent.onCancel()
        }
    }
}

// MARK: - 预览

#Preview("PhotoStackView 空状态") {
    PhotoStackView(
        dayNumber: 20_814,
        filenames: [],
        palette: SurfacePalette(surface: .lavender, colorScheme: .light),
        isInteractive: true,
        onAddPhotos: { _ in },
        onRemovePhoto: { _ in },
        onCycleOrder: { _ in },
        onPhysicsEvent: nil
    )
    .padding(24)
    .background(Palette.lavenderPaper)
}
