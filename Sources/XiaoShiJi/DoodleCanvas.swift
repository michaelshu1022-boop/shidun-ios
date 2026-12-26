//
//  DoodleCanvas.swift
//
//  真正碰 PencilKit 的地方：把 PKCanvasView 包成 SwiftUI 视图。
//
//  为什么用 PKCanvasView 而不是 SwiftUI 的 Canvas：只有它自带压感、Apple Pencil 悬停、
//  笔画平滑、撤销重做，而且 PKDrawing.dataRepresentation() 可以直接存进 SwiftData。
//
//  背景是透明的（isOpaque = false），这样它叠在米纸或炭灰的卡片上，纸的颜色不会被盖掉。
//

import SwiftUI
import PencilKit

struct DoodleCanvas: UIViewRepresentable {

    /// 第一次进来时要把哪份涂鸦放上画布（nil = 空白）。
    var initialDrawing: PKDrawing
    var tool: PenTool
    var ink: DoodleInk
    var width: CGFloat
    var isEditable: Bool
    var colorScheme: ColorScheme

    /// 每画完一笔（或撤/重做）回调一次当前整份涂鸦。
    var onDrawingChanged: (PKDrawing) -> Void
    /// 画布准备好后把 canvasView 交出去，让外面能调 undo / redo / clear。
    var onReady: (PKCanvasView) -> Void

    func makeUIView(context: Context) -> PKCanvasView {
        let canvas = PKCanvasView()
        canvas.backgroundColor = .clear
        canvas.isOpaque = false
        canvas.isScrollEnabled = false
        canvas.drawingPolicy = .anyInput
        canvas.drawing = initialDrawing
        canvas.delegate = context.coordinator
        canvas.drawingGestureRecognizer.isEnabled = isEditable
        applyTool(to: canvas)

        // 画布拿到手后告诉外面（不能直接在这里改 @State，推到下一个 runloop）。
        DispatchQueue.main.async { onReady(canvas) }
        return canvas
    }

    func updateUIView(_ canvas: PKCanvasView, context: Context) {
        context.coordinator.parent = self

        // 只有「外面换了一份跟画布不一样的涂鸦」才写回画布，避免打断正在画的笔画。
        // 外面只在换了石头（或清空）时才改 initialDrawing，所以这里不会自己打自己。
        if initialDrawing.dataRepresentation() != canvas.drawing.dataRepresentation() {
            canvas.drawing = initialDrawing
        }

        canvas.drawingGestureRecognizer.isEnabled = isEditable
        canvas.alpha = isEditable ? 1 : 0.55
        applyTool(to: canvas)
    }

    private func applyTool(to canvas: PKCanvasView) {
        let color = ink.uiColor(for: colorScheme)
        if #available(iOS 16.0, *) {
            canvas.tool = tool.makePKTool(color: color, width: width)
        } else {
            // iOS 17 是最低版本，这一支只是给旧编译器留的退路。
            canvas.tool = PKInkingTool(.pen, color: color, width: width)
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    final class Coordinator: NSObject, PKCanvasViewDelegate {
        var parent: DoodleCanvas

        init(parent: DoodleCanvas) {
            self.parent = parent
        }

        /// 每画完一笔回调。
        func canvasViewDrawingDidChange(_ canvasView: PKCanvasView) {
            parent.onDrawingChanged(canvasView.drawing)
        }
    }
}

/// 「光看不能画」的涂鸦预览：同一份 PKDrawing，只读，不接触摸。
struct DoodlePreview: UIViewRepresentable {

    var drawing: PKDrawing
    var colorScheme: ColorScheme

    func makeUIView(context: Context) -> PKCanvasView {
        let canvas = PKCanvasView()
        canvas.backgroundColor = .clear
        canvas.isOpaque = false
        canvas.isUserInteractionEnabled = false
        canvas.drawing = drawing
        canvas.drawingPolicy = .pencilOnly
        if #available(iOS 16.0, *) {
            canvas.tool = PKInkingTool(.pen, color: .label, width: 1)
        }
        return canvas
    }

    func updateUIView(_ canvas: PKCanvasView, context: Context) {
        if canvas.drawing.dataRepresentation() != drawing.dataRepresentation() {
            canvas.drawing = drawing
        }
    }
}
