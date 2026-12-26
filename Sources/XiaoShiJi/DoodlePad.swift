//
//  DoodlePad.swift
//
//  「涂鸦垫」——一句语录下面那个可以随手画的地方。
//
//  它管三件事：
//   1. 把 DoodleCanvas 放到语录下面（背景透明，露出底下的纸）；
//   2. 一排工具栏：钢笔 / 铅笔 / 马克笔 / 橡皮、暖色墨水、粗细、撤销、重做、清空、收起；
//   3. 每改一笔就回调出去（由调用方写进 SwiftData）。
//
//  这是整个 App 里唯一要碰 PKCanvasView 实例的地方（撤销重做清空都在它身上）。
//

import SwiftUI
import PencilKit

struct DoodlePad: View {

    /// 进来时已有的那份涂鸦（没有就是空的 PKDrawing）。
    let initialDrawing: PKDrawing
    /// 建这条记录时还没有落库，得先让调用方把 WisdomRecord 建出来。
    let ensureRecord: () -> WisdomRecord?
    /// 保存回调：每画完一笔 / 撤 / 重做 / 清空时调用。
    let onSave: (WisdomRecord, PKDrawing) -> Void
    /// 「收起」——回到不能画的状态。
    let onCollapse: () -> Void

    @Environment(\.colorScheme) private var colorScheme
    @Environment(PreferencesStore.self) private var preferences

    @State private var tool: PenTool = .pen
    @State private var ink: DoodleInk = .warmInk
    @State private var width: PenWidth = .medium
    @State private var canvas: PKCanvasView?

    // 画布上的内容（以数据形式跟着一起更新，用来驱动「撤销/重做」能不能按、以及空不空）。
    @State private var drawing = PKDrawing()
    @State private var undoAvailable = false
    @State private var redoAvailable = false

    private var palette: SurfacePalette { SurfacePalette(colorScheme: colorScheme) }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {

            // ── 画布：一张贴在纸上的草稿纸，四周是手描的框 ──────────
            ZStack {
                SketchFrame(wobble: 2.6, seed: 0.6)
                    .fill(palette.card.opacity(0.85))
                if drawing.strokes.isEmpty {
                    Text("在这儿画点什么吧。")
                        .font(TypeStyle.footnote)
                        .foregroundStyle(palette.soft.opacity(0.7))
                        .allowsHitTesting(false)
                }
                DoodleCanvas(
                    initialDrawing: initialDrawing,
                    tool: tool,
                    ink: ink,
                    width: width.points,
                    isEditable: true,
                    colorScheme: colorScheme,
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
                .padding(6)
                .clipShape(SketchFrame(wobble: 2.2, seed: 0.6))
            }
            .frame(height: 240)
            .overlay(
                SketchBorder(
                    color: palette.ink.opacity(0.32),
                    lineWidth: 1.8,
                    wobble: 2.6,
                    seed: 0.6
                )
            )
            .overlay(alignment: .topTrailing) {
                // 右上角一小段胶带，像把草稿纸贴在页面上
                Rectangle()
                    .fill(palette.seal.opacity(0.16))
                    .frame(width: 46, height: 12)
                    .rotationEffect(.degrees(28))
                    .offset(x: -4, y: -4)
                    .accessibilityHidden(true)
            }

            // ── 笔具 ────────────────────────────────────────
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(PenTool.allCases) { item in
                        toolChip(item)
                    }
                }
                .padding(.vertical, 2)
            }

            // ── 暖色墨水 ────────────────────────────────────
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    ForEach(DoodleInk.allCases) { item in
                        inkDot(item)
                    }
                    Spacer(minLength: 8)
                    ForEach(PenWidth.allCases) { item in
                        widthChip(item)
                    }
                }
                .padding(.vertical, 2)
            }

            // ── 撤销 / 重做 / 清空 / 收起 ─────────────────────
            HStack(spacing: 10) {
                iconButton("撤销", systemImage: "arrow.uturn.backward", enabled: undoAvailable) {
                    canvas?.undoManager?.undo()
                    syncFromCanvas()
                }
                iconButton("重做", systemImage: "arrow.uturn.forward", enabled: redoAvailable) {
                    canvas?.undoManager?.redo()
                    syncFromCanvas()
                }
                iconButton("清空", systemImage: "trash", enabled: !drawing.strokes.isEmpty) {
                    clearCanvas()
                }
                Spacer()
                Button {
                    onCollapse()
                } label: {
                    Label("收起画布", systemImage: "chevron.up")
                        .font(TypeStyle.label)
                        .foregroundStyle(palette.soft)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("收起画布")
            }
        }
        .onAppear {
            width = preferences.penWidth
        }
    }

    // MARK: - 工具条上的小零件

    private func toolChip(_ item: PenTool) -> some View {
        let selected = tool == item
        return Button {
            tool = item
        } label: {
            Label(item.title, systemImage: item.systemImage)
                .font(TypeStyle.label)
                .foregroundStyle(selected ? palette.seal : palette.soft)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(
                    SketchCardBackground(
                        fill: selected ? palette.seal.opacity(0.12) : palette.card,
                        border: selected ? palette.seal.opacity(0.55) : palette.ink.opacity(0.22),
                        lineWidth: selected ? 1.8 : 1.4,
                        seed: 1.1
                    )
                    .padding(3)
                )
        }
        .buttonStyle(.plain)
        .accessibilityLabel(item.hint)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func inkDot(_ item: DoodleInk) -> some View {
        let selected = ink == item
        return Button {
            ink = item
            if tool == .eraser { tool = .pen }
        } label: {
            Circle()
                .fill(item.color(for: colorScheme))
                .frame(width: 26, height: 26)
                .overlay(
                    SketchBorder(
                        color: selected ? palette.seal : palette.ink.opacity(0.30),
                        lineWidth: selected ? 2.2 : 1.2,
                        wobble: 1.4,
                        seed: 2.7
                    )
                    .padding(-3)
                )
                .padding(2)
        }
        .buttonStyle(.plain)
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
                .font(TypeStyle.label)
                .foregroundStyle(selected ? palette.card : palette.soft)
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background(
                    SketchCardBackground(
                        fill: selected ? palette.ink : palette.card,
                        border: selected ? palette.ink : palette.ink.opacity(0.22),
                        lineWidth: 1.4,
                        seed: 4.2
                    )
                    .padding(3)
                )
        }
        .buttonStyle(.plain)
        .accessibilityLabel("笔粗：\(item.title)")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func iconButton(
        _ title: String,
        systemImage: String,
        enabled: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Label(title, systemImage: systemImage)
                .font(TypeStyle.label)
                .foregroundStyle(enabled ? palette.ink : palette.soft.opacity(0.45))
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(
                    SketchCardBackground(
                        fill: palette.card,
                        border: palette.ink.opacity(enabled ? 0.26 : 0.12),
                        lineWidth: 1.4,
                        seed: 6.3
                    )
                    .padding(3)
                )
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .accessibilityLabel(title)
    }

    // MARK: - 动作

    private func clearCanvas() {
        guard let canvas else { return }
        let empty = PKDrawing()
        // 走撤销管理器清空，这样清空之后还能「撤销」把画找回来。
        canvas.drawing = empty
        drawing = empty
        syncFromCanvas()
        persist(empty)
    }

    private func syncFromCanvas() {
        guard let canvas else { return }
        drawing = canvas.drawing
        refreshAvailability()
        persist(drawing)
    }

    private func refreshAvailability() {
        undoAvailable = canvas?.undoManager?.canUndo ?? false
        redoAvailable = canvas?.undoManager?.canRedo ?? false
    }

    /// 把当前涂鸦写进数据库；这一刻还没有 WisdomRecord 就现建一条。
    private func persist(_ current: PKDrawing) {
        guard let record = ensureRecord() else { return }
        onSave(record, current)
    }
}
