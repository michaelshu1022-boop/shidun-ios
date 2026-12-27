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
            p.move(to: CGPoint(x: w * 0.20, y: h * 0.80))
            p.addLine(to: CGPoint(x: w * 0.28, y: h * 0.56))
            p.addLine(to: CGPoint(x: w * 0.70, y: h * 0.16))
            p.addLine(to: CGPoint(x: w * 0.84, y: h * 0.30))
            p.addLine(to: CGPoint(x: w * 0.42, y: h * 0.72))
            p.addLine(to: CGPoint(x: w * 0.20, y: h * 0.80))
            if kind == .pen {
                p.move(to: CGPoint(x: w * 0.58, y: h * 0.28))
                p.addLine(to: CGPoint(x: w * 0.72, y: h * 0.42))
            }

        case .marker:
            p.move(to: CGPoint(x: w * 0.18, y: h * 0.78))
            p.addLine(to: CGPoint(x: w * 0.38, y: h * 0.74))
            p.addLine(to: CGPoint(x: w * 0.82, y: h * 0.30))
            p.addLine(to: CGPoint(x: w * 0.68, y: h * 0.16))
            p.addLine(to: CGPoint(x: w * 0.24, y: h * 0.60))
            p.addLine(to: CGPoint(x: w * 0.18, y: h * 0.78))
            p.move(to: CGPoint(x: w * 0.18, y: h * 0.86))
            p.addLine(to: CGPoint(x: w * 0.64, y: h * 0.85))

        case .eraser:
            p.move(to: CGPoint(x: w * 0.26, y: h * 0.76))
            p.addLine(to: CGPoint(x: w * 0.16, y: h * 0.62))
            p.addLine(to: CGPoint(x: w * 0.56, y: h * 0.22))
            p.addLine(to: CGPoint(x: w * 0.82, y: h * 0.46))
            p.addLine(to: CGPoint(x: w * 0.52, y: h * 0.76))
            p.addLine(to: CGPoint(x: w * 0.26, y: h * 0.76))
            p.move(to: CGPoint(x: w * 0.38, y: h * 0.40))
            p.addLine(to: CGPoint(x: w * 0.62, y: h * 0.64))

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
            p.move(to: CGPoint(x: w * 0.34, y: h * 0.26))
            p.addLine(to: CGPoint(x: w * 0.18, y: h * 0.42))
            p.addLine(to: CGPoint(x: w * 0.35, y: h * 0.57))
            p.move(to: CGPoint(x: w * 0.20, y: h * 0.42))
            p.addCurve(
                to: CGPoint(x: w * 0.76, y: h * 0.74),
                control1: CGPoint(x: w * 0.62, y: h * 0.40),
                control2: CGPoint(x: w * 0.84, y: h * 0.54)
            )

        case .redo:
            p.move(to: CGPoint(x: w * 0.66, y: h * 0.26))
            p.addLine(to: CGPoint(x: w * 0.82, y: h * 0.42))
            p.addLine(to: CGPoint(x: w * 0.65, y: h * 0.57))
            p.move(to: CGPoint(x: w * 0.80, y: h * 0.42))
            p.addCurve(
                to: CGPoint(x: w * 0.24, y: h * 0.74),
                control1: CGPoint(x: w * 0.38, y: h * 0.40),
                control2: CGPoint(x: w * 0.16, y: h * 0.54)
            )

        case .trash:
            p.move(to: CGPoint(x: w * 0.18, y: h * 0.30))
            p.addLine(to: CGPoint(x: w * 0.82, y: h * 0.29))
            p.move(to: CGPoint(x: w * 0.38, y: h * 0.29))
            p.addLine(to: CGPoint(x: w * 0.40, y: h * 0.18))
            p.addLine(to: CGPoint(x: w * 0.60, y: h * 0.18))
            p.addLine(to: CGPoint(x: w * 0.62, y: h * 0.29))
            p.move(to: CGPoint(x: w * 0.26, y: h * 0.31))
            p.addLine(to: CGPoint(x: w * 0.30, y: h * 0.83))
            p.addLine(to: CGPoint(x: w * 0.70, y: h * 0.82))
            p.addLine(to: CGPoint(x: w * 0.74, y: h * 0.30))
            p.move(to: CGPoint(x: w * 0.44, y: h * 0.44))
            p.addLine(to: CGPoint(x: w * 0.45, y: h * 0.68))
            p.move(to: CGPoint(x: w * 0.57, y: h * 0.44))
            p.addLine(to: CGPoint(x: w * 0.56, y: h * 0.68))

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
            p.addEllipse(in: CGRect(x: w * 0.18, y: h * 0.18, width: w * 0.46, height: h * 0.46))
            p.move(to: CGPoint(x: w * 0.58, y: h * 0.58))
            p.addLine(to: CGPoint(x: w * 0.84, y: h * 0.83))

        case .close:
            p.move(to: CGPoint(x: w * 0.24, y: h * 0.24))
            p.addLine(to: CGPoint(x: w * 0.76, y: h * 0.76))
            p.move(to: CGPoint(x: w * 0.76, y: h * 0.25))
            p.addLine(to: CGPoint(x: w * 0.24, y: h * 0.75))

        case .check:
            p.move(to: CGPoint(x: w * 0.20, y: h * 0.54))
            p.addLine(to: CGPoint(x: w * 0.42, y: h * 0.76))
            p.addLine(to: CGPoint(x: w * 0.82, y: h * 0.26))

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
            // 手绘相片外框 + 远山轮廓 + 小太阳
            p.move(to: CGPoint(x: w * 0.14, y: h * 0.22))
            p.addQuadCurve(to: CGPoint(x: w * 0.86, y: h * 0.21), control: CGPoint(x: w * 0.50, y: h * 0.19))
            p.addQuadCurve(to: CGPoint(x: w * 0.85, y: h * 0.80), control: CGPoint(x: w * 0.88, y: h * 0.50))
            p.addQuadCurve(to: CGPoint(x: w * 0.15, y: h * 0.79), control: CGPoint(x: w * 0.50, y: h * 0.82))
            p.addQuadCurve(to: CGPoint(x: w * 0.14, y: h * 0.22), control: CGPoint(x: w * 0.12, y: h * 0.50))
            // 远山
            p.move(to: CGPoint(x: w * 0.20, y: h * 0.69))
            p.addLine(to: CGPoint(x: w * 0.41, y: h * 0.45))
            p.addLine(to: CGPoint(x: w * 0.56, y: h * 0.60))
            p.addLine(to: CGPoint(x: w * 0.67, y: h * 0.49))
            p.addLine(to: CGPoint(x: w * 0.80, y: h * 0.68))
            // 右上角小太阳圆点
            p.addEllipse(in: CGRect(x: w * 0.62, y: h * 0.30, width: w * 0.12, height: h * 0.12))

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
