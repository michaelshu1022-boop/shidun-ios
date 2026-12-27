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
        canvas.bounces = false
        canvas.bouncesZoom = false
        canvas.showsHorizontalScrollIndicator = false
        canvas.showsVerticalScrollIndicator = false
        canvas.overrideUserInterfaceStyle = .light
        lockCoordinateSpace(of: canvas)
        canvas.drawingPolicy = .anyInput
        canvas.delegate = context.coordinator
        canvas.drawingGestureRecognizer.isEnabled = isEditable
        applyToolIfNeeded(to: canvas, coordinator: context.coordinator)

        context.coordinator.isApplyingExternalUpdate = true
        let initialResult = recolorAdaptiveStrokesIfNeeded(
            in: initialDrawing,
            targetColor: DoodleInk.warmInk.uiColor(for: palette)
        )
        canvas.drawing = initialResult.drawing
        context.coordinator.lastAppliedRevision = revision
        context.coordinator.lastAppliedInkHex = palette.inkHex
        context.coordinator.isApplyingExternalUpdate = false
        lockCoordinateSpace(of: canvas)

        let readyHandler = onReady
        Task { @MainActor in
            readyHandler(canvas)
        }
        return canvas
    }

    func updateUIView(_ canvas: PKCanvasView, context: Context) {
        context.coordinator.parent = self
        // 锁定 .light，避免 PencilKit 在深色纸面下擅自对自定义墨色做二次明暗反转
        if canvas.overrideUserInterfaceStyle != .light {
            canvas.overrideUserInterfaceStyle = .light
        }

        let inkChanged = context.coordinator.lastAppliedInkHex != palette.inkHex
        let revisionChanged = context.coordinator.lastAppliedRevision != revision

        if revisionChanged {
            context.coordinator.isApplyingExternalUpdate = true
            let result = recolorAdaptiveStrokesIfNeeded(
                in: initialDrawing,
                targetColor: DoodleInk.warmInk.uiColor(for: palette)
            )
            canvas.drawing = result.drawing
            context.coordinator.lastAppliedRevision = revision
            context.coordinator.lastAppliedInkHex = palette.inkHex
            context.coordinator.isApplyingExternalUpdate = false
        } else if inkChanged {
            // 涂鸦态中途切换纸面主题（如夜海橙 → 随系统暖白）：立刻将画布中已有的「随纸墨」笔画重染为新纸面主墨色，
            // 避免旧主题颜色滞留在画布上直到点「确定」才变正常。
            let result = recolorAdaptiveStrokesIfNeeded(
                in: canvas.drawing,
                targetColor: DoodleInk.warmInk.uiColor(for: palette)
            )
            context.coordinator.lastAppliedInkHex = palette.inkHex
            if result.didChange {
                context.coordinator.isApplyingExternalUpdate = true
                canvas.drawing = result.drawing
                context.coordinator.isApplyingExternalUpdate = false
                let updatedDrawing = result.drawing
                let changeHandler = onDrawingChanged
                Task { @MainActor in
                    changeHandler(updatedDrawing)
                }
            }
        }

        lockCoordinateSpace(of: canvas)
        if canvas.drawingGestureRecognizer.isEnabled != isEditable {
            canvas.drawingGestureRecognizer.isEnabled = isEditable
        }
        let targetAlpha: CGFloat = isEditable ? 1 : 0.65
        if abs(canvas.alpha - targetAlpha) > 0.001 {
            canvas.alpha = targetAlpha
        }
        applyToolIfNeeded(to: canvas, coordinator: context.coordinator)
    }

    /// 锁定 `PKCanvasView` 滚动、缩放与安全区缩进，确保画布坐标系原点恒为 `(0, 0)`、比例恒为 `1.0`，
    /// 与 `DoodlePreview(..., preserveCanvasCoordinates: true)` 保持 `0.0pt` 像素级重合。
    private func lockCoordinateSpace(of canvas: PKCanvasView) {
        if canvas.isScrollEnabled {
            canvas.isScrollEnabled = false
        }
        if canvas.contentInsetAdjustmentBehavior != .never {
            canvas.contentInsetAdjustmentBehavior = .never
        }
        if canvas.contentInset != .zero {
            canvas.contentInset = .zero
        }
        if canvas.scrollIndicatorInsets != .zero {
            canvas.scrollIndicatorInsets = .zero
        }
        if canvas.contentOffset != .zero {
            canvas.contentOffset = .zero
        }
        if canvas.minimumZoomScale != 1.0 {
            canvas.minimumZoomScale = 1.0
        }
        if canvas.maximumZoomScale != 1.0 {
            canvas.maximumZoomScale = 1.0
        }
        if canvas.zoomScale != 1.0 {
            canvas.zoomScale = 1.0
        }
    }

    private func applyToolIfNeeded(to canvas: PKCanvasView, coordinator: Coordinator) {
        let spec = Coordinator.ToolSpec(
            tool: tool,
            ink: ink,
            widthTenths: Int((width * 10).rounded()),
            paletteInkHex: palette.inkHex
        )
        guard coordinator.lastAppliedToolSpec != spec else { return }
        coordinator.lastAppliedToolSpec = spec
        let color = ink.uiColor(for: palette)
        canvas.tool = tool.makePKTool(color: color, width: width)
    }

    /// 将属于任意纸面主题「随纸墨」的笔画实时更新为当前纸面主墨色；用户主动挑选的彩墨笔画保留原色。
    private func recolorAdaptiveStrokesIfNeeded(
        in drawing: PKDrawing,
        targetColor: UIColor
    ) -> (drawing: PKDrawing, didChange: Bool) {
        guard !drawing.strokes.isEmpty else { return (drawing, false) }
        var changed = false
        let updatedStrokes: [PKStroke] = drawing.strokes.map { stroke in
            guard DoodleInk.isAdaptivePaperInkColor(stroke.ink.color) else {
                return stroke
            }
            changed = true
            let updatedInk = PKInk(stroke.ink.inkType, color: targetColor)
            return PKStroke(
                ink: updatedInk,
                path: stroke.path,
                transform: stroke.transform,
                mask: stroke.mask
            )
        }
        return changed ? (PKDrawing(strokes: updatedStrokes), true) : (drawing, false)
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    @MainActor
    final class Coordinator: NSObject, PKCanvasViewDelegate {
        struct ToolSpec: Equatable {
            let tool: PenTool
            let ink: DoodleInk
            let widthTenths: Int
            let paletteInkHex: UInt32
        }

        var parent: DoodleCanvas
        var lastAppliedRevision: Int = -1
        var lastAppliedInkHex: UInt32?
        var lastAppliedToolSpec: ToolSpec?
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

/// 只读涂鸦预览：
/// - `preserveCanvasCoordinates == false`（默认）：按实际笔画边界裁剪并等比居中缩放，适配详情页/卡片缩略展示；
/// - `preserveCanvasCoordinates == true`：按当前画布完整尺寸 `CGRect(origin: .zero, size: geo.size)` 1:1 像素覆盖，
///   与 `PKCanvasView` 坐标完全锁定，切换涂鸦/摆图态零缩放、零位移；
/// 内置轻量级 `@MainActor` 静态渲染缓存，避免父视图微动画或滚动重绘时反复在主线程光栅化。
@MainActor
struct DoodlePreview: View {

    let drawing: PKDrawing
    var tintColor: Color? = nil
    var padding: CGFloat = 12
    var preserveCanvasCoordinates: Bool = false

    @Environment(\.displayScale) private var displayScale
    @Environment(\.colorScheme) private var colorScheme

    init(
        drawing: PKDrawing,
        tintColor: Color? = nil,
        padding: CGFloat = 12,
        preserveCanvasCoordinates: Bool = false
    ) {
        self.drawing = drawing
        self.tintColor = tintColor
        self.padding = padding
        self.preserveCanvasCoordinates = preserveCanvasCoordinates
    }

    var body: some View {
        GeometryReader { geo in
            if let image = renderedImage(for: geo.size) {
                if preserveCanvasCoordinates {
                    renderedImageView(image, scaledToFit: false)
                        .frame(width: geo.size.width, height: geo.size.height)
                } else {
                    renderedImageView(image, scaledToFit: true)
                        .padding(padding)
                        .frame(width: geo.size.width, height: geo.size.height)
                }
            }
        }
    }

    @ViewBuilder
    private func renderedImageView(_ image: UIImage, scaledToFit: Bool) -> some View {
        if let tintColor {
            if scaledToFit {
                Image(uiImage: image)
                    .renderingMode(.template)
                    .resizable()
                    .interpolation(.high)
                    .scaledToFit()
                    .foregroundStyle(tintColor)
            } else {
                Image(uiImage: image)
                    .renderingMode(.template)
                    .resizable()
                    .interpolation(.high)
                    .foregroundStyle(tintColor)
            }
        } else {
            if scaledToFit {
                Image(uiImage: image)
                    .resizable()
                    .interpolation(.high)
                    .scaledToFit()
            } else {
                Image(uiImage: image)
                    .resizable()
                    .interpolation(.high)
            }
        }
    }

    private func renderedImage(for size: CGSize) -> UIImage? {
        guard size.width.isFinite, size.height.isFinite, !drawing.strokes.isEmpty else { return nil }
        let traitScheme: ColorScheme? = tintColor == nil ? colorScheme : nil

        if preserveCanvasCoordinates {
            guard size.width > 1, size.height > 1 else { return nil }
            let renderScale = displayScale > 0 ? displayScale : UIScreen.main.scale
            return DoodlePreviewRenderCache.canvasLockedImage(
                for: drawing,
                canvasSize: size,
                scale: renderScale,
                traitScheme: traitScheme
            )
        }

        guard size.width > 2, size.height > 2 else { return nil }
        let bounds = drawing.bounds
        guard bounds.width > 0.5, bounds.height > 0.5 else { return nil }
        return DoodlePreviewRenderCache.fittedImage(
            for: drawing,
            bounds: bounds,
            traitScheme: traitScheme
        )
    }
}

/// 轻量级 `@MainActor` 静态涂鸦光栅化缓存（LRU + 内存上限）：
/// 以画布尺寸、比例、笔画指纹与 `PKDrawing` 值相等性共同校验，既避免主线程重复渲染，又确保笔迹更新立即可见。
@MainActor
private enum DoodlePreviewRenderCache {

    private struct BoundsKey: Equatable {
        let minX: Int
        let minY: Int
        let width: Int
        let height: Int

        init(_ rect: CGRect) {
            if rect.isNull
                || rect.isInfinite
                || !rect.minX.isFinite
                || !rect.minY.isFinite
                || !rect.width.isFinite
                || !rect.height.isFinite
            {
                self.minX = 0
                self.minY = 0
                self.width = 0
                self.height = 0
            } else {
                self.minX = Int((rect.minX * 10).rounded())
                self.minY = Int((rect.minY * 10).rounded())
                self.width = Int((rect.width * 10).rounded())
                self.height = Int((rect.height * 10).rounded())
            }
        }
    }

    private struct RenderSpec: Equatable {
        let preserveCanvasCoordinates: Bool
        let widthTenths: Int
        let heightTenths: Int
        let scaleTenths: Int
        let traitScheme: ColorScheme?
        let strokeCount: Int
        let boundsKey: BoundsKey
    }

    private struct Entry {
        let spec: RenderSpec
        let drawing: PKDrawing
        let image: UIImage
        let estimatedBytes: Int
    }

    private static var entries: [Entry] = []
    private static let maxEntries = 6
    private static let maxTotalBytes = 24 * 1024 * 1024

    static func canvasLockedImage(
        for drawing: PKDrawing,
        canvasSize: CGSize,
        scale: CGFloat,
        traitScheme: ColorScheme?
    ) -> UIImage {
        let safeScale = scale.isFinite && scale > 0 ? scale : UIScreen.main.scale
        let spec = RenderSpec(
            preserveCanvasCoordinates: true,
            widthTenths: Int((canvasSize.width * 10).rounded()),
            heightTenths: Int((canvasSize.height * 10).rounded()),
            scaleTenths: Int((safeScale * 10).rounded()),
            traitScheme: traitScheme,
            strokeCount: drawing.strokes.count,
            boundsKey: BoundsKey(drawing.bounds)
        )
        if let cached = lookup(spec: spec, drawing: drawing) {
            return cached
        }
        let canvasRect = CGRect(origin: .zero, size: canvasSize)
        let image = drawing.image(from: canvasRect, scale: safeScale)
        store(spec: spec, drawing: drawing, image: image)
        return image
    }

    static func fittedImage(
        for drawing: PKDrawing,
        bounds: CGRect,
        traitScheme: ColorScheme?
    ) -> UIImage {
        let spec = RenderSpec(
            preserveCanvasCoordinates: false,
            widthTenths: 0,
            heightTenths: 0,
            scaleTenths: 20,
            traitScheme: traitScheme,
            strokeCount: drawing.strokes.count,
            boundsKey: BoundsKey(bounds)
        )
        if let cached = lookup(spec: spec, drawing: drawing) {
            return cached
        }
        let insetBounds = bounds.insetBy(dx: -12, dy: -12)
        let image = drawing.image(from: insetBounds, scale: 2.0)
        store(spec: spec, drawing: drawing, image: image)
        return image
    }

    private static func lookup(spec: RenderSpec, drawing: PKDrawing) -> UIImage? {
        guard let index = entries.firstIndex(where: { $0.spec == spec && $0.drawing == drawing }) else {
            return nil
        }
        let hit = entries.remove(at: index)
        entries.append(hit)
        return hit.image
    }

    private static func store(spec: RenderSpec, drawing: PKDrawing, image: UIImage) {
        let pixelWidth = Int((image.size.width * image.scale).rounded())
        let pixelHeight = Int((image.size.height * image.scale).rounded())
        let bytes = max(pixelWidth * pixelHeight * 4, 1)

        entries.removeAll { $0.spec == spec && $0.drawing == drawing }
        entries.append(Entry(spec: spec, drawing: drawing, image: image, estimatedBytes: bytes))

        var totalBytes = entries.reduce(0) { $0 + $1.estimatedBytes }
        while entries.count > 1 && (entries.count > maxEntries || totalBytes > maxTotalBytes) {
            let evicted = entries.removeFirst()
            totalBytes -= evicted.estimatedBytes
        }
    }
}

/// 把当日涂鸦存成轻量透明 PNG（最长边 ≤ 420px）放进 App Group（同时写入共享 UserDefaults 兜底副本），
/// 供桌面小组件安全低内存展示；内置笔画指纹去重与串行后台落盘，避免主线程 PNG 编码卡顿与 WidgetKit 像素面积超限。
@MainActor
enum WidgetDoodleCache {

    private nonisolated static let maxLongSide: CGFloat = 420

    private static var lastSyncedDayNumber: Int?
    private static var lastSyncedDrawing: PKDrawing?
    private static var lastSyncedContainerPath: String?

    static func sync(drawing: PKDrawing, dayNumber: Int, force: Bool = false) {
        guard let containerURL = AppGroup.containerURL else { return }
        let fileURL = AppGroup.widgetDoodleURL(dayNumber: dayNumber, in: containerURL)

        if !force,
           lastSyncedDayNumber == dayNumber,
           lastSyncedContainerPath == containerURL.path,
           lastSyncedDrawing == drawing {
            let fileExists = FileManager.default.fileExists(atPath: fileURL.path)
            if drawing.strokes.isEmpty ? !fileExists : fileExists {
                return
            }
        }

        lastSyncedDayNumber = dayNumber
        lastSyncedDrawing = drawing
        lastSyncedContainerPath = containerURL.path

        if drawing.strokes.isEmpty {
            WidgetExportQueue.enqueue(name: "XiaoShiJiWidgetDoodleClear", reloadImmediate: true) {
                try? FileManager.default.removeItem(at: fileURL)
                AppGroup.saveWidgetDoodleFallback(nil, dayNumber: dayNumber)
            }
            return
        }

        let bounds = drawing.bounds
        let maxDim = max(bounds.width, bounds.height)
        guard maxDim > 0.5 else { return }
        let insetBounds = bounds.insetBy(dx: -14, dy: -14)
        let longestSide = max(insetBounds.width, insetBounds.height)
        // 限制最长边 ≤ 420px，保持 Retina 清晰同时杜绝大画布涂鸦触发 WidgetKit 图片像素面积/内存上限
        let renderScale = min(2.0, max(0.75, maxLongSide / max(1.0, longestSide)))

        // 锁定浅色 Trait 渲染，避免暗黑模式下 PencilKit 自动反色导致小组件模板图失真
        var rendered: UIImage?
        UITraitCollection(userInterfaceStyle: .light).performAsCurrent {
            rendered = drawing.image(from: insetBounds, scale: renderScale)
        }
        guard let cgImage = rendered?.cgImage else { return }

        WidgetExportQueue.enqueue(name: "XiaoShiJiWidgetDoodleSync", reloadImmediate: true) {
            guard let png = ImageIOProcessor.encodePNG(cgImage), !png.isEmpty else { return }
            let fm = FileManager.default
            let dir = fileURL.deletingLastPathComponent()
            try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
            try? png.write(to: fileURL, options: [.atomic, .noFileProtection])
            Self.pruneOldFiles(in: dir, keeping: fileURL.lastPathComponent)
            AppGroup.saveWidgetDoodleFallback(png, dayNumber: dayNumber)
        }
    }

    private nonisolated static func pruneOldFiles(in dir: URL, keeping currentName: String) {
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
}
