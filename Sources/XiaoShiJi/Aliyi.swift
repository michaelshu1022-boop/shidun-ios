//
//  Aliyi.swift
//
//  吉祥物「阿砾」：一块会皱眉的小石头。全矢量，用 SwiftUI Path 画，
//  不依赖任何图片文件，所以深色浅色下都清晰、也不会拖大字包。
//
//  设计要点（DESIGN.md 2.2）：
//   · 圆角不对称的鹅卵石，头顶三道生长纹；
//   · 两只不齐的小点眼睛，一行弯眉 = 在想事；
//   · 不画手指、不画道具；
//   · 线宽固定约 2.5pt 感（按尺寸等比缩放）。
//

import SwiftUI

public struct Aliyi: View {

    /// 整体尺寸（宽高比约 1 : 0.86）。
    public var size: CGFloat
    /// 主线颜色（浅色下是暖墨，深色下是米白）。
    public var lineColor: Color
    /// 眼睛与眉的颜色（默认跟主线条一致）。
    public var faceColor: Color
    /// 石头皮颜色（填在身体里，可带透明）。
    public var bodyColor: Color
    /// 是否显示头顶三道生长纹。
    public var showsStriations: Bool
    /// 皱眉示意（生气/思考时会略向内收；日常为 false）。
    public var isThinking: Bool

    public init(
        size: CGFloat = 96,
        lineColor: Color = Palette.ink,
        faceColor: Color? = nil,
        bodyColor: Color = Palette.stone.opacity(0.22),
        showsStriations: Bool = true,
        isThinking: Bool = false
    ) {
        self.size = size
        self.lineColor = lineColor
        self.faceColor = faceColor ?? lineColor
        self.bodyColor = bodyColor
        self.showsStriations = showsStriations
        self.isThinking = isThinking
    }

    public var body: some View {
        Canvas { context, canvasSize in
            let w = canvasSize.width
            let h = canvasSize.height
            let lineWidth = max(1.5, w * 0.028)

            // ── 身体：一块不对称的圆角鹅卵石 ──────────────────────
            var body = Path()
            body.move(to: CGPoint(x: w * 0.12, y: h * 0.62))
            body.addCurve(
                to: CGPoint(x: w * 0.48, y: h * 0.10),
                control1: CGPoint(x: w * 0.10, y: h * 0.28),
                control2: CGPoint(x: w * 0.24, y: h * 0.12)
            )
            body.addCurve(
                to: CGPoint(x: w * 0.90, y: h * 0.50),
                control1: CGPoint(x: w * 0.74, y: h * 0.08),
                control2: CGPoint(x: w * 0.92, y: h * 0.26)
            )
            body.addCurve(
                to: CGPoint(x: w * 0.50, y: h * 0.92),
                control1: CGPoint(x: w * 0.88, y: h * 0.80),
                control2: CGPoint(x: w * 0.72, y: h * 0.92)
            )
            body.addCurve(
                to: CGPoint(x: w * 0.12, y: h * 0.62),
                control1: CGPoint(x: w * 0.28, y: h * 0.92),
                control2: CGPoint(x: w * 0.14, y: h * 0.84)
            )
            body.closeSubpath()

            context.fill(body, with: .color(bodyColor))
            context.stroke(
                body,
                with: .color(lineColor),
                style: StrokeStyle(lineWidth: lineWidth, lineCap: .round, lineJoin: .round)
            )

            // ── 头顶三道生长纹 ─────────────────────────────────
            if showsStriations {
                var stripes = Path()
                stripes.move(to: CGPoint(x: w * 0.34, y: h * 0.24))
                stripes.addQuadCurve(
                    to: CGPoint(x: w * 0.52, y: h * 0.15),
                    control: CGPoint(x: w * 0.42, y: h * 0.14)
                )
                stripes.move(to: CGPoint(x: w * 0.40, y: h * 0.32))
                stripes.addQuadCurve(
                    to: CGPoint(x: w * 0.60, y: h * 0.22),
                    control: CGPoint(x: w * 0.50, y: h * 0.21)
                )
                stripes.move(to: CGPoint(x: w * 0.46, y: h * 0.41))
                stripes.addQuadCurve(
                    to: CGPoint(x: w * 0.68, y: h * 0.30),
                    control: CGPoint(x: w * 0.57, y: h * 0.29)
                )
                context.stroke(
                    stripes,
                    with: .color(lineColor.opacity(0.55)),
                    style: StrokeStyle(lineWidth: lineWidth * 0.7, lineCap: .round)
                )
            }

            // ── 眼睛：两颗不齐的小点 ────────────────────────────
            let leftEye = CGRect(x: w * 0.36, y: h * 0.46, width: w * 0.065, height: h * 0.08)
            let rightEye = CGRect(x: w * 0.62, y: h * 0.44, width: w * 0.075, height: h * 0.09)
            context.fill(Path(ellipseIn: leftEye), with: .color(faceColor))
            context.fill(Path(ellipseIn: rightEye), with: .color(faceColor))

            // ── 眉：一行弯线。isThinking 时内端略低（皱眉） ──────
            var brow = Path()
            if isThinking {
                brow.move(to: CGPoint(x: w * 0.30, y: h * 0.38))
                brow.addQuadCurve(
                    to: CGPoint(x: w * 0.46, y: h * 0.40),
                    control: CGPoint(x: w * 0.39, y: h * 0.32)
                )
                brow.move(to: CGPoint(x: w * 0.74, y: h * 0.36))
                brow.addQuadCurve(
                    to: CGPoint(x: w * 0.58, y: h * 0.40),
                    control: CGPoint(x: w * 0.66, y: h * 0.31)
                )
            } else {
                brow.move(to: CGPoint(x: w * 0.32, y: h * 0.38))
                brow.addQuadCurve(
                    to: CGPoint(x: w * 0.44, y: h * 0.37),
                    control: CGPoint(x: w * 0.38, y: h * 0.34)
                )
                brow.move(to: CGPoint(x: w * 0.58, y: h * 0.36))
                brow.addQuadCurve(
                    to: CGPoint(x: w * 0.72, y: h * 0.36),
                    control: CGPoint(x: w * 0.65, y: h * 0.33)
                )
            }
            context.stroke(
                brow,
                with: .color(faceColor),
                style: StrokeStyle(lineWidth: lineWidth * 0.85, lineCap: .round)
            )

            // ── 嘴：一条很短的横线（不闭合，不画表情夸张的弧） ────
            var mouth = Path()
            mouth.move(to: CGPoint(x: w * 0.46, y: h * 0.68))
            mouth.addQuadCurve(
                to: CGPoint(x: w * 0.56, y: h * 0.67),
                control: CGPoint(x: w * 0.51, y: h * 0.71)
            )
            context.stroke(
                mouth,
                with: .color(faceColor),
                style: StrokeStyle(lineWidth: lineWidth * 0.8, lineCap: .round)
            )

            // ── 朱砂小印（石头「出生」的那点）：可无 ──────────────
            let seal = CGRect(x: w * 0.80, y: h * 0.74, width: w * 0.10, height: w * 0.10)
            context.fill(Path(ellipseIn: seal), with: .color(Palette.seal.opacity(0.85)))
        }
        .frame(width: size, height: size * 0.86)
        .accessibilityHidden(true) // 装饰性插图，读屏时跳过；旁边会有文字说明
    }
}

#Preview("阿砾") {
    VStack(spacing: 20) {
        Aliyi(size: 160, lineColor: Palette.ink)
        Aliyi(size: 96, lineColor: Palette.chalk, bodyColor: Palette.stone.opacity(0.3), isThinking: true)
    }
    .padding(40)
    .background(Palette.paper)
}
