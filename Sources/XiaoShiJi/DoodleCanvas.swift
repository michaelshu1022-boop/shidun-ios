//
//  DoodleCanvas.swift
//
//  PencilKit 画布包装 + 无裁切涂鸦缩略预览 + 桌面小组件涂鸦快照缓存。
//  全面 @MainActor 隔离，用 revision 令牌避免每次 SwiftUI 更新重序列化与清空撤销栈。
//

import SwiftUI
import PencilKit
import UIKit
#if canImport(WidgetKit)
import WidgetKit
#endif

@MainActor
struct DoodleCanvas: UIViewRepresentable {

    /// 外部切换石头或重置时传入的初始涂鸦。
    var initialDrawing: PKDrawing
    /// 只有当 revision 递增（切换日期/外部重置）时才把 initialDrawing 写进 PKCanvasView，
    /// 彻底避免每次工具切换重复序列化或清空撤销栈。
    var revision: Int
    var tool: PenTool
    var ink: DoodleInk
    var width: CGFloat
    var isEditable: Bool
    var palette: SurfacePalette

    /// 每画完一笔（或撤/重做）回调一次当前整份涂鸦。
    var onDrawingChanged: @MainActor (PKDrawing) -> Void
    /// 画布准备好后把 canvasView 交出去，让外面能调 undo / redo / clear。
    var onReady: @MainActor (PKCanvasView) -> Void

    func makeUIView(context: Context) -> PKCanvasView {
        let canvas = PKCanvasView()
        canvas.backgroundColor = .clear
        canvas.isOpaque = false
        canvas.isScrollEnabled = false
        canvas.drawingPolicy = .anyInput
        canvas.delegate = context.coordinator
        canvas.drawingGestureRecognizer.isEnabled = isEditable
        applyTool(to: canvas)

        context.coordinator.isApplyingExternalUpdate = true
        canvas.drawing = initialDrawing
        context.coordinator.lastAppliedRevision = revision
        context.coordinator.isApplyingExternalUpdate = false

        let readyHandler = onReady
        Task { @MainActor in
            readyHandler(canvas)
        }
        return canvas
    }

    func updateUIView(_ canvas: PKCanvasView, context: Context) {
        context.coordinator.parent = self

        if context.coordinator.lastAppliedRevision != revision {
            context.coordinator.isApplyingExternalUpdate = true
            canvas.drawing = initialDrawing
            context.coordinator.lastAppliedRevision = revision
            context.coordinator.isApplyingExternalUpdate = false
        }

        canvas.drawingGestureRecognizer.isEnabled = isEditable
        canvas.alpha = isEditable ? 1 : 0.65
        applyTool(to: canvas)
    }

    private func applyTool(to canvas: PKCanvasView) {
        let color = ink.uiColor(for: palette)
        canvas.tool = tool.makePKTool(color: color, width: width)
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    @MainActor
    final class Coordinator: NSObject, PKCanvasViewDelegate {
        var parent: DoodleCanvas
        var lastAppliedRevision: Int = -1
        var isApplyingExternalUpdate = false

        init(parent: DoodleCanvas) {
            self.parent = parent
        }

        func canvasViewDrawingDidChange(_ canvasView: PKCanvasView) {
            guard !isApplyingExternalUpdate else { return }
            Task { @MainActor [weak self, weak canvasView] in
                guard let self, let canvasView else { return }
                self.parent.onDrawingChanged(canvasView.drawing)
            }
        }
    }
}

/// 等比缩放的只读涂鸦预览：按实际笔画边界渲染，绝不裁切底部笔画；
/// 支持按当前纸面主墨色单色渲染，保证在任意 Grug 彩色纸面上清晰可读。
@MainActor
struct DoodlePreview: View {

    var drawing: PKDrawing
    var tintColor: Color?
    var padding: CGFloat = 10

    var body: some View {
        GeometryReader { geo in
            if let image = renderedImage(for: geo.size) {
                Group {
                    if let tintColor {
                        Image(uiImage: image)
                            .renderingMode(.template)
                            .resizable()
                            .interpolation(.high)
                            .scaledToFit()
                            .foregroundStyle(tintColor)
                    } else {
                        Image(uiImage: image)
                            .resizable()
                            .interpolation(.high)
                            .scaledToFit()
                    }
                }
                .padding(padding)
                .frame(width: geo.size.width, height: geo.size.height)
            }
        }
    }

    private func renderedImage(for size: CGSize) -> UIImage? {
        guard size.width > 2, size.height > 2, !drawing.strokes.isEmpty else { return nil }
        let bounds = drawing.bounds
        guard bounds.width > 0.5, bounds.height > 0.5 else { return nil }
        let insetBounds = bounds.insetBy(dx: -12, dy: -12)
        return drawing.image(from: insetBounds, scale: 2.0)
    }
}

/// 把当日涂鸦存成轻量透明 PNG 放进 App Group，供大号桌面小组件展示（不给小组件引入 PencilKit/SwiftData）。
@MainActor
enum WidgetDoodleCache {

    static func sync(drawing: PKDrawing, dayNumber: Int) {
        guard let url = AppGroup.widgetDoodleURL(dayNumber: dayNumber) else { return }
        let fm = FileManager.default

        if drawing.strokes.isEmpty {
            try? fm.removeItem(at: url)
            reloadWidgets()
            return
        }

        let bounds = drawing.bounds
        guard bounds.width > 0.5, bounds.height > 0.5 else { return }
        let insetBounds = bounds.insetBy(dx: -14, dy: -14)
        let image = drawing.image(from: insetBounds, scale: 2.0)
        guard let png = image.pngData() else { return }

        let dir = url.deletingLastPathComponent()
        try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        try? png.write(to: url, options: .atomic)
        pruneOldFiles(in: dir, keeping: url.lastPathComponent)
        reloadWidgets()
    }

    private static func pruneOldFiles(in dir: URL, keeping currentName: String) {
        let fm = FileManager.default
        guard let files = try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil) else { return }
        // 只保留最近几天的轻量缩略图，避免 App Group 堆积
        let stale = files.filter { $0.lastPathComponent != currentName }
        if stale.count > 7 {
            for file in stale.dropLast(7) {
                try? fm.removeItem(at: file)
            }
        }
    }

    private static func reloadWidgets() {
        #if canImport(WidgetKit)
        WidgetCenter.shared.reloadAllTimelines()
        #endif
    }
}
