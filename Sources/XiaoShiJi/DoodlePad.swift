//
//  DoodlePad.swift
//
//  Grug 式直画画板：
//   · inlineGrug 模式（主屏每日手帐）：彻底无边框、零多余文字干扰的纯纸面手感，
//     支持外部顶栏撤销触发（undoTrigger / onUndoStateChange），画笔工具条带弹性进出场动效；
//   · embedded 模式（详情页）：带手描框的独立草稿纸。
//  全量路由至 GrugFont 与 GrugPressStyle，保持 ≥ 44pt 触控热区、@MainActor 隔离，
//  清空操作经 Data + MainActor.assumeIsolated 注册到 undoManager 支持撤销，无重复落盘。
//

import SwiftUI
import PencilKit
import UIKit

@MainActor
struct DoodlePad: View {

    enum Style {
        case inlineGrug
        case embedded
    }

    let initialDrawing: PKDrawing
    let revision: Int
    let style: Style
    let canvasHeight: CGFloat
    let isEditable: Bool
    let showsToolsByDefault: Bool
    let undoTrigger: Int
    let ensureRecord: @MainActor () -> WisdomRecord?
    let onSave: @MainActor (WisdomRecord, PKDrawing) -> Void
    let onUndoStateChange: (@MainActor (Bool) -> Void)?
    let onClear: (@MainActor () -> Void)?
    let onCollapse: (@MainActor () -> Void)?

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(PreferencesStore.self) private var preferences

    @State private var tool: PenTool = .pen
    @State private var ink: DoodleInk = .warmInk
    @State private var width: PenWidth = .medium
    @State private var canvas: PKCanvasView?
    @State private var drawing: PKDrawing
    @State private var undoAvailable = false
    @State private var redoAvailable = false
    @State private var showsToolbar: Bool

    init(
        initialDrawing: PKDrawing,
        revision: Int = 0,
        style: Style = .embedded,
        canvasHeight: CGFloat = 240,
        isEditable: Bool = true,
        showsToolsByDefault: Bool = true,
        undoTrigger: Int = 0,
        ensureRecord: @escaping @MainActor () -> WisdomRecord?,
        onSave: @escaping @MainActor (WisdomRecord, PKDrawing) -> Void,
        onUndoStateChange: (@MainActor (Bool) -> Void)? = nil,
        onClear: (@MainActor () -> Void)? = nil,
        onCollapse: (@MainActor () -> Void)? = nil
    ) {
        self.initialDrawing = initialDrawing
        self.revision = revision
        self.style = style
        self.canvasHeight = canvasHeight
        self.isEditable = isEditable
        self.showsToolsByDefault = showsToolsByDefault
        self.undoTrigger = undoTrigger
        self.ensureRecord = ensureRecord
        self.onSave = onSave
        self.onUndoStateChange = onUndoStateChange
        self.onClear = onClear
        self.onCollapse = onCollapse
        self._drawing = State(initialValue: initialDrawing)
        self._showsToolbar = State(initialValue: showsToolsByDefault)
    }

    private var palette: SurfacePalette {
        SurfacePalette(surface: preferences.surface, colorScheme: colorScheme)
    }

    private var inlineToolbarSpring: Animation {
        .spring(response: 0.40, dampingFraction: 0.82)
    }

    private var inlineControlSpring: Animation {
        .spring(response: 0.36, dampingFraction: 0.80)
    }

    var body: some View {
        Group {
            if style == .inlineGrug {
                // inlineGrug 模式：视图严格锁定为 (0, 0, fullWidth, canvasHeight) 画布本身，
                // 工具栏以 `.overlay(alignment: .bottomTrailing)` 浮于画布底缘上方，
                // 确保 DoodleCanvas 与摆图态 DoodlePreview 保持 0.0pt 坐标系完全重合。
                canvasStage
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    canvasStage
                    if isEditable && showsToolbar {
                        toolbarStrip
                            .transition(
                                reduceMotion
                                    ? .opacity
                                    : .asymmetric(
                                        insertion: .move(edge: .top).combined(with: .opacity).combined(with: .scale(scale: 0.97, anchor: .top)),
                                        removal: .opacity.combined(with: .scale(scale: 0.98, anchor: .top))
                                    )
                            )
                    }
                }
            }
        }
        .animation(reduceMotion ? .none : inlineToolbarSpring, value: showsToolbar)
        .animation(reduceMotion ? .none : inlineControlSpring, value: drawing.strokes.isEmpty)
        .onAppear {
            width = preferences.penWidth
        }
        .onChange(of: revision) { _, _ in
            drawing = initialDrawing
            refreshAvailability()
        }
        .onChange(of: undoTrigger) { _, _ in
            performUndo()
        }
    }

    // MARK: - 画布舞台（inlineGrug 大画布纯纸面，零内边距直落 0.0pt 坐标系 + 温柔手绘虚线边界）

    private var canvasStage: some View {
        ZStack {
            if style == .embedded {
                SketchFrame(wobble: 2.6, seed: 0.6)
                    .fill(palette.card.opacity(0.88))
            }

            if drawing.strokes.isEmpty && style == .embedded {
                Text("在这儿画点什么吧。")
                    .grugText(.caption)
                    .foregroundStyle(palette.soft.opacity(0.75))
                    .allowsHitTesting(false)
            }

            DoodleCanvas(
                initialDrawing: initialDrawing,
                revision: revision,
                tool: tool,
                ink: ink,
                width: width.points,
                isEditable: isEditable,
                palette: palette,
                onDrawingChanged: { newDrawing in
                    drawing = newDrawing
                    refreshAvailability()
                    persist(newDrawing)
                },
                onReady: { ready in
                    canvas = ready
                    drawing = ready.drawing
                    refreshAvailability()
                }
            )
            .padding(style == .embedded ? 6 : 0)
            .clipShape(
                style == .embedded
                    ? AnyShape(SketchFrame(wobble: 2.2, seed: 0.6))
                    : AnyShape(Rectangle())
            )
        }
        .frame(maxWidth: .infinity)
        .frame(height: canvasHeight)
        .overlay {
            if style == .embedded {
                SketchBorder(
                    color: palette.ink.opacity(0.32),
                    lineWidth: 1.8,
                    wobble: 2.6,
                    seed: 0.6
                )
                .allowsHitTesting(false)
            } else if isEditable {
                // 温柔的手绘 SketchFrame 虚线描边：自然长短交替笔触节奏 + 柔和手写微颤，契合 Grug 手绘气质
                SketchFrame(wobble: 2.4, seed: 2.3)
                    .stroke(
                        palette.ink.opacity(palette.isDark ? 0.22 : 0.16),
                        style: StrokeStyle(
                            lineWidth: 1.15,
                            lineCap: .round,
                            lineJoin: .round,
                            dash: [7.5, 5.5, 3.5, 6.0]
                        )
                    )
                    .padding(2.5)
                    .allowsHitTesting(false)
                    .transition(.opacity)
            }
        }
        .overlay(alignment: .bottomTrailing) {
            if style == .inlineGrug && isEditable {
                VStack(alignment: .trailing, spacing: 6) {
                    if showsToolbar {
                        toolbarStrip
                            .transition(
                                reduceMotion
                                    ? .opacity
                                    : .asymmetric(
                                        insertion: .move(edge: .bottom)
                                            .combined(with: .opacity)
                                            .combined(with: .scale(scale: 0.92, anchor: .bottomTrailing)),
                                        removal: .opacity
                                            .combined(with: .scale(scale: 0.94, anchor: .bottomTrailing))
                                    )
                            )
                    }

                    inlineCanvasControls
                }
                .padding(.horizontal, 6)
                .padding(.bottom, 4)
                .transition(
                    reduceMotion
                        ? .opacity
                        : .asymmetric(
                            insertion: .move(edge: .bottom)
                                .combined(with: .opacity)
                                .combined(with: .scale(scale: 0.88, anchor: .bottomTrailing)),
                            removal: .opacity
                                .combined(with: .scale(scale: 0.90, anchor: .bottomTrailing))
                        )
                )
            }
        }
    }

    /// Grug 直画画布右下角极轻悬浮钮：柔和纸面托底，叠加在照片周围也清晰易点（触控热区 44×44pt）。
    private var inlineCanvasControls: some View {
        HStack(spacing: 4) {
            if !drawing.strokes.isEmpty && !showsToolbar {
                Button {
                    clearCanvas()
                    if preferences.hapticsEnabled {
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    }
                } label: {
                    ZStack {
                        SketchFrame(wobble: 1.3, seed: 3.1)
                            .fill(palette.background.opacity(0.88))
                            .frame(width: 34, height: 34)
                        SketchFrame(wobble: 1.3, seed: 3.1)
                            .stroke(
                                palette.ink.opacity(0.24),
                                style: StrokeStyle(lineWidth: 1.25, lineCap: .round, lineJoin: .round)
                            )
                            .frame(width: 34, height: 34)
                        GrugIcon(.trash, size: 15, lineWidth: 1.55)
                            .foregroundStyle(palette.soft.opacity(0.84))
                    }
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.grugPress)
                .accessibilityLabel("清空画布")
                .transition(reduceMotion ? .opacity : .opacity.combined(with: .scale(scale: 0.88)))
            }

            Button {
                if reduceMotion {
                    showsToolbar.toggle()
                } else {
                    withAnimation(inlineToolbarSpring) {
                        showsToolbar.toggle()
                    }
                }
                if preferences.hapticsEnabled {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                }
            } label: {
                ZStack {
                    SketchFrame(wobble: 1.4, seed: 1.9)
                        .fill(palette.background.opacity(0.90))
                        .frame(width: 36, height: 36)
                    SketchFrame(wobble: 1.4, seed: 1.9)
                        .stroke(
                            showsToolbar ? palette.seal.opacity(0.74) : palette.ink.opacity(0.30),
                            style: StrokeStyle(lineWidth: 1.4, lineCap: .round, lineJoin: .round)
                        )
                        .frame(width: 36, height: 36)
                    GrugIcon(showsToolbar ? .chevronUp : tool.grugIcon, size: 15, lineWidth: 1.65)
                        .rotationEffect(.degrees(showsToolbar ? 180 : 0))
                        .foregroundStyle(showsToolbar ? palette.seal : palette.ink.opacity(0.84))
                }
                .shadow(color: palette.ink.opacity(palette.isDark ? 0.22 : 0.08), radius: 5, y: 2)
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.grugPress)
            .accessibilityLabel(showsToolbar ? "收起画笔工具" : "展开画笔工具")
        }
    }

    // MARK: - 极轻手绘工具条

    private var toolbarStrip: some View {
        let visibleTools: [PenTool] = style == .inlineGrug
            ? [.pen, .pencil, .eraser]
            : PenTool.allCases
        return VStack(alignment: .leading, spacing: style == .inlineGrug ? 4 : 6) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(visibleTools) { item in
                        toolChip(item)
                    }
                    Capsule()
                        .fill(palette.ink.opacity(0.14))
                        .frame(width: 1.2, height: 18)
                        .padding(.horizontal, 2)
                    ForEach(PenWidth.allCases) { item in
                        widthChip(item)
                    }
                }
                .padding(.horizontal, 2)
                .padding(.vertical, 1)
            }

            HStack(spacing: 2) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 2) {
                        ForEach(DoodleInk.allCases) { item in
                            inkDot(item)
                        }
                    }
                    .padding(.horizontal, 2)
                }

                if style != .inlineGrug {
                    Capsule()
                        .fill(palette.ink.opacity(0.14))
                        .frame(width: 1.2, height: 18)
                        .padding(.horizontal, 2)

                    HStack(spacing: 0) {
                        iconButton("撤销", icon: .undo, enabled: undoAvailable) {
                            performUndo()
                        }
                        iconButton("重做", icon: .redo, enabled: redoAvailable) {
                            performRedo()
                        }
                        iconButton("清空", icon: .trash, enabled: !drawing.strokes.isEmpty) {
                            clearCanvas()
                        }
                    }
                }
            }

            if let onCollapse, style == .embedded {
                HStack {
                    Spacer()
                    Button {
                        onCollapse()
                    } label: {
                        HStack(spacing: 6) {
                            GrugIcon(.chevronUp, size: 14)
                            Text("收起画布")
                                .grugText(.label)
                        }
                        .foregroundStyle(palette.soft)
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.grugPress)
                    .accessibilityLabel("收起画布")
                }
            }
        }
        .padding(.horizontal, style == .inlineGrug ? 8 : 0)
        .padding(.vertical, style == .inlineGrug ? 6 : 2)
        .background {
            if style == .inlineGrug {
                SketchCardBackground(
                    fill: palette.background.opacity(0.95),
                    border: palette.ink.opacity(0.22),
                    lineWidth: 1.25,
                    seed: 5.4
                )
                .shadow(color: palette.ink.opacity(palette.isDark ? 0.26 : 0.09), radius: 8, y: 3)
            }
        }
    }

    private func toolChip(_ item: PenTool) -> some View {
        let selected = tool == item
        return Button {
            tool = item
            if preferences.hapticsEnabled {
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
            }
        } label: {
            HStack(spacing: 4) {
                GrugIcon(item.grugIcon, size: 14)
                Text(item.title)
                    .grugText(.label)
            }
            .foregroundStyle(selected ? palette.seal : palette.soft)
            .padding(.horizontal, 10)
            .frame(minHeight: 34)
            .background(
                SketchCardBackground(
                    fill: selected ? palette.seal.opacity(0.11) : palette.card.opacity(0.55),
                    border: selected ? palette.seal.opacity(0.58) : palette.ink.opacity(0.20),
                    lineWidth: selected ? 1.6 : 1.2,
                    seed: 1.1
                )
                .padding(2)
            )
            .frame(minWidth: 44, minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.grugPress)
        .accessibilityLabel(item.hint)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func inkDot(_ item: DoodleInk) -> some View {
        let selected = ink == item && tool != .eraser
        let seed = CGFloat(DoodleInk.allCases.firstIndex(of: item) ?? 0) * 1.7 + 0.8
        return Button {
            ink = item
            if tool == .eraser { tool = .pen }
            if preferences.hapticsEnabled {
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
            }
        } label: {
            ZStack {
                SketchCircle(wobble: 0.9, seed: seed)
                    .fill(item.color(for: palette))
                    .frame(width: 22, height: 22)
                    .overlay {
                        SketchCircle(wobble: 0.9, seed: seed)
                            .stroke(
                                item.needsStrokeOnLight && !palette.isDark
                                    ? palette.ink.opacity(0.35)
                                    : palette.ink.opacity(0.18),
                                style: StrokeStyle(lineWidth: 1.1, lineCap: .round, lineJoin: .round)
                            )
                    }
                if selected {
                    SketchBorder(
                        color: palette.seal,
                        lineWidth: 1.9,
                        wobble: 1.2,
                        seed: seed + 2.1
                    )
                    .frame(width: 30, height: 30)
                }
            }
            .frame(width: 44, height: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.grugPress)
        .accessibilityLabel("墨水：\(item.title)")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func widthChip(_ item: PenWidth) -> some View {
        let selected = width == item
        return Button {
            width = item
            preferences.penWidth = item
            if preferences.hapticsEnabled {
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
            }
        } label: {
            Text(item.title)
                .grugText(.label)
                .foregroundStyle(selected ? palette.background : palette.soft)
                .padding(.horizontal, 10)
                .frame(minHeight: 34)
                .background(
                    SketchCardBackground(
                        fill: selected ? palette.ink : palette.card.opacity(0.55),
                        border: selected ? palette.ink : palette.ink.opacity(0.20),
                        lineWidth: 1.3,
                        seed: 4.2
                    )
                    .padding(2)
                )
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.grugPress)
        .accessibilityLabel("笔粗：\(item.title)")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func iconButton(
        _ title: String,
        icon: GrugIconKind,
        enabled: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            GrugIcon(icon, size: 16)
                .foregroundStyle(enabled ? palette.ink : palette.soft.opacity(0.32))
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.grugPress)
        .disabled(!enabled)
        .accessibilityLabel(title)
    }

    // MARK: - 动作（全部单次落盘，清空可撤销）

    private func performUndo() {
        guard let canvas, canvas.undoManager?.canUndo == true else { return }
        canvas.undoManager?.undo()
        drawing = canvas.drawing
        refreshAvailability()
        persist(drawing)
    }

    private func performRedo() {
        guard let canvas, canvas.undoManager?.canRedo == true else { return }
        canvas.undoManager?.redo()
        drawing = canvas.drawing
        refreshAvailability()
        persist(drawing)
    }

    private func clearCanvas() {
        guard let canvas, !canvas.drawing.strokes.isEmpty else { return }
        let previous = canvas.drawing
        let empty = PKDrawing()
        applyUndoableDrawing(empty, previous: previous, on: canvas)
        onClear?()
    }

    private func applyUndoableDrawing(_ target: PKDrawing, previous: PKDrawing, on canvas: PKCanvasView) {
        let previousData = previous.dataRepresentation()
        let targetData = target.dataRepresentation()
        Self.registerDrawingUndo(on: canvas, restoreData: previousData, redoData: targetData)
        canvas.drawing = target
        drawing = target
        refreshAvailability()
        persist(target)
    }

    private static func registerDrawingUndo(on canvas: PKCanvasView, restoreData: Data, redoData: Data) {
        canvas.undoManager?.registerUndo(withTarget: canvas) { targetCanvas in
            MainActor.assumeIsolated {
                if let restored = try? PKDrawing(data: restoreData) {
                    targetCanvas.drawing = restored
                }
                Self.registerDrawingUndo(on: targetCanvas, restoreData: redoData, redoData: restoreData)
            }
        }
    }

    private func refreshAvailability() {
        let canUndo = canvas?.undoManager?.canUndo ?? false
        let canRedo = canvas?.undoManager?.canRedo ?? false
        undoAvailable = canUndo
        redoAvailable = canRedo
        onUndoStateChange?(canUndo)
    }

    private func persist(_ current: PKDrawing) {
        guard let record = ensureRecord() else { return }
        onSave(record, current)
    }
}
