//
//  DoodlePad.swift
//
//  Grug 式直画画板：
//   · inlineGrug 模式（今日页）：直接融入整张纸面上半屏，无厚重边框，打开即画，
//     空画布时显示 Grug 手绘提示与引导动效；开始画或点工具按钮时呼出极简手绘工具条；
//   · embedded 模式（石匣详情页）：带手描框的独立草稿纸。
//  全量路由至 GrugFont 与 GrugPressStyle，保持 44pt 触控热区、@MainActor 隔离，
//  清空操作经 Data + MainActor.assumeIsolated 注册到 undoManager 支持撤销，无重复落盘。
//

import SwiftUI
import PencilKit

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
    let ensureRecord: @MainActor () -> WisdomRecord?
    let onSave: @MainActor (WisdomRecord, PKDrawing) -> Void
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
        ensureRecord: @escaping @MainActor () -> WisdomRecord?,
        onSave: @escaping @MainActor (WisdomRecord, PKDrawing) -> Void,
        onCollapse: (@MainActor () -> Void)? = nil
    ) {
        self.initialDrawing = initialDrawing
        self.revision = revision
        self.style = style
        self.canvasHeight = canvasHeight
        self.isEditable = isEditable
        self.showsToolsByDefault = showsToolsByDefault
        self.ensureRecord = ensureRecord
        self.onSave = onSave
        self.onCollapse = onCollapse
        self._drawing = State(initialValue: initialDrawing)
        self._showsToolbar = State(initialValue: showsToolsByDefault)
    }

    private var palette: SurfacePalette {
        SurfacePalette(surface: preferences.surface, colorScheme: colorScheme)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            canvasStage
            if isEditable && showsToolbar {
                toolbarStrip
                    .transition(reduceMotion ? .opacity : .move(edge: .top).combined(with: .opacity))
            }
        }
        .onAppear {
            width = preferences.penWidth
        }
        .onChange(of: revision) { _, _ in
            drawing = initialDrawing
            refreshAvailability()
        }
    }

    // MARK: - 画布舞台

    private var canvasStage: some View {
        ZStack {
            if style == .embedded {
                SketchFrame(wobble: 2.6, seed: 0.6)
                    .fill(palette.card.opacity(0.88))
            }

            if drawing.strokes.isEmpty {
                emptyCanvasHint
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
            .padding(style == .embedded ? 6 : 2)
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
            }
        }
        .overlay(alignment: .bottomTrailing) {
            if style == .inlineGrug && isEditable {
                inlineCanvasControls
                    .padding(.trailing, 4)
                    .padding(.bottom, 4)
            }
        }
    }

    private var emptyCanvasHint: some View {
        VStack(spacing: 6) {
            if style == .inlineGrug {
                Text(isEditable ? "在这儿画两笔，送给今天" : "这一天留白着")
                    .grugText(.caption)
                    .foregroundStyle(palette.soft.opacity(0.75))
                if isEditable {
                    GrugLottieView(
                        .drawHint,
                        loopMode: .loop,
                        tintColor: palette.soft.opacity(0.68)
                    )
                    .frame(width: 60, height: 60)
                    .accessibilityHidden(true)
                }
            } else {
                Text("在这儿画点什么吧。")
                    .grugText(.caption)
                    .foregroundStyle(palette.soft.opacity(0.75))
            }
        }
    }

    /// Grug 直画画布右下角的极轻悬浮控制：撤销 / 呼出画笔条（均保持 44pt 触控热区）。
    private var inlineCanvasControls: some View {
        HStack(spacing: 4) {
            if undoAvailable {
                Button {
                    performUndo()
                } label: {
                    GrugIcon(.undo, size: 16)
                        .foregroundStyle(palette.soft)
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.grugPress)
                .accessibilityLabel("撤销上一笔")
            }

            Button {
                if reduceMotion {
                    showsToolbar.toggle()
                } else {
                    withAnimation(.easeInOut(duration: 0.16)) { showsToolbar.toggle() }
                }
            } label: {
                HStack(spacing: 5) {
                    GrugIcon(showsToolbar ? .chevronUp : tool.grugIcon, size: 15)
                    Text(showsToolbar ? "收起画笔" : "画笔")
                        .grugText(.label)
                }
                .foregroundStyle(showsToolbar ? palette.seal : palette.soft)
                .padding(.horizontal, 10)
                .frame(minHeight: 36)
                .background(
                    SketchCardBackground(
                        fill: palette.background.opacity(0.88),
                        border: showsToolbar ? palette.seal.opacity(0.55) : palette.ink.opacity(0.24),
                        lineWidth: 1.4,
                        seed: 1.9
                    )
                    .padding(2)
                )
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.grugPress)
            .accessibilityLabel(showsToolbar ? "收起画笔工具" : "展开画笔工具")
        }
    }

    // MARK: - 轻量手绘工具条

    private var toolbarStrip: some View {
        VStack(alignment: .leading, spacing: 10) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(PenTool.allCases) { item in
                        toolChip(item)
                    }
                    ForEach(PenWidth.allCases) { item in
                        widthChip(item)
                    }
                }
                .padding(.horizontal, 2)
                .padding(.vertical, 2)
            }

            HStack(spacing: 6) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 4) {
                        ForEach(DoodleInk.allCases) { item in
                            inkDot(item)
                        }
                    }
                    .padding(.horizontal, 2)
                    .padding(.vertical, 2)
                }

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
        .padding(.vertical, 4)
    }

    private func toolChip(_ item: PenTool) -> some View {
        let selected = tool == item
        return Button {
            tool = item
        } label: {
            HStack(spacing: 5) {
                GrugIcon(item.grugIcon, size: 14)
                Text(item.title)
                    .grugText(.label)
            }
            .foregroundStyle(selected ? palette.seal : palette.soft)
            .padding(.horizontal, 12)
            .frame(minHeight: 38)
            .background(
                SketchCardBackground(
                    fill: selected ? palette.seal.opacity(0.12) : palette.card.opacity(0.7),
                    border: selected ? palette.seal.opacity(0.60) : palette.ink.opacity(0.24),
                    lineWidth: selected ? 1.7 : 1.3,
                    seed: 1.1
                )
                .padding(3)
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
        return Button {
            ink = item
            if tool == .eraser { tool = .pen }
        } label: {
            ZStack {
                Circle()
                    .fill(item.color(for: palette))
                    .frame(width: 24, height: 24)
                    .overlay {
                        Circle()
                            .strokeBorder(
                                item.needsStrokeOnLight && !palette.isDark
                                    ? palette.ink.opacity(0.35)
                                    : palette.ink.opacity(0.16),
                                lineWidth: 1
                            )
                    }
                if selected {
                    SketchBorder(
                        color: palette.seal,
                        lineWidth: 2.0,
                        wobble: 1.3,
                        seed: 2.7
                    )
                    .frame(width: 32, height: 32)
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
        } label: {
            Text(item.title)
                .grugText(.label)
                .foregroundStyle(selected ? palette.background : palette.soft)
                .padding(.horizontal, 11)
                .frame(minHeight: 38)
                .background(
                    SketchCardBackground(
                        fill: selected ? palette.ink : palette.card.opacity(0.7),
                        border: selected ? palette.ink : palette.ink.opacity(0.24),
                        lineWidth: 1.4,
                        seed: 4.2
                    )
                    .padding(3)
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
                .foregroundStyle(enabled ? palette.ink : palette.soft.opacity(0.35))
                .frame(width: 44, height: 44)
                .background(
                    SketchCardBackground(
                        fill: palette.card.opacity(0.65),
                        border: palette.ink.opacity(enabled ? 0.28 : 0.12),
                        lineWidth: 1.3,
                        seed: 6.3
                    )
                    .padding(4)
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.grugPress)
        .disabled(!enabled)
        .accessibilityLabel(title)
    }

    // MARK: - 动作（全部单次落盘，清空可撤销）

    private func performUndo() {
        guard let canvas else { return }
        canvas.undoManager?.undo()
        drawing = canvas.drawing
        refreshAvailability()
        persist(drawing)
    }

    private func performRedo() {
        guard let canvas else { return }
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
        undoAvailable = canvas?.undoManager?.canUndo ?? false
        redoAvailable = canvas?.undoManager?.canRedo ?? false
    }

    private func persist(_ current: PKDrawing) {
        guard let record = ensureRecord() else { return }
        onSave(record, current)
    }
}
