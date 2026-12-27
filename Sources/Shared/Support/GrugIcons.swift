//
//  GrugIcons.swift
//  小石记 · XiaoShiJi
//
//  全手绘矢量图标集（纯 SwiftUI Path，零图片依赖，App 与小组件共用）。
//  用不规则、微抖的圆头手绘线条替代标准 SF Symbols，让界面真正形成
//  Grug 式的「同一支笔画出整个小世界」视觉一致性。
//

import SwiftUI

public enum GrugIconKind: String, CaseIterable, Sendable {
    case sun
    case shelf
    case share
    case bell
    case bellFilled
    case palette
    case pen
    case pencil
    case marker
    case eraser
    case seal
    case sealFilled
    case undo
    case redo
    case trash
    case shuffle
    case history
    case sunrise
    case arrowCurveDown
    case search
    case close
    case check
    case chevronUp
    case copy
    case speaker
    case wifi
    case bolt
    case sparkle
    case battery
    case campfire
    case photo
    case calendar
    case pebble
}

public struct GrugIcon: View {

    public var kind: GrugIconKind
    public var size: CGFloat
    public var lineWidth: CGFloat?

    public init(_ kind: GrugIconKind, size: CGFloat = 18, lineWidth: CGFloat? = nil) {
        self.kind = kind
        self.size = size
        self.lineWidth = lineWidth
    }

    public var body: some View {
        GrugIconShape(kind: kind)
            .stroke(
                style: StrokeStyle(
                    lineWidth: lineWidth ?? max(1.5, size * 0.095),
                    lineCap: .round,
                    lineJoin: .round
                )
            )
            .background {
                if kind == .sealFilled || kind == .bellFilled {
                    GrugIconFillShape(kind: kind)
                        .opacity(0.24)
                }
            }
            .frame(width: size, height: size)
    }
}

private struct GrugIconFillShape: Shape, Sendable {
    let kind: GrugIconKind

    func path(in rect: CGRect) -> Path {
        let w = rect.width
        let h = rect.height
        var p = Path()
        switch kind {
        case .sealFilled:
            p.move(to: CGPoint(x: w * 0.22, y: h * 0.56))
            p.addCurve(
                to: CGPoint(x: w * 0.54, y: h * 0.18),
                control1: CGPoint(x: w * 0.16, y: h * 0.26),
                control2: CGPoint(x: w * 0.34, y: h * 0.14)
            )
            p.addCurve(
                to: CGPoint(x: w * 0.84, y: h * 0.52),
                control1: CGPoint(x: w * 0.76, y: h * 0.18),
                control2: CGPoint(x: w * 0.88, y: h * 0.34)
            )
            p.addCurve(
                to: CGPoint(x: w * 0.48, y: h * 0.84),
                control1: CGPoint(x: w * 0.82, y: h * 0.76),
                control2: CGPoint(x: w * 0.68, y: h * 0.86)
            )
            p.addCurve(
                to: CGPoint(x: w * 0.22, y: h * 0.56),
                control1: CGPoint(x: w * 0.30, y: h * 0.84),
                control2: CGPoint(x: w * 0.20, y: h * 0.72)
            )
            p.closeSubpath()
        case .bellFilled:
            p.move(to: CGPoint(x: w * 0.24, y: h * 0.72))
            p.addCurve(
                to: CGPoint(x: w * 0.50, y: h * 0.20),
                control1: CGPoint(x: w * 0.26, y: h * 0.38),
                control2: CGPoint(x: w * 0.35, y: h * 0.20)
            )
            p.addCurve(
                to: CGPoint(x: w * 0.76, y: h * 0.72),
                control1: CGPoint(x: w * 0.66, y: h * 0.20),
                control2: CGPoint(x: w * 0.74, y: h * 0.38)
            )
            p.closeSubpath()
        default:
            break
        }
        return p
    }
}

private struct GrugIconShape: Shape, Sendable {
    let kind: GrugIconKind

    func path(in rect: CGRect) -> Path {
        let w = rect.width
        let h = rect.height
        var p = Path()

        switch kind {
        case .sun:
            // 歪圆太阳 + 6 道短射线
            p.move(to: CGPoint(x: w * 0.32, y: h * 0.50))
            p.addCurve(
                to: CGPoint(x: w * 0.51, y: h * 0.31),
                control1: CGPoint(x: w * 0.31, y: h * 0.38),
                control2: CGPoint(x: w * 0.39, y: h * 0.30)
            )
            p.addCurve(
                to: CGPoint(x: w * 0.69, y: h * 0.51),
                control1: CGPoint(x: w * 0.64, y: h * 0.31),
                control2: CGPoint(x: w * 0.70, y: h * 0.40)
            )
            p.addCurve(
                to: CGPoint(x: w * 0.49, y: h * 0.69),
                control1: CGPoint(x: w * 0.68, y: h * 0.63),
                control2: CGPoint(x: w * 0.60, y: h * 0.70)
            )
            p.addCurve(
                to: CGPoint(x: w * 0.33, y: h * 0.52),
                control1: CGPoint(x: w * 0.39, y: h * 0.68),
                control2: CGPoint(x: w * 0.32, y: h * 0.60)
            )
            let rays: [(CGPoint, CGPoint)] = [
                (CGPoint(x: w * 0.50, y: h * 0.12), CGPoint(x: w * 0.51, y: h * 0.22)),
                (CGPoint(x: w * 0.50, y: h * 0.78), CGPoint(x: w * 0.49, y: h * 0.88)),
                (CGPoint(x: w * 0.12, y: h * 0.50), CGPoint(x: w * 0.22, y: h * 0.49)),
                (CGPoint(x: w * 0.78, y: h * 0.51), CGPoint(x: w * 0.88, y: h * 0.50)),
                (CGPoint(x: w * 0.23, y: h * 0.23), CGPoint(x: w * 0.30, y: h * 0.30)),
                (CGPoint(x: w * 0.77, y: h * 0.24), CGPoint(x: w * 0.70, y: h * 0.31)),
                (CGPoint(x: w * 0.24, y: h * 0.77), CGPoint(x: w * 0.31, y: h * 0.70)),
                (CGPoint(x: w * 0.76, y: h * 0.76), CGPoint(x: w * 0.69, y: h * 0.69))
            ]
            for (start, end) in rays {
                p.move(to: start)
                p.addLine(to: end)
            }

        case .shelf:
            // 手绘小石匣盒子
            p.move(to: CGPoint(x: w * 0.15, y: h * 0.34))
            p.addLine(to: CGPoint(x: w * 0.85, y: h * 0.32))
            p.addLine(to: CGPoint(x: w * 0.87, y: h * 0.46))
            p.addLine(to: CGPoint(x: w * 0.13, y: h * 0.47))
            p.addLine(to: CGPoint(x: w * 0.15, y: h * 0.34))
            p.move(to: CGPoint(x: w * 0.19, y: h * 0.47))
            p.addLine(to: CGPoint(x: w * 0.21, y: h * 0.82))
            p.addLine(to: CGPoint(x: w * 0.79, y: h * 0.81))
            p.addLine(to: CGPoint(x: w * 0.81, y: h * 0.46))
            p.move(to: CGPoint(x: w * 0.41, y: h * 0.60))
            p.addQuadCurve(to: CGPoint(x: w * 0.59, y: h * 0.60), control: CGPoint(x: w * 0.50, y: h * 0.64))

        case .share:
            // 手绘向上飞出的分享箭 + 纸托
            p.move(to: CGPoint(x: w * 0.50, y: h * 0.62))
            p.addLine(to: CGPoint(x: w * 0.51, y: h * 0.18))
            p.move(to: CGPoint(x: w * 0.33, y: h * 0.35))
            p.addLine(to: CGPoint(x: w * 0.51, y: h * 0.17))
            p.addLine(to: CGPoint(x: w * 0.68, y: h * 0.34))
            p.move(to: CGPoint(x: w * 0.20, y: h * 0.52))
            p.addLine(to: CGPoint(x: w * 0.19, y: h * 0.82))
            p.addLine(to: CGPoint(x: w * 0.81, y: h * 0.81))
            p.addLine(to: CGPoint(x: w * 0.80, y: h * 0.52))

        case .bell, .bellFilled:
            p.move(to: CGPoint(x: w * 0.18, y: h * 0.72))
            p.addLine(to: CGPoint(x: w * 0.82, y: h * 0.71))
            p.move(to: CGPoint(x: w * 0.24, y: h * 0.72))
            p.addCurve(
                to: CGPoint(x: w * 0.50, y: h * 0.20),
                control1: CGPoint(x: w * 0.26, y: h * 0.38),
                control2: CGPoint(x: w * 0.35, y: h * 0.20)
            )
            p.addCurve(
                to: CGPoint(x: w * 0.76, y: h * 0.71),
                control1: CGPoint(x: w * 0.66, y: h * 0.20),
                control2: CGPoint(x: w * 0.74, y: h * 0.38)
            )
            p.move(to: CGPoint(x: w * 0.43, y: h * 0.80))
            p.addQuadCurve(to: CGPoint(x: w * 0.57, y: h * 0.80), control: CGPoint(x: w * 0.50, y: h * 0.88))

        case .palette:
            // 手绘纸面色块/调色盘
            p.move(to: CGPoint(x: w * 0.18, y: h * 0.54))
            p.addCurve(
                to: CGPoint(x: w * 0.52, y: h * 0.16),
                control1: CGPoint(x: w * 0.14, y: h * 0.28),
                control2: CGPoint(x: w * 0.32, y: h * 0.14)
            )
            p.addCurve(
                to: CGPoint(x: w * 0.84, y: h * 0.50),
                control1: CGPoint(x: w * 0.74, y: h * 0.16),
                control2: CGPoint(x: w * 0.86, y: h * 0.32)
            )
            p.addCurve(
                to: CGPoint(x: w * 0.56, y: h * 0.82),
                control1: CGPoint(x: w * 0.82, y: h * 0.70),
                control2: CGPoint(x: w * 0.70, y: h * 0.84)
            )
            p.addCurve(
                to: CGPoint(x: w * 0.18, y: h * 0.54),
                control1: CGPoint(x: w * 0.34, y: h * 0.82),
                control2: CGPoint(x: w * 0.20, y: h * 0.70)
            )
            // 三个小点
            for pt in [CGPoint(x: w * 0.38, y: h * 0.40), CGPoint(x: w * 0.58, y: h * 0.36), CGPoint(x: w * 0.64, y: h * 0.56)] {
                p.addEllipse(in: CGRect(x: pt.x - w * 0.04, y: pt.y - h * 0.04, width: w * 0.08, height: h * 0.08))
            }

        case .pen, .pencil:
            // 手绘圆头画笔/铅笔：柔和微曲笔杆 + 圆润笔尾 + 锥形笔尖分界
            p.move(to: CGPoint(x: w * 0.17, y: h * 0.82))
            p.addQuadCurve(to: CGPoint(x: w * 0.265, y: h * 0.56), control: CGPoint(x: w * 0.21, y: h * 0.68))
            p.addQuadCurve(to: CGPoint(x: w * 0.68, y: h * 0.16), control: CGPoint(x: w * 0.47, y: h * 0.35))
            p.addCurve(
                to: CGPoint(x: w * 0.83, y: h * 0.32),
                control1: CGPoint(x: w * 0.73, y: h * 0.13),
                control2: CGPoint(x: w * 0.87, y: h * 0.26)
            )
            p.addQuadCurve(to: CGPoint(x: w * 0.43, y: h * 0.72), control: CGPoint(x: w * 0.64, y: h * 0.52))
            p.addQuadCurve(to: CGPoint(x: w * 0.17, y: h * 0.82), control: CGPoint(x: w * 0.31, y: h * 0.78))
            // 笔尖颈部微弧线
            p.move(to: CGPoint(x: w * 0.265, y: h * 0.57))
            p.addQuadCurve(to: CGPoint(x: w * 0.42, y: h * 0.71), control: CGPoint(x: w * 0.35, y: h * 0.62))
            if kind == .pen {
                // 钢笔顶部手绘弧形笔环
                p.move(to: CGPoint(x: w * 0.57, y: h * 0.27))
                p.addQuadCurve(to: CGPoint(x: w * 0.72, y: h * 0.42), control: CGPoint(x: w * 0.66, y: h * 0.33))
            }

        case .marker:
            // 手绘斜切马克笔 + 纸面轻划墨迹
            p.move(to: CGPoint(x: w * 0.17, y: h * 0.77))
            p.addQuadCurve(to: CGPoint(x: w * 0.37, y: h * 0.73), control: CGPoint(x: w * 0.27, y: h * 0.76))
            p.addQuadCurve(to: CGPoint(x: w * 0.82, y: h * 0.31), control: CGPoint(x: w * 0.61, y: h * 0.53))
            p.addCurve(
                to: CGPoint(x: w * 0.67, y: h * 0.16),
                control1: CGPoint(x: w * 0.85, y: h * 0.26),
                control2: CGPoint(x: w * 0.73, y: h * 0.14)
            )
            p.addQuadCurve(to: CGPoint(x: w * 0.24, y: h * 0.59), control: CGPoint(x: w * 0.45, y: h * 0.37))
            p.addQuadCurve(to: CGPoint(x: w * 0.17, y: h * 0.77), control: CGPoint(x: w * 0.20, y: h * 0.68))
            p.move(to: CGPoint(x: w * 0.19, y: h * 0.86))
            p.addQuadCurve(to: CGPoint(x: w * 0.67, y: h * 0.85), control: CGPoint(x: w * 0.43, y: h * 0.88))

        case .eraser:
            // 手绘圆角小橡皮擦 + 弧形纸套线 + 底部轻擦纸痕
            p.move(to: CGPoint(x: w * 0.26, y: h * 0.71))
            p.addCurve(
                to: CGPoint(x: w * 0.175, y: h * 0.54),
                control1: CGPoint(x: w * 0.19, y: h * 0.68),
                control2: CGPoint(x: w * 0.145, y: h * 0.61)
            )
            p.addQuadCurve(to: CGPoint(x: w * 0.53, y: h * 0.18), control: CGPoint(x: w * 0.34, y: h * 0.35))
            p.addCurve(
                to: CGPoint(x: w * 0.70, y: h * 0.21),
                control1: CGPoint(x: w * 0.58, y: h * 0.14),
                control2: CGPoint(x: w * 0.65, y: h * 0.16)
            )
            p.addQuadCurve(to: CGPoint(x: w * 0.81, y: h * 0.35), control: CGPoint(x: w * 0.77, y: h * 0.28))
            p.addCurve(
                to: CGPoint(x: w * 0.76, y: h * 0.52),
                control1: CGPoint(x: w * 0.84, y: h * 0.41),
                control2: CGPoint(x: w * 0.81, y: h * 0.47)
            )
            p.addQuadCurve(to: CGPoint(x: w * 0.51, y: h * 0.71), control: CGPoint(x: w * 0.63, y: h * 0.64))
            p.addQuadCurve(to: CGPoint(x: w * 0.26, y: h * 0.71), control: CGPoint(x: w * 0.38, y: h * 0.73))
            // 橡皮纸套微弯腰线
            p.move(to: CGPoint(x: w * 0.36, y: h * 0.35))
            p.addQuadCurve(to: CGPoint(x: w * 0.61, y: h * 0.60), control: CGPoint(x: w * 0.49, y: h * 0.45))
            // 底部一笔轻擦纸面微弧
            p.move(to: CGPoint(x: w * 0.46, y: h * 0.84))
            p.addQuadCurve(to: CGPoint(x: w * 0.82, y: h * 0.845), control: CGPoint(x: w * 0.64, y: h * 0.825))

        case .seal, .sealFilled:
            // 手绘小卵石印章
            p.move(to: CGPoint(x: w * 0.22, y: h * 0.56))
            p.addCurve(
                to: CGPoint(x: w * 0.54, y: h * 0.18),
                control1: CGPoint(x: w * 0.16, y: h * 0.26),
                control2: CGPoint(x: w * 0.34, y: h * 0.14)
            )
            p.addCurve(
                to: CGPoint(x: w * 0.84, y: h * 0.52),
                control1: CGPoint(x: w * 0.76, y: h * 0.18),
                control2: CGPoint(x: w * 0.88, y: h * 0.34)
            )
            p.addCurve(
                to: CGPoint(x: w * 0.48, y: h * 0.84),
                control1: CGPoint(x: w * 0.82, y: h * 0.76),
                control2: CGPoint(x: w * 0.68, y: h * 0.86)
            )
            p.addCurve(
                to: CGPoint(x: w * 0.22, y: h * 0.56),
                control1: CGPoint(x: w * 0.30, y: h * 0.84),
                control2: CGPoint(x: w * 0.20, y: h * 0.72)
            )

        case .undo:
            // 手绘弹回弯箭头：两撇柔弯箭羽 + 舒展回旋弧线
            p.move(to: CGPoint(x: w * 0.35, y: h * 0.24))
            p.addQuadCurve(to: CGPoint(x: w * 0.17, y: h * 0.42), control: CGPoint(x: w * 0.25, y: h * 0.32))
            p.addQuadCurve(to: CGPoint(x: w * 0.36, y: h * 0.58), control: CGPoint(x: w * 0.26, y: h * 0.50))
            p.move(to: CGPoint(x: w * 0.20, y: h * 0.42))
            p.addCurve(
                to: CGPoint(x: w * 0.74, y: h * 0.76),
                control1: CGPoint(x: w * 0.61, y: h * 0.38),
                control2: CGPoint(x: w * 0.86, y: h * 0.52)
            )

        case .redo:
            // 与 .undo 对称的手绘前进弯箭头
            p.move(to: CGPoint(x: w * 0.65, y: h * 0.24))
            p.addQuadCurve(to: CGPoint(x: w * 0.83, y: h * 0.42), control: CGPoint(x: w * 0.75, y: h * 0.32))
            p.addQuadCurve(to: CGPoint(x: w * 0.64, y: h * 0.58), control: CGPoint(x: w * 0.74, y: h * 0.50))
            p.move(to: CGPoint(x: w * 0.80, y: h * 0.42))
            p.addCurve(
                to: CGPoint(x: w * 0.26, y: h * 0.76),
                control1: CGPoint(x: w * 0.39, y: h * 0.38),
                control2: CGPoint(x: w * 0.14, y: h * 0.52)
            )

        case .trash:
            // 有机手绘小废纸篓：约 -6° 俏皮微掀弧形桶盖 + 圆润小提手弯弧 + 微曲梯形圆角桶身 + 长短微异手写竖线
            // 1. 略微斜掀（约 -6°）的弧形手绘桶盖
            p.move(to: CGPoint(x: w * 0.14, y: h * 0.345))
            p.addCurve(
                to: CGPoint(x: w * 0.86, y: h * 0.265),
                control1: CGPoint(x: w * 0.37, y: h * 0.285),
                control2: CGPoint(x: w * 0.63, y: h * 0.255)
            )
            // 2. 桶盖顶圆润手绘小提手弯弧
            p.move(to: CGPoint(x: w * 0.35, y: h * 0.295))
            p.addCurve(
                to: CGPoint(x: w * 0.61, y: h * 0.265),
                control1: CGPoint(x: w * 0.335, y: h * 0.11),
                control2: CGPoint(x: w * 0.585, y: h * 0.085)
            )
            // 3. 上宽下窄、左右边缘柔和微曲的圆角梯形桶身
            p.move(to: CGPoint(x: w * 0.21, y: h * 0.395))
            p.addCurve(
                to: CGPoint(x: w * 0.285, y: h * 0.785),
                control1: CGPoint(x: w * 0.215, y: h * 0.54),
                control2: CGPoint(x: w * 0.25, y: h * 0.675)
            )
            p.addCurve(
                to: CGPoint(x: w * 0.385, y: h * 0.875),
                control1: CGPoint(x: w * 0.298, y: h * 0.85),
                control2: CGPoint(x: w * 0.335, y: h * 0.875)
            )
            p.addQuadCurve(
                to: CGPoint(x: w * 0.625, y: h * 0.868),
                control: CGPoint(x: w * 0.505, y: h * 0.892)
            )
            p.addCurve(
                to: CGPoint(x: w * 0.72, y: h * 0.775),
                control1: CGPoint(x: w * 0.675, y: h * 0.862),
                control2: CGPoint(x: w * 0.708, y: h * 0.835)
            )
            p.addCurve(
                to: CGPoint(x: w * 0.785, y: h * 0.385),
                control1: CGPoint(x: w * 0.752, y: h * 0.645),
                control2: CGPoint(x: w * 0.788, y: h * 0.51)
            )
            // 4. 桶内两条长短微异、带轻微手写弯曲的竖向手绘线条（16–22pt 保持通透清晰）
            p.move(to: CGPoint(x: w * 0.405, y: h * 0.48))
            p.addQuadCurve(to: CGPoint(x: w * 0.425, y: h * 0.755), control: CGPoint(x: w * 0.395, y: h * 0.615))
            p.move(to: CGPoint(x: w * 0.60, y: h * 0.505))
            p.addQuadCurve(to: CGPoint(x: w * 0.58, y: h * 0.74), control: CGPoint(x: w * 0.608, y: h * 0.625))

        case .shuffle:
            p.move(to: CGPoint(x: w * 0.16, y: h * 0.34))
            p.addCurve(
                to: CGPoint(x: w * 0.80, y: h * 0.66),
                control1: CGPoint(x: w * 0.44, y: h * 0.34),
                control2: CGPoint(x: w * 0.54, y: h * 0.66)
            )
            p.move(to: CGPoint(x: w * 0.16, y: h * 0.66))
            p.addCurve(
                to: CGPoint(x: w * 0.80, y: h * 0.34),
                control1: CGPoint(x: w * 0.44, y: h * 0.66),
                control2: CGPoint(x: w * 0.54, y: h * 0.34)
            )
            p.move(to: CGPoint(x: w * 0.70, y: h * 0.24))
            p.addLine(to: CGPoint(x: w * 0.82, y: h * 0.34))
            p.addLine(to: CGPoint(x: w * 0.70, y: h * 0.44))

        case .history:
            p.move(to: CGPoint(x: w * 0.22, y: h * 0.50))
            p.addCurve(
                to: CGPoint(x: w * 0.52, y: h * 0.18),
                control1: CGPoint(x: w * 0.20, y: h * 0.30),
                control2: CGPoint(x: w * 0.34, y: h * 0.18)
            )
            p.addCurve(
                to: CGPoint(x: w * 0.82, y: h * 0.52),
                control1: CGPoint(x: w * 0.70, y: h * 0.18),
                control2: CGPoint(x: w * 0.83, y: h * 0.34)
            )
            p.addCurve(
                to: CGPoint(x: w * 0.48, y: h * 0.82),
                control1: CGPoint(x: w * 0.81, y: h * 0.70),
                control2: CGPoint(x: w * 0.66, y: h * 0.82)
            )
            p.move(to: CGPoint(x: w * 0.50, y: h * 0.34))
            p.addLine(to: CGPoint(x: w * 0.50, y: h * 0.52))
            p.addLine(to: CGPoint(x: w * 0.64, y: h * 0.58))

        case .sunrise:
            // 地平线 + 半轮日出 + 三道光线（Grug "grug back sun rise" 同款意象）
            p.move(to: CGPoint(x: w * 0.12, y: h * 0.72))
            p.addQuadCurve(to: CGPoint(x: w * 0.88, y: h * 0.71), control: CGPoint(x: w * 0.50, y: h * 0.69))
            p.move(to: CGPoint(x: w * 0.28, y: h * 0.71))
            p.addCurve(
                to: CGPoint(x: w * 0.72, y: h * 0.71),
                control1: CGPoint(x: w * 0.30, y: h * 0.42),
                control2: CGPoint(x: w * 0.70, y: h * 0.42)
            )
            p.move(to: CGPoint(x: w * 0.50, y: h * 0.22))
            p.addLine(to: CGPoint(x: w * 0.50, y: h * 0.36))
            p.move(to: CGPoint(x: w * 0.26, y: h * 0.34))
            p.addLine(to: CGPoint(x: w * 0.34, y: h * 0.43))
            p.move(to: CGPoint(x: w * 0.74, y: h * 0.34))
            p.addLine(to: CGPoint(x: w * 0.66, y: h * 0.43))

        case .arrowCurveDown:
            // Grug 标志性的手绘弯箭头，指向画布空白处
            p.move(to: CGPoint(x: w * 0.22, y: h * 0.18))
            p.addCurve(
                to: CGPoint(x: w * 0.62, y: h * 0.80),
                control1: CGPoint(x: w * 0.56, y: h * 0.22),
                control2: CGPoint(x: w * 0.66, y: h * 0.52)
            )
            p.move(to: CGPoint(x: w * 0.44, y: h * 0.68))
            p.addLine(to: CGPoint(x: w * 0.62, y: h * 0.82))
            p.addLine(to: CGPoint(x: w * 0.78, y: h * 0.64))

        case .search:
            // 手绘微歪圆镜框 + 略弯手柄
            p.move(to: CGPoint(x: w * 0.41, y: h * 0.17))
            p.addCurve(
                to: CGPoint(x: w * 0.65, y: h * 0.42),
                control1: CGPoint(x: w * 0.57, y: h * 0.16),
                control2: CGPoint(x: w * 0.66, y: h * 0.28)
            )
            p.addCurve(
                to: CGPoint(x: w * 0.40, y: h * 0.65),
                control1: CGPoint(x: w * 0.64, y: h * 0.56),
                control2: CGPoint(x: w * 0.54, y: h * 0.66)
            )
            p.addCurve(
                to: CGPoint(x: w * 0.17, y: h * 0.40),
                control1: CGPoint(x: w * 0.26, y: h * 0.64),
                control2: CGPoint(x: w * 0.16, y: h * 0.54)
            )
            p.addCurve(
                to: CGPoint(x: w * 0.42, y: h * 0.17),
                control1: CGPoint(x: w * 0.18, y: h * 0.26),
                control2: CGPoint(x: w * 0.29, y: h * 0.17)
            )
            p.move(to: CGPoint(x: w * 0.58, y: h * 0.58))
            p.addQuadCurve(to: CGPoint(x: w * 0.85, y: h * 0.83), control: CGPoint(x: w * 0.72, y: h * 0.68))

        case .close:
            p.move(to: CGPoint(x: w * 0.24, y: h * 0.24))
            p.addQuadCurve(to: CGPoint(x: w * 0.76, y: h * 0.76), control: CGPoint(x: w * 0.51, y: h * 0.48))
            p.move(to: CGPoint(x: w * 0.76, y: h * 0.25))
            p.addQuadCurve(to: CGPoint(x: w * 0.24, y: h * 0.75), control: CGPoint(x: w * 0.49, y: h * 0.52))

        case .check:
            // 手绘柔和轻弧对勾
            p.move(to: CGPoint(x: w * 0.19, y: h * 0.53))
            p.addQuadCurve(to: CGPoint(x: w * 0.42, y: h * 0.76), control: CGPoint(x: w * 0.30, y: h * 0.68))
            p.addQuadCurve(to: CGPoint(x: w * 0.83, y: h * 0.24), control: CGPoint(x: w * 0.60, y: h * 0.51))

        case .chevronUp:
            p.move(to: CGPoint(x: w * 0.22, y: h * 0.64))
            p.addLine(to: CGPoint(x: w * 0.50, y: h * 0.36))
            p.addLine(to: CGPoint(x: w * 0.78, y: h * 0.64))

        case .copy:
            // 手绘两张叠放小纸片（抄下来）
            p.move(to: CGPoint(x: w * 0.34, y: h * 0.30))
            p.addLine(to: CGPoint(x: w * 0.80, y: h * 0.29))
            p.addLine(to: CGPoint(x: w * 0.79, y: h * 0.84))
            p.addLine(to: CGPoint(x: w * 0.35, y: h * 0.83))
            p.addLine(to: CGPoint(x: w * 0.34, y: h * 0.30))
            p.move(to: CGPoint(x: w * 0.64, y: h * 0.29))
            p.addLine(to: CGPoint(x: w * 0.63, y: h * 0.17))
            p.addLine(to: CGPoint(x: w * 0.20, y: h * 0.18))
            p.addLine(to: CGPoint(x: w * 0.21, y: h * 0.70))
            p.addLine(to: CGPoint(x: w * 0.34, y: h * 0.70))

        case .speaker:
            // 手绘小喇叭 + 两道声波弧线（念给我听）
            p.move(to: CGPoint(x: w * 0.15, y: h * 0.42))
            p.addLine(to: CGPoint(x: w * 0.32, y: h * 0.41))
            p.addLine(to: CGPoint(x: w * 0.54, y: h * 0.22))
            p.addLine(to: CGPoint(x: w * 0.55, y: h * 0.78))
            p.addLine(to: CGPoint(x: w * 0.32, y: h * 0.59))
            p.addLine(to: CGPoint(x: w * 0.16, y: h * 0.58))
            p.addLine(to: CGPoint(x: w * 0.15, y: h * 0.42))
            p.move(to: CGPoint(x: w * 0.67, y: h * 0.37))
            p.addQuadCurve(to: CGPoint(x: w * 0.67, y: h * 0.63), control: CGPoint(x: w * 0.76, y: h * 0.50))
            p.move(to: CGPoint(x: w * 0.78, y: h * 0.27))
            p.addQuadCurve(to: CGPoint(x: w * 0.78, y: h * 0.73), control: CGPoint(x: w * 0.91, y: h * 0.50))

        case .wifi:
            // 手绘三道由下至上递增的信号弧线 + 底点
            p.move(to: CGPoint(x: w * 0.14, y: h * 0.38))
            p.addQuadCurve(to: CGPoint(x: w * 0.86, y: h * 0.38), control: CGPoint(x: w * 0.50, y: h * 0.15))
            p.move(to: CGPoint(x: w * 0.26, y: h * 0.54))
            p.addQuadCurve(to: CGPoint(x: w * 0.74, y: h * 0.54), control: CGPoint(x: w * 0.50, y: h * 0.38))
            p.move(to: CGPoint(x: w * 0.38, y: h * 0.68))
            p.addQuadCurve(to: CGPoint(x: w * 0.62, y: h * 0.68), control: CGPoint(x: w * 0.50, y: h * 0.58))
            p.addEllipse(in: CGRect(x: w * 0.46, y: h * 0.76, width: w * 0.08, height: h * 0.08))

        case .bolt:
            // 手绘充电小闪电
            p.move(to: CGPoint(x: w * 0.58, y: h * 0.12))
            p.addLine(to: CGPoint(x: w * 0.28, y: h * 0.53))
            p.addLine(to: CGPoint(x: w * 0.52, y: h * 0.52))
            p.addLine(to: CGPoint(x: w * 0.42, y: h * 0.88))
            p.addLine(to: CGPoint(x: w * 0.74, y: h * 0.45))
            p.addLine(to: CGPoint(x: w * 0.50, y: h * 0.46))
            p.addLine(to: CGPoint(x: w * 0.58, y: h * 0.12))

        case .sparkle:
            // 手绘四角星芒 + 两颗小碎星点
            p.move(to: CGPoint(x: w * 0.48, y: h * 0.14))
            p.addQuadCurve(to: CGPoint(x: w * 0.82, y: h * 0.50), control: CGPoint(x: w * 0.52, y: h * 0.46))
            p.addQuadCurve(to: CGPoint(x: w * 0.48, y: h * 0.86), control: CGPoint(x: w * 0.52, y: h * 0.54))
            p.addQuadCurve(to: CGPoint(x: w * 0.14, y: h * 0.50), control: CGPoint(x: w * 0.44, y: h * 0.54))
            p.addQuadCurve(to: CGPoint(x: w * 0.48, y: h * 0.14), control: CGPoint(x: w * 0.44, y: h * 0.46))
            p.move(to: CGPoint(x: w * 0.78, y: h * 0.18))
            p.addLine(to: CGPoint(x: w * 0.84, y: h * 0.24))
            p.move(to: CGPoint(x: w * 0.84, y: h * 0.18))
            p.addLine(to: CGPoint(x: w * 0.78, y: h * 0.24))
            p.addEllipse(in: CGRect(x: w * 0.18, y: h * 0.76, width: w * 0.07, height: h * 0.07))

        case .battery:
            // 手绘微歪电池外框 + 电池头
            p.move(to: CGPoint(x: w * 0.12, y: h * 0.30))
            p.addLine(to: CGPoint(x: w * 0.78, y: h * 0.29))
            p.addLine(to: CGPoint(x: w * 0.79, y: h * 0.71))
            p.addLine(to: CGPoint(x: w * 0.13, y: h * 0.70))
            p.addLine(to: CGPoint(x: w * 0.12, y: h * 0.30))
            p.move(to: CGPoint(x: w * 0.86, y: h * 0.41))
            p.addLine(to: CGPoint(x: w * 0.87, y: h * 0.59))

        case .campfire:
            // 复刻 Grug 底部日历过往日期的手绘小篝火：底部交叉双木柴 + 摇曳外火苗 + 内火舌
            p.move(to: CGPoint(x: w * 0.18, y: h * 0.86))
            p.addLine(to: CGPoint(x: w * 0.82, y: h * 0.72))
            p.move(to: CGPoint(x: w * 0.20, y: h * 0.72))
            p.addLine(to: CGPoint(x: w * 0.80, y: h * 0.86))
            // 外火苗
            p.move(to: CGPoint(x: w * 0.30, y: h * 0.72))
            p.addCurve(
                to: CGPoint(x: w * 0.51, y: h * 0.14),
                control1: CGPoint(x: w * 0.19, y: h * 0.54),
                control2: CGPoint(x: w * 0.31, y: h * 0.28)
            )
            p.addCurve(
                to: CGPoint(x: w * 0.71, y: h * 0.72),
                control1: CGPoint(x: w * 0.72, y: h * 0.30),
                control2: CGPoint(x: w * 0.81, y: h * 0.55)
            )
            // 内火舌
            p.move(to: CGPoint(x: w * 0.42, y: h * 0.70))
            p.addCurve(
                to: CGPoint(x: w * 0.50, y: h * 0.42),
                control1: CGPoint(x: w * 0.38, y: h * 0.59),
                control2: CGPoint(x: w * 0.43, y: h * 0.48)
            )
            p.addCurve(
                to: CGPoint(x: w * 0.59, y: h * 0.70),
                control1: CGPoint(x: w * 0.58, y: h * 0.49),
                control2: CGPoint(x: w * 0.63, y: h * 0.60)
            )

        case .photo:
            // 手绘微倾拍立得相片：略歪和纸胶带小片 + 圆润手绘拍立得外框（宽下巴）+ 柔弧小山丘与手绘小太阳
            // 1. 顶部小胶带横片
            p.move(to: CGPoint(x: w * 0.37, y: h * 0.145))
            p.addQuadCurve(to: CGPoint(x: w * 0.62, y: h * 0.125), control: CGPoint(x: w * 0.50, y: h * 0.115))
            // 2. 微倾手绘拍立得外框（自然不规则圆角）
            p.move(to: CGPoint(x: w * 0.18, y: h * 0.215))
            p.addQuadCurve(to: CGPoint(x: w * 0.80, y: h * 0.185), control: CGPoint(x: w * 0.49, y: h * 0.175))
            p.addQuadCurve(to: CGPoint(x: w * 0.85, y: h * 0.255), control: CGPoint(x: w * 0.845, y: h * 0.19))
            p.addQuadCurve(to: CGPoint(x: w * 0.87, y: h * 0.785), control: CGPoint(x: w * 0.885, y: h * 0.52))
            p.addQuadCurve(to: CGPoint(x: w * 0.805, y: h * 0.855), control: CGPoint(x: w * 0.865, y: h * 0.845))
            p.addQuadCurve(to: CGPoint(x: w * 0.21, y: h * 0.875), control: CGPoint(x: w * 0.51, y: h * 0.89))
            p.addQuadCurve(to: CGPoint(x: w * 0.145, y: h * 0.81), control: CGPoint(x: w * 0.155, y: h * 0.865))
            p.addQuadCurve(to: CGPoint(x: w * 0.135, y: h * 0.275), control: CGPoint(x: w * 0.115, y: h * 0.54))
            p.addQuadCurve(to: CGPoint(x: w * 0.18, y: h * 0.215), control: CGPoint(x: w * 0.14, y: h * 0.22))
            // 3. 拍立得画幅底分割线（留出经典宽下巴）
            p.move(to: CGPoint(x: w * 0.175, y: h * 0.69))
            p.addQuadCurve(to: CGPoint(x: w * 0.835, y: h * 0.665), control: CGPoint(x: w * 0.50, y: h * 0.695))
            // 4. 柔和曲线小山丘（拒绝尖折直线）
            p.move(to: CGPoint(x: w * 0.21, y: h * 0.66))
            p.addQuadCurve(to: CGPoint(x: w * 0.48, y: h * 0.50), control: CGPoint(x: w * 0.34, y: h * 0.47))
            p.addQuadCurve(to: CGPoint(x: w * 0.79, y: h * 0.635), control: CGPoint(x: w * 0.64, y: h * 0.54))
            // 5. 右上手绘小太阳圆圈
            p.move(to: CGPoint(x: w * 0.64, y: h * 0.31))
            p.addCurve(
                to: CGPoint(x: w * 0.72, y: h * 0.39),
                control1: CGPoint(x: w * 0.70, y: h * 0.305),
                control2: CGPoint(x: w * 0.73, y: h * 0.35)
            )
            p.addCurve(
                to: CGPoint(x: w * 0.635, y: h * 0.43),
                control1: CGPoint(x: w * 0.71, y: h * 0.43),
                control2: CGPoint(x: w * 0.665, y: h * 0.44)
            )
            p.addCurve(
                to: CGPoint(x: w * 0.64, y: h * 0.31),
                control1: CGPoint(x: w * 0.585, y: h * 0.41),
                control2: CGPoint(x: w * 0.59, y: h * 0.315)
            )

        case .calendar:
            // 手绘月历外框 + 顶部双环 + 横栏 + 3x2 网格
            p.move(to: CGPoint(x: w * 0.15, y: h * 0.24))
            p.addQuadCurve(to: CGPoint(x: w * 0.85, y: h * 0.23), control: CGPoint(x: w * 0.50, y: h * 0.21))
            p.addQuadCurve(to: CGPoint(x: w * 0.84, y: h * 0.84), control: CGPoint(x: w * 0.87, y: h * 0.54))
            p.addQuadCurve(to: CGPoint(x: w * 0.16, y: h * 0.83), control: CGPoint(x: w * 0.50, y: h * 0.86))
            p.addQuadCurve(to: CGPoint(x: w * 0.15, y: h * 0.24), control: CGPoint(x: w * 0.13, y: h * 0.54))
            // 顶部双装订扣
            p.move(to: CGPoint(x: w * 0.34, y: h * 0.13))
            p.addLine(to: CGPoint(x: w * 0.34, y: h * 0.29))
            p.move(to: CGPoint(x: w * 0.66, y: h * 0.13))
            p.addLine(to: CGPoint(x: w * 0.66, y: h * 0.29))
            // 栏头分隔线
            p.move(to: CGPoint(x: w * 0.16, y: h * 0.41))
            p.addQuadCurve(to: CGPoint(x: w * 0.84, y: h * 0.40), control: CGPoint(x: w * 0.50, y: h * 0.42))
            // 内部手绘网格线
            p.move(to: CGPoint(x: w * 0.39, y: h * 0.42))
            p.addLine(to: CGPoint(x: w * 0.38, y: h * 0.82))
            p.move(to: CGPoint(x: w * 0.62, y: h * 0.42))
            p.addLine(to: CGPoint(x: w * 0.63, y: h * 0.82))
            p.move(to: CGPoint(x: w * 0.17, y: h * 0.62))
            p.addQuadCurve(to: CGPoint(x: w * 0.83, y: h * 0.61), control: CGPoint(x: w * 0.50, y: h * 0.63))

        case .pebble:
            // 非拟人的两块天然叠放小石子轮廓 + 简练排线纹理（无任何五官）
            // 下方大溪石（扁圆自然卵石）
            p.move(to: CGPoint(x: w * 0.13, y: h * 0.66))
            p.addCurve(
                to: CGPoint(x: w * 0.52, y: h * 0.47),
                control1: CGPoint(x: w * 0.12, y: h * 0.51),
                control2: CGPoint(x: w * 0.31, y: h * 0.46)
            )
            p.addCurve(
                to: CGPoint(x: w * 0.87, y: h * 0.67),
                control1: CGPoint(x: w * 0.74, y: h * 0.48),
                control2: CGPoint(x: w * 0.88, y: h * 0.55)
            )
            p.addCurve(
                to: CGPoint(x: w * 0.49, y: h * 0.84),
                control1: CGPoint(x: w * 0.86, y: h * 0.79),
                control2: CGPoint(x: w * 0.70, y: h * 0.85)
            )
            p.addCurve(
                to: CGPoint(x: w * 0.13, y: h * 0.66),
                control1: CGPoint(x: w * 0.27, y: h * 0.83),
                control2: CGPoint(x: w * 0.14, y: h * 0.77)
            )
            // 上方小卵石（微倾自然叠放在大石脊上）
            p.move(to: CGPoint(x: w * 0.28, y: h * 0.36))
            p.addCurve(
                to: CGPoint(x: w * 0.51, y: h * 0.19),
                control1: CGPoint(x: w * 0.27, y: h * 0.24),
                control2: CGPoint(x: w * 0.39, y: h * 0.18)
            )
            p.addCurve(
                to: CGPoint(x: w * 0.72, y: h * 0.35),
                control1: CGPoint(x: w * 0.64, y: h * 0.20),
                control2: CGPoint(x: w * 0.73, y: h * 0.26)
            )
            p.addCurve(
                to: CGPoint(x: w * 0.49, y: h * 0.47),
                control1: CGPoint(x: w * 0.71, y: h * 0.44),
                control2: CGPoint(x: w * 0.61, y: h * 0.48)
            )
            p.addCurve(
                to: CGPoint(x: w * 0.28, y: h * 0.36),
                control1: CGPoint(x: w * 0.37, y: h * 0.46),
                control2: CGPoint(x: w * 0.29, y: h * 0.43)
            )
            // 简练石面斜向排线纹理（下石右下暗面 + 上石右下暗面）
            let hatches: [(CGPoint, CGPoint)] = [
                (CGPoint(x: w * 0.56, y: h * 0.76), CGPoint(x: w * 0.64, y: h * 0.68)),
                (CGPoint(x: w * 0.65, y: h * 0.76), CGPoint(x: w * 0.74, y: h * 0.67)),
                (CGPoint(x: w * 0.74, y: h * 0.74), CGPoint(x: w * 0.80, y: h * 0.68)),
                (CGPoint(x: w * 0.52, y: h * 0.42), CGPoint(x: w * 0.58, y: h * 0.36)),
                (CGPoint(x: w * 0.60, y: h * 0.42), CGPoint(x: w * 0.66, y: h * 0.36))
            ]
            for (start, end) in hatches {
                p.move(to: start)
                p.addLine(to: end)
            }
        }

        return p
    }
}

// MARK: - 16 种每日随机手绘小图标（GrugDailyDoodleKind & GrugDailyDoodleIcon）

/// 每日随机切换的 16 种手绘单线小图标（与 Grug 小篝火同一支圆头签字笔质感）。
/// 采用 SplitMix64 确定性 16 日洗牌袋 + 跨周期边界防重映射：
/// - 同一天在 App、月历、小组件全端绝对一致；
/// - 相邻两天（任意整数 dayNumber 与 dayNumber - 1）数学上绝不重复；
/// - 任意连续 30 天都能自然轮现全部 16 枚图标。
public enum GrugDailyDoodleKind: String, CaseIterable, Hashable, Sendable {
    case campfire      // 篝火
    case pebble        // 天然叠石
    case sprout        // 石缝小芽
    case crescentMoon  // 弯月与星
    case sunburst      // 小太阳
    case cloud         // 软云朵
    case teacup        // 冒热气的茶杯
    case leaf          // 小树叶
    case sparkleStar   // 手绘星芒
    case wave          // 小水波
    case mountain      // 小山丘
    case umbrella      // 雨滴小伞
    case kite          // 纸风筝
    case lantern       // 暖小烛火
    case bird          // 简笔飞鸟
    case wildflower    // 野小花

    /// 按 dayNumber 确定性伪随机挑选图标，且保证相邻两天绝不重复。
    public static func forDayNumber(_ dayNumber: Int) -> GrugDailyDoodleKind {
        let all = allCases
        let count = all.count
        precondition(count >= 3, "GrugDailyDoodleKind requires at least 3 cases")

        let (epoch, slot) = floorDivMod(Int64(dayNumber), by: Int64(count))
        var perm = shuffledIndices(forEpoch: epoch, count: count)
        let prevLast = shuffledIndices(forEpoch: epoch &- 1, count: count)[count - 1]
        // 若当前周期首日与上一周期末日撞图，交换 0 与 1 位（不改动末位 count - 1，保证 O(1) 无递归）
        if perm[0] == prevLast {
            perm.swapAt(0, 1)
        }
        return all[perm[slot]]
    }

    /// 按 dayNumber 给出轻微手绘自然倾角（-6° ... +6°）。
    public static func tiltDegrees(forDayNumber dayNumber: Int) -> Double {
        let raw = UInt64(bitPattern: Int64(dayNumber))
        let mixed = splitMix64(raw ^ 0x517C_C1B7_2722_0A95)
        let unit = Double(mixed >> 11) / Double(UInt64(1) << 53)
        return (unit * 12.0) - 6.0
    }

    public var accessibilityTitle: String {
        switch self {
        case .campfire: return "小篝火"
        case .pebble: return "天然叠石"
        case .sprout: return "石缝小芽"
        case .crescentMoon: return "弯月与星"
        case .sunburst: return "小太阳"
        case .cloud: return "软云朵"
        case .teacup: return "热茶杯"
        case .leaf: return "小树叶"
        case .sparkleStar: return "手绘星芒"
        case .wave: return "小水波"
        case .mountain: return "小山丘"
        case .umbrella: return "雨滴小伞"
        case .kite: return "纸风筝"
        case .lantern: return "暖小烛火"
        case .bird: return "简笔飞鸟"
        case .wildflower: return "野小花"
        }
    }

    // MARK: 确定性 SplitMix64 混合与洗牌袋

    private static func splitMix64(_ value: UInt64) -> UInt64 {
        var z = value &+ 0x9E37_79B9_7F4A_7C15
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }

    private static func floorDivMod(_ value: Int64, by divisor: Int64) -> (quotient: Int64, remainder: Int) {
        let q = value / divisor
        let r = value % divisor
        if r < 0 {
            return (q &- 1, Int(r + divisor))
        }
        return (q, Int(r))
    }

    private static func shuffledIndices(forEpoch epoch: Int64, count: Int) -> [Int] {
        var indices = Array(0..<count)
        var state = UInt64(bitPattern: epoch) ^ 0x243F_6A88_85A3_08D3
        var i = count - 1
        while i > 0 {
            state = splitMix64(state)
            let j = Int(state % UInt64(i + 1))
            if i != j {
                indices.swapAt(i, j)
            }
            i -= 1
        }
        return indices
    }
}

/// 每日手绘小图标视图（全矢量圆头单线，与 Grug 风格一致）。
public struct GrugDailyDoodleIcon: View {
    public let kind: GrugDailyDoodleKind
    public var size: CGFloat
    public var lineWidth: CGFloat

    public init(_ kind: GrugDailyDoodleKind, size: CGFloat = 20, lineWidth: CGFloat = 1.65) {
        self.kind = kind
        self.size = size
        self.lineWidth = lineWidth
    }

    public init(dayNumber: Int, size: CGFloat = 20, lineWidth: CGFloat = 1.65) {
        self.kind = GrugDailyDoodleKind.forDayNumber(dayNumber)
        self.size = size
        self.lineWidth = lineWidth
    }

    public var body: some View {
        GrugDailyDoodleShape(kind: kind)
            .stroke(
                style: StrokeStyle(
                    lineWidth: lineWidth,
                    lineCap: .round,
                    lineJoin: .round
                )
            )
            .frame(width: size, height: size)
    }
}

private struct GrugDailyDoodleShape: Shape, Sendable {
    let kind: GrugDailyDoodleKind

    func path(in rect: CGRect) -> Path {
        let w = rect.width
        let h = rect.height
        var p = Path()

        switch kind {
        case .campfire:
            // 交叉双柴 + 摇曳外火苗 + 内火舌 + 一星微火点
            p.move(to: CGPoint(x: w * 0.17, y: h * 0.85))
            p.addQuadCurve(to: CGPoint(x: w * 0.83, y: h * 0.72), control: CGPoint(x: w * 0.50, y: h * 0.77))
            p.move(to: CGPoint(x: w * 0.19, y: h * 0.72))
            p.addQuadCurve(to: CGPoint(x: w * 0.81, y: h * 0.85), control: CGPoint(x: w * 0.51, y: h * 0.80))
            // 外火苗
            p.move(to: CGPoint(x: w * 0.30, y: h * 0.71))
            p.addCurve(
                to: CGPoint(x: w * 0.51, y: h * 0.14),
                control1: CGPoint(x: w * 0.19, y: h * 0.53),
                control2: CGPoint(x: w * 0.31, y: h * 0.27)
            )
            p.addCurve(
                to: CGPoint(x: w * 0.71, y: h * 0.71),
                control1: CGPoint(x: w * 0.72, y: h * 0.29),
                control2: CGPoint(x: w * 0.81, y: h * 0.54)
            )
            // 内火舌
            p.move(to: CGPoint(x: w * 0.42, y: h * 0.70))
            p.addCurve(
                to: CGPoint(x: w * 0.50, y: h * 0.42),
                control1: CGPoint(x: w * 0.38, y: h * 0.59),
                control2: CGPoint(x: w * 0.43, y: h * 0.48)
            )
            p.addCurve(
                to: CGPoint(x: w * 0.59, y: h * 0.70),
                control1: CGPoint(x: w * 0.58, y: h * 0.49),
                control2: CGPoint(x: w * 0.63, y: h * 0.60)
            )
            // 右上一粒小火星
            p.move(to: CGPoint(x: w * 0.72, y: h * 0.24))
            p.addLine(to: CGPoint(x: w * 0.75, y: h * 0.21))

        case .pebble:
            // 两块自然叠放的河卵石 + 极简石面排线
            p.move(to: CGPoint(x: w * 0.13, y: h * 0.66))
            p.addCurve(
                to: CGPoint(x: w * 0.52, y: h * 0.47),
                control1: CGPoint(x: w * 0.12, y: h * 0.51),
                control2: CGPoint(x: w * 0.31, y: h * 0.46)
            )
            p.addCurve(
                to: CGPoint(x: w * 0.87, y: h * 0.67),
                control1: CGPoint(x: w * 0.74, y: h * 0.48),
                control2: CGPoint(x: w * 0.88, y: h * 0.55)
            )
            p.addCurve(
                to: CGPoint(x: w * 0.49, y: h * 0.84),
                control1: CGPoint(x: w * 0.86, y: h * 0.79),
                control2: CGPoint(x: w * 0.70, y: h * 0.85)
            )
            p.addCurve(
                to: CGPoint(x: w * 0.13, y: h * 0.66),
                control1: CGPoint(x: w * 0.27, y: h * 0.83),
                control2: CGPoint(x: w * 0.14, y: h * 0.77)
            )
            // 上石
            p.move(to: CGPoint(x: w * 0.28, y: h * 0.36))
            p.addCurve(
                to: CGPoint(x: w * 0.51, y: h * 0.19),
                control1: CGPoint(x: w * 0.27, y: h * 0.24),
                control2: CGPoint(x: w * 0.39, y: h * 0.18)
            )
            p.addCurve(
                to: CGPoint(x: w * 0.72, y: h * 0.35),
                control1: CGPoint(x: w * 0.64, y: h * 0.20),
                control2: CGPoint(x: w * 0.73, y: h * 0.26)
            )
            p.addCurve(
                to: CGPoint(x: w * 0.49, y: h * 0.47),
                control1: CGPoint(x: w * 0.71, y: h * 0.44),
                control2: CGPoint(x: w * 0.61, y: h * 0.48)
            )
            p.addCurve(
                to: CGPoint(x: w * 0.28, y: h * 0.36),
                control1: CGPoint(x: w * 0.37, y: h * 0.46),
                control2: CGPoint(x: w * 0.29, y: h * 0.43)
            )
            // 简练暗面排线
            let hatches: [(CGPoint, CGPoint)] = [
                (CGPoint(x: w * 0.57, y: h * 0.76), CGPoint(x: w * 0.65, y: h * 0.68)),
                (CGPoint(x: w * 0.67, y: h * 0.76), CGPoint(x: w * 0.76, y: h * 0.67)),
                (CGPoint(x: w * 0.54, y: h * 0.42), CGPoint(x: w * 0.61, y: h * 0.35))
            ]
            for (start, end) in hatches {
                p.move(to: start)
                p.addLine(to: end)
            }

        case .sprout:
            // 石缝地平微弧 + 柔弯小茎 + 左右错落双嫩叶
            p.move(to: CGPoint(x: w * 0.18, y: h * 0.82))
            p.addQuadCurve(to: CGPoint(x: w * 0.82, y: h * 0.81), control: CGPoint(x: w * 0.50, y: h * 0.76))
            // 嫩茎
            p.move(to: CGPoint(x: w * 0.49, y: h * 0.79))
            p.addCurve(
                to: CGPoint(x: w * 0.51, y: h * 0.42),
                control1: CGPoint(x: w * 0.47, y: h * 0.66),
                control2: CGPoint(x: w * 0.53, y: h * 0.54)
            )
            // 左嫩叶
            p.move(to: CGPoint(x: w * 0.49, y: h * 0.55))
            p.addCurve(
                to: CGPoint(x: w * 0.19, y: h * 0.35),
                control1: CGPoint(x: w * 0.34, y: h * 0.54),
                control2: CGPoint(x: w * 0.22, y: h * 0.46)
            )
            p.addCurve(
                to: CGPoint(x: w * 0.49, y: h * 0.55),
                control1: CGPoint(x: w * 0.30, y: h * 0.27),
                control2: CGPoint(x: w * 0.45, y: h * 0.37)
            )
            // 右嫩叶（略高舒展）
            p.move(to: CGPoint(x: w * 0.51, y: h * 0.45))
            p.addCurve(
                to: CGPoint(x: w * 0.81, y: h * 0.22),
                control1: CGPoint(x: w * 0.54, y: h * 0.27),
                control2: CGPoint(x: w * 0.69, y: h * 0.19)
            )
            p.addCurve(
                to: CGPoint(x: w * 0.51, y: h * 0.45),
                control1: CGPoint(x: w * 0.77, y: h * 0.39),
                control2: CGPoint(x: w * 0.65, y: h * 0.48)
            )

        case .crescentMoon:
            // 手绘弯月 + 怀中小星芒与微星点
            p.move(to: CGPoint(x: w * 0.56, y: h * 0.16))
            p.addCurve(
                to: CGPoint(x: w * 0.17, y: h * 0.54),
                control1: CGPoint(x: w * 0.31, y: h * 0.17),
                control2: CGPoint(x: w * 0.16, y: h * 0.35)
            )
            p.addCurve(
                to: CGPoint(x: w * 0.66, y: h * 0.81),
                control1: CGPoint(x: w * 0.18, y: h * 0.75),
                control2: CGPoint(x: w * 0.43, y: h * 0.88)
            )
            p.addCurve(
                to: CGPoint(x: w * 0.39, y: h * 0.51),
                control1: CGPoint(x: w * 0.49, y: h * 0.76),
                control2: CGPoint(x: w * 0.38, y: h * 0.65)
            )
            p.addCurve(
                to: CGPoint(x: w * 0.56, y: h * 0.16),
                control1: CGPoint(x: w * 0.39, y: h * 0.35),
                control2: CGPoint(x: w * 0.45, y: h * 0.23)
            )
            // 伴星十字芒
            p.move(to: CGPoint(x: w * 0.72, y: h * 0.25))
            p.addQuadCurve(to: CGPoint(x: w * 0.71, y: h * 0.43), control: CGPoint(x: w * 0.73, y: h * 0.34))
            p.move(to: CGPoint(x: w * 0.63, y: h * 0.34))
            p.addQuadCurve(to: CGPoint(x: w * 0.81, y: h * 0.33), control: CGPoint(x: w * 0.72, y: h * 0.35))
            // 小碎星
            p.move(to: CGPoint(x: w * 0.78, y: h * 0.56))
            p.addLine(to: CGPoint(x: w * 0.81, y: h * 0.58))

        case .sunburst:
            // 手绘微歪小太阳 + 8 道长短微差射线
            p.move(to: CGPoint(x: w * 0.33, y: h * 0.51))
            p.addCurve(
                to: CGPoint(x: w * 0.51, y: h * 0.32),
                control1: CGPoint(x: w * 0.32, y: h * 0.39),
                control2: CGPoint(x: w * 0.40, y: h * 0.31)
            )
            p.addCurve(
                to: CGPoint(x: w * 0.68, y: h * 0.50),
                control1: CGPoint(x: w * 0.63, y: h * 0.32),
                control2: CGPoint(x: w * 0.69, y: h * 0.40)
            )
            p.addCurve(
                to: CGPoint(x: w * 0.49, y: h * 0.68),
                control1: CGPoint(x: w * 0.67, y: h * 0.62),
                control2: CGPoint(x: w * 0.59, y: h * 0.69)
            )
            p.addCurve(
                to: CGPoint(x: w * 0.33, y: h * 0.51),
                control1: CGPoint(x: w * 0.39, y: h * 0.67),
                control2: CGPoint(x: w * 0.33, y: h * 0.60)
            )
            let rays: [(CGPoint, CGPoint)] = [
                (CGPoint(x: w * 0.50, y: h * 0.13), CGPoint(x: w * 0.51, y: h * 0.24)),
                (CGPoint(x: w * 0.50, y: h * 0.76), CGPoint(x: w * 0.49, y: h * 0.87)),
                (CGPoint(x: w * 0.13, y: h * 0.50), CGPoint(x: w * 0.24, y: h * 0.51)),
                (CGPoint(x: w * 0.76, y: h * 0.49), CGPoint(x: w * 0.87, y: h * 0.50)),
                (CGPoint(x: w * 0.23, y: h * 0.24), CGPoint(x: w * 0.31, y: h * 0.31)),
                (CGPoint(x: w * 0.77, y: h * 0.23), CGPoint(x: w * 0.69, y: h * 0.31)),
                (CGPoint(x: w * 0.24, y: h * 0.76), CGPoint(x: w * 0.32, y: h * 0.68)),
                (CGPoint(x: w * 0.76, y: h * 0.77), CGPoint(x: w * 0.68, y: h * 0.69))
            ]
            for (start, end) in rays {
                p.move(to: start)
                p.addLine(to: end)
            }

        case .cloud:
            // 一笔软绵手绘积云 + 云下微风短弧
            p.move(to: CGPoint(x: w * 0.24, y: h * 0.69))
            p.addCurve(
                to: CGPoint(x: w * 0.28, y: h * 0.44),
                control1: CGPoint(x: w * 0.12, y: h * 0.68),
                control2: CGPoint(x: w * 0.13, y: h * 0.46)
            )
            p.addCurve(
                to: CGPoint(x: w * 0.62, y: h * 0.39),
                control1: CGPoint(x: w * 0.30, y: h * 0.23),
                control2: CGPoint(x: w * 0.59, y: h * 0.22)
            )
            p.addCurve(
                to: CGPoint(x: w * 0.76, y: h * 0.68),
                control1: CGPoint(x: w * 0.81, y: h * 0.38),
                control2: CGPoint(x: w * 0.90, y: h * 0.65)
            )
            p.addQuadCurve(
                to: CGPoint(x: w * 0.24, y: h * 0.69),
                control: CGPoint(x: w * 0.50, y: h * 0.72)
            )
            // 底部一笔轻盈浮云拖线
            p.move(to: CGPoint(x: w * 0.34, y: h * 0.80))
            p.addQuadCurve(to: CGPoint(x: w * 0.65, y: h * 0.79), control: CGPoint(x: w * 0.50, y: h * 0.83))

        case .teacup:
            // 冒热气的手绘小茶杯（微收底杯身 + 圆耳把 + 两缕热气）
            p.move(to: CGPoint(x: w * 0.20, y: h * 0.45))
            p.addQuadCurve(to: CGPoint(x: w * 0.68, y: h * 0.44), control: CGPoint(x: w * 0.44, y: h * 0.48))
            p.addCurve(
                to: CGPoint(x: w * 0.58, y: h * 0.80),
                control1: CGPoint(x: w * 0.68, y: h * 0.64),
                control2: CGPoint(x: w * 0.65, y: h * 0.76)
            )
            p.addQuadCurve(to: CGPoint(x: w * 0.30, y: h * 0.80), control: CGPoint(x: w * 0.44, y: h * 0.83))
            p.addCurve(
                to: CGPoint(x: w * 0.20, y: h * 0.45),
                control1: CGPoint(x: w * 0.23, y: h * 0.76),
                control2: CGPoint(x: w * 0.20, y: h * 0.64)
            )
            // 杯耳
            p.move(to: CGPoint(x: w * 0.67, y: h * 0.50))
            p.addCurve(
                to: CGPoint(x: w * 0.64, y: h * 0.70),
                control1: CGPoint(x: w * 0.85, y: h * 0.48),
                control2: CGPoint(x: w * 0.84, y: h * 0.71)
            )
            // 两缕轻飘热气
            p.move(to: CGPoint(x: w * 0.36, y: h * 0.37))
            p.addCurve(
                to: CGPoint(x: w * 0.37, y: h * 0.17),
                control1: CGPoint(x: w * 0.31, y: h * 0.30),
                control2: CGPoint(x: w * 0.42, y: h * 0.24)
            )
            p.move(to: CGPoint(x: w * 0.52, y: h * 0.36))
            p.addCurve(
                to: CGPoint(x: w * 0.53, y: h * 0.16),
                control1: CGPoint(x: w * 0.47, y: h * 0.29),
                control2: CGPoint(x: w * 0.58, y: h * 0.23)
            )

        case .leaf:
            // 斜卧手绘小树叶 + 柔弯叶脉
            p.move(to: CGPoint(x: w * 0.28, y: h * 0.71))
            p.addCurve(
                to: CGPoint(x: w * 0.80, y: h * 0.18),
                control1: CGPoint(x: w * 0.21, y: h * 0.42),
                control2: CGPoint(x: w * 0.46, y: h * 0.19)
            )
            p.addCurve(
                to: CGPoint(x: w * 0.28, y: h * 0.71),
                control1: CGPoint(x: w * 0.79, y: h * 0.54),
                control2: CGPoint(x: w * 0.57, y: h * 0.76)
            )
            // 叶柄与主叶脉
            p.move(to: CGPoint(x: w * 0.17, y: h * 0.83))
            p.addQuadCurve(to: CGPoint(x: w * 0.73, y: h * 0.25), control: CGPoint(x: w * 0.44, y: h * 0.53))
            // 侧叶脉
            p.move(to: CGPoint(x: w * 0.42, y: h * 0.56))
            p.addLine(to: CGPoint(x: w * 0.38, y: h * 0.42))
            p.move(to: CGPoint(x: w * 0.47, y: h * 0.52))
            p.addLine(to: CGPoint(x: w * 0.61, y: h * 0.54))
            p.move(to: CGPoint(x: w * 0.56, y: h * 0.42))
            p.addLine(to: CGPoint(x: w * 0.54, y: h * 0.30))

        case .sparkleStar:
            // 手绘四角星芒 + 右上小星叉 + 左下小星点
            p.move(to: CGPoint(x: w * 0.47, y: h * 0.14))
            p.addQuadCurve(to: CGPoint(x: w * 0.81, y: h * 0.50), control: CGPoint(x: w * 0.51, y: h * 0.45))
            p.addQuadCurve(to: CGPoint(x: w * 0.46, y: h * 0.85), control: CGPoint(x: w * 0.51, y: h * 0.55))
            p.addQuadCurve(to: CGPoint(x: w * 0.14, y: h * 0.49), control: CGPoint(x: w * 0.43, y: h * 0.54))
            p.addQuadCurve(to: CGPoint(x: w * 0.47, y: h * 0.14), control: CGPoint(x: w * 0.43, y: h * 0.45))
            // 右上小十字星
            p.move(to: CGPoint(x: w * 0.78, y: h * 0.17))
            p.addLine(to: CGPoint(x: w * 0.79, y: h * 0.29))
            p.move(to: CGPoint(x: w * 0.73, y: h * 0.23))
            p.addLine(to: CGPoint(x: w * 0.85, y: h * 0.22))
            // 左下小点弧
            p.move(to: CGPoint(x: w * 0.19, y: h * 0.78))
            p.addQuadCurve(to: CGPoint(x: w * 0.24, y: h * 0.76), control: CGPoint(x: w * 0.21, y: h * 0.74))

        case .wave:
            // 三层叠荡手绘小水波（顶层带小浪卷）
            p.move(to: CGPoint(x: w * 0.13, y: h * 0.46))
            p.addCurve(
                to: CGPoint(x: w * 0.47, y: h * 0.23),
                control1: CGPoint(x: w * 0.24, y: h * 0.38),
                control2: CGPoint(x: w * 0.34, y: h * 0.21)
            )
            p.addCurve(
                to: CGPoint(x: w * 0.44, y: h * 0.42),
                control1: CGPoint(x: w * 0.58, y: h * 0.25),
                control2: CGPoint(x: w * 0.55, y: h * 0.42)
            )
            p.addCurve(
                to: CGPoint(x: w * 0.87, y: h * 0.38),
                control1: CGPoint(x: w * 0.62, y: h * 0.47),
                control2: CGPoint(x: w * 0.74, y: h * 0.45)
            )
            // 中波
            p.move(to: CGPoint(x: w * 0.15, y: h * 0.63))
            p.addCurve(
                to: CGPoint(x: w * 0.51, y: h * 0.61),
                control1: CGPoint(x: w * 0.27, y: h * 0.55),
                control2: CGPoint(x: w * 0.39, y: h * 0.68)
            )
            p.addCurve(
                to: CGPoint(x: w * 0.85, y: h * 0.60),
                control1: CGPoint(x: w * 0.63, y: h * 0.54),
                control2: CGPoint(x: w * 0.74, y: h * 0.66)
            )
            // 底波
            p.move(to: CGPoint(x: w * 0.24, y: h * 0.78))
            p.addCurve(
                to: CGPoint(x: w * 0.76, y: h * 0.77),
                control1: CGPoint(x: w * 0.41, y: h * 0.72),
                control2: CGPoint(x: w * 0.59, y: h * 0.83)
            )

        case .mountain:
            // 手绘大小叠山丘 + 主峰小雪线 + 地平线
            p.move(to: CGPoint(x: w * 0.12, y: h * 0.78))
            p.addQuadCurve(to: CGPoint(x: w * 0.88, y: h * 0.77), control: CGPoint(x: w * 0.50, y: h * 0.80))
            // 主峰
            p.move(to: CGPoint(x: w * 0.16, y: h * 0.77))
            p.addQuadCurve(to: CGPoint(x: w * 0.43, y: h * 0.24), control: CGPoint(x: w * 0.28, y: h * 0.51))
            p.addQuadCurve(to: CGPoint(x: w * 0.71, y: h * 0.77), control: CGPoint(x: w * 0.57, y: h * 0.49))
            // 右侧远山
            p.move(to: CGPoint(x: w * 0.56, y: h * 0.53))
            p.addQuadCurve(to: CGPoint(x: w * 0.70, y: h * 0.39), control: CGPoint(x: w * 0.63, y: h * 0.44))
            p.addQuadCurve(to: CGPoint(x: w * 0.85, y: h * 0.77), control: CGPoint(x: w * 0.78, y: h * 0.56))
            // 山顶手绘雪冠波纹
            p.move(to: CGPoint(x: w * 0.34, y: h * 0.42))
            p.addQuadCurve(to: CGPoint(x: w * 0.43, y: h * 0.46), control: CGPoint(x: w * 0.39, y: h * 0.46))
            p.addQuadCurve(to: CGPoint(x: w * 0.52, y: h * 0.41), control: CGPoint(x: w * 0.48, y: h * 0.41))

        case .umbrella:
            // 伞顶小尖 + 圆穹伞面 + 三道波浪伞檐 + 弯钩伞柄 + 两颗细雨滴
            p.move(to: CGPoint(x: w * 0.50, y: h * 0.14))
            p.addLine(to: CGPoint(x: w * 0.50, y: h * 0.21))
            // 穹顶
            p.move(to: CGPoint(x: w * 0.14, y: h * 0.52))
            p.addCurve(
                to: CGPoint(x: w * 0.50, y: h * 0.21),
                control1: CGPoint(x: w * 0.16, y: h * 0.31),
                control2: CGPoint(x: w * 0.32, y: h * 0.21)
            )
            p.addCurve(
                to: CGPoint(x: w * 0.86, y: h * 0.51),
                control1: CGPoint(x: w * 0.68, y: h * 0.21),
                control2: CGPoint(x: w * 0.84, y: h * 0.31)
            )
            // 三段波浪伞檐
            p.move(to: CGPoint(x: w * 0.14, y: h * 0.52))
            p.addQuadCurve(to: CGPoint(x: w * 0.38, y: h * 0.52), control: CGPoint(x: w * 0.26, y: h * 0.44))
            p.addQuadCurve(to: CGPoint(x: w * 0.62, y: h * 0.51), control: CGPoint(x: w * 0.50, y: h * 0.44))
            p.addQuadCurve(to: CGPoint(x: w * 0.86, y: h * 0.51), control: CGPoint(x: w * 0.74, y: h * 0.44))
            // 伞杆与 J 形弯钩
            p.move(to: CGPoint(x: w * 0.50, y: h * 0.50))
            p.addLine(to: CGPoint(x: w * 0.50, y: h * 0.77))
            p.addCurve(
                to: CGPoint(x: w * 0.36, y: h * 0.79),
                control1: CGPoint(x: w * 0.50, y: h * 0.86),
                control2: CGPoint(x: w * 0.37, y: h * 0.87)
            )
            // 两点斜雨丝
            p.move(to: CGPoint(x: w * 0.23, y: h * 0.65))
            p.addLine(to: CGPoint(x: w * 0.20, y: h * 0.73))
            p.move(to: CGPoint(x: w * 0.79, y: h * 0.64))
            p.addLine(to: CGPoint(x: w * 0.76, y: h * 0.72))

        case .kite:
            // 微倾手绘纸风筝 + 十字竹骨 + 飘带长尾与蝴蝶结短撇
            p.move(to: CGPoint(x: w * 0.55, y: h * 0.14))
            p.addQuadCurve(to: CGPoint(x: w * 0.81, y: h * 0.40), control: CGPoint(x: w * 0.70, y: h * 0.25))
            p.addQuadCurve(to: CGPoint(x: w * 0.46, y: h * 0.64), control: CGPoint(x: w * 0.65, y: h * 0.55))
            p.addQuadCurve(to: CGPoint(x: w * 0.23, y: h * 0.37), control: CGPoint(x: w * 0.33, y: h * 0.51))
            p.addQuadCurve(to: CGPoint(x: w * 0.55, y: h * 0.14), control: CGPoint(x: w * 0.38, y: h * 0.23))
            // 内部交叉骨架
            p.move(to: CGPoint(x: w * 0.55, y: h * 0.15))
            p.addQuadCurve(to: CGPoint(x: w * 0.46, y: h * 0.63), control: CGPoint(x: w * 0.51, y: h * 0.39))
            p.move(to: CGPoint(x: w * 0.24, y: h * 0.37))
            p.addQuadCurve(to: CGPoint(x: w * 0.80, y: h * 0.40), control: CGPoint(x: w * 0.52, y: h * 0.35))
            // 轻飘风筝尾线
            p.move(to: CGPoint(x: w * 0.46, y: h * 0.64))
            p.addCurve(
                to: CGPoint(x: w * 0.64, y: h * 0.86),
                control1: CGPoint(x: w * 0.36, y: h * 0.78),
                control2: CGPoint(x: w * 0.56, y: h * 0.74)
            )
            // 尾线小纸结
            p.move(to: CGPoint(x: w * 0.39, y: h * 0.74))
            p.addLine(to: CGPoint(x: w * 0.47, y: h * 0.77))

        case .lantern:
            // 暖小烛火：微融手绘短蜡烛 + 摇曳水滴火苗 + 三道暖光
            p.move(to: CGPoint(x: w * 0.33, y: h * 0.54))
            p.addQuadCurve(to: CGPoint(x: w * 0.67, y: h * 0.53), control: CGPoint(x: w * 0.50, y: h * 0.58))
            p.addLine(to: CGPoint(x: w * 0.66, y: h * 0.83))
            p.addQuadCurve(to: CGPoint(x: w * 0.34, y: h * 0.83), control: CGPoint(x: w * 0.50, y: h * 0.86))
            p.addLine(to: CGPoint(x: w * 0.33, y: h * 0.54))
            // 烛芯
            p.move(to: CGPoint(x: w * 0.50, y: h * 0.53))
            p.addLine(to: CGPoint(x: w * 0.50, y: h * 0.46))
            // 摇曳水滴烛火
            p.move(to: CGPoint(x: w * 0.50, y: h * 0.46))
            p.addCurve(
                to: CGPoint(x: w * 0.51, y: h * 0.21),
                control1: CGPoint(x: w * 0.37, y: h * 0.41),
                control2: CGPoint(x: w * 0.41, y: h * 0.28)
            )
            p.addCurve(
                to: CGPoint(x: w * 0.50, y: h * 0.46),
                control1: CGPoint(x: w * 0.61, y: h * 0.28),
                control2: CGPoint(x: w * 0.63, y: h * 0.41)
            )
            // 三道暖光短芒
            p.move(to: CGPoint(x: w * 0.51, y: h * 0.12))
            p.addLine(to: CGPoint(x: w * 0.51, y: h * 0.15))
            p.move(to: CGPoint(x: w * 0.27, y: h * 0.32))
            p.addLine(to: CGPoint(x: w * 0.33, y: h * 0.34))
            p.move(to: CGPoint(x: w * 0.74, y: h * 0.31))
            p.addLine(to: CGPoint(x: w * 0.68, y: h * 0.33))

        case .bird:
            // 一大一小简笔飞鸟（柔弧双翼）
            p.move(to: CGPoint(x: w * 0.14, y: h * 0.57))
            p.addCurve(
                to: CGPoint(x: w * 0.47, y: h * 0.59),
                control1: CGPoint(x: w * 0.24, y: h * 0.34),
                control2: CGPoint(x: w * 0.42, y: h * 0.39)
            )
            p.addCurve(
                to: CGPoint(x: w * 0.81, y: h * 0.50),
                control1: CGPoint(x: w * 0.55, y: h * 0.35),
                control2: CGPoint(x: w * 0.72, y: h * 0.34)
            )
            // 腹部微弧暗示小身躯
            p.move(to: CGPoint(x: w * 0.41, y: h * 0.61))
            p.addQuadCurve(to: CGPoint(x: w * 0.55, y: h * 0.61), control: CGPoint(x: w * 0.48, y: h * 0.69))
            // 远空伴飞小鸟
            p.move(to: CGPoint(x: w * 0.57, y: h * 0.28))
            p.addQuadCurve(to: CGPoint(x: w * 0.71, y: h * 0.29), control: CGPoint(x: w * 0.65, y: h * 0.19))
            p.addQuadCurve(to: CGPoint(x: w * 0.86, y: h * 0.23), control: CGPoint(x: w * 0.78, y: h * 0.18))

        case .wildflower:
            // 五瓣手绘野小花 + 轻弯花茎与侧叶
            // 柔弯花茎
            p.move(to: CGPoint(x: w * 0.49, y: h * 0.48))
            p.addCurve(
                to: CGPoint(x: w * 0.45, y: h * 0.86),
                control1: CGPoint(x: w * 0.51, y: h * 0.62),
                control2: CGPoint(x: w * 0.44, y: h * 0.74)
            )
            // 侧小叶
            p.move(to: CGPoint(x: w * 0.48, y: h * 0.71))
            p.addQuadCurve(to: CGPoint(x: w * 0.70, y: h * 0.61), control: CGPoint(x: w * 0.57, y: h * 0.60))
            p.addQuadCurve(to: CGPoint(x: w * 0.48, y: h * 0.71), control: CGPoint(x: w * 0.63, y: h * 0.72))
            // 花心微歪小圆
            p.move(to: CGPoint(x: w * 0.42, y: h * 0.37))
            p.addCurve(
                to: CGPoint(x: w * 0.50, y: h * 0.29),
                control1: CGPoint(x: w * 0.42, y: h * 0.32),
                control2: CGPoint(x: w * 0.46, y: h * 0.29)
            )
            p.addCurve(
                to: CGPoint(x: w * 0.58, y: h * 0.37),
                control1: CGPoint(x: w * 0.55, y: h * 0.29),
                control2: CGPoint(x: w * 0.58, y: h * 0.33)
            )
            p.addCurve(
                to: CGPoint(x: w * 0.50, y: h * 0.45),
                control1: CGPoint(x: w * 0.58, y: h * 0.42),
                control2: CGPoint(x: w * 0.54, y: h * 0.45)
            )
            p.addCurve(
                to: CGPoint(x: w * 0.42, y: h * 0.37),
                control1: CGPoint(x: w * 0.45, y: h * 0.45),
                control2: CGPoint(x: w * 0.42, y: h * 0.41)
            )
            // 五片自然花瓣（顶、右上、右下、左下、左上）
            // 1. 顶瓣
            p.move(to: CGPoint(x: w * 0.45, y: h * 0.30))
            p.addCurve(
                to: CGPoint(x: w * 0.55, y: h * 0.30),
                control1: CGPoint(x: w * 0.39, y: h * 0.12),
                control2: CGPoint(x: w * 0.61, y: h * 0.12)
            )
            // 2. 右上瓣
            p.move(to: CGPoint(x: w * 0.56, y: h * 0.32))
            p.addCurve(
                to: CGPoint(x: w * 0.58, y: h * 0.40),
                control1: CGPoint(x: w * 0.74, y: h * 0.23),
                control2: CGPoint(x: w * 0.77, y: h * 0.42)
            )
            // 3. 右下瓣
            p.move(to: CGPoint(x: w * 0.57, y: h * 0.41))
            p.addCurve(
                to: CGPoint(x: w * 0.50, y: h * 0.46),
                control1: CGPoint(x: w * 0.71, y: h * 0.52),
                control2: CGPoint(x: w * 0.58, y: h * 0.61)
            )
            // 4. 左下瓣
            p.move(to: CGPoint(x: w * 0.48, y: h * 0.46))
            p.addCurve(
                to: CGPoint(x: w * 0.42, y: h * 0.41),
                control1: CGPoint(x: w * 0.40, y: h * 0.60),
                control2: CGPoint(x: w * 0.27, y: h * 0.51)
            )
            // 5. 左上瓣
            p.move(to: CGPoint(x: w * 0.42, y: h * 0.39))
            p.addCurve(
                to: CGPoint(x: w * 0.44, y: h * 0.31),
                control1: CGPoint(x: w * 0.23, y: h * 0.39),
                control2: CGPoint(x: w * 0.26, y: h * 0.21)
            )
        }

        return p
    }
}

