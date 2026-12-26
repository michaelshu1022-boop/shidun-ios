//
//  Theme.swift
//
//  设计 token（与 DESIGN.md 第 2.2 节一一对应）。
//  颜色值都写死在这里，不用系统默认色，避免不同 iOS 版本看起来不一样。
//

import SwiftUI

public enum Palette {

    // 纸面与墨色
    /// 暖白纸（浅色背景）——Grug 式的大留白，比米纸更干净一点
    public static let paper = Color(hex: 0xFAF7F0)
    /// 炭灰（深色背景）
    public static let cave = Color(hex: 0x1C1A17)
    /// 暖墨（浅色正文）
    public static let ink = Color(hex: 0x2F2B26)
    /// 米白（深色正文）
    public static let chalk = Color(hex: 0xEDE7DA)

    // 强调
    /// 石头皮灰（次要文字、线条）
    public static let stone = Color(hex: 0x8E9299)
    /// 朱砂印（图形/印章装饰色）
    public static let seal = Color(hex: 0xC9522C)
    /// 朱砂印文字色（浅色纸面，满足 WCAG AA ≥ 4.5:1 对比度）
    public static let sealLight = Color(hex: 0xB0411E)
    /// 朱砂印文字色（深色暗洞，满足 WCAG AA ≥ 4.5:1 对比度）
    public static let sealDark = Color(hex: 0xE6734D)

    // 语义
    /// 卡片底色（比纸面略亮/略暗一档）
    public static let cardPaper = Color(hex: 0xFFFDF9)
    public static let cardCave = Color(hex: 0x25221E)

    /// 次要文字（浅色）
    public static let inkSoft = Color(hex: 0x6B6459)
    /// 次要文字（深色）
    public static let chalkSoft = Color(hex: 0xA9A192)
}

public extension Color {
    /// 用 0xRRGGBB 构造颜色。
    init(hex: UInt32, opacity: Double = 1) {
        let r = Double((hex >> 16) & 0xFF) / 255.0
        let g = Double((hex >> 8) & 0xFF) / 255.0
        let b = Double(hex & 0xFF) / 255.0
        self.init(.sRGB, red: r, green: g, blue: b, opacity: opacity)
    }
}

/// 圆角、间距等尺寸。
public enum Metrics {
    public static let cardRadius: CGFloat = 24
    public static let pagePadding: CGFloat = 26
    public static let cardPadding: CGFloat = 26
    public static let sectionGap: CGFloat = 36
    public static let itemGap: CGFloat = 12
}

/// 字体：使用支持动态字体（Dynamic Type）的系统语义字阶，离线可用且满足无障碍大字号缩放。
/// 使用 computed `static var` 兼容 Xcode 15.4 严格并发检查（iOS 17 SDK 中 Font 尚未标记 Sendable）。
public enum TypeStyle {
    /// 今日这句（大字）。
    public static var statement: Font { .system(.title, design: .serif, weight: .medium) }
    /// 今日这句（小屏/长句时使用）。
    public static var statementCompact: Font { .system(.title2, design: .serif, weight: .medium) }
    /// 页面标题。
    public static var title: Font { .system(.title2, weight: .semibold) }
    /// 小节标题。
    public static var sectionTitle: Font { .system(.headline, weight: .semibold) }
    /// 正文。
    public static var body: Font { .system(.body) }
    /// 次要说明。
    public static var footnote: Font { .system(.footnote) }
    /// 印章/标签。
    public static var label: Font { .system(.caption, weight: .medium) }
}

// MARK: - 外观

/// 浅色/深色两套 token 的组合。颜色本身都来自 Palette，这里只是按外观挑。
public struct SurfacePalette: Sendable {

    public let background: Color
    public let card: Color
    public let ink: Color
    public let soft: Color
    public let seal: Color

    public init(colorScheme: ColorScheme) {
        switch colorScheme {
        case .dark:
            background = Palette.cave
            card = Palette.cardCave
            ink = Palette.chalk
            soft = Palette.chalkSoft
            seal = Palette.sealDark
        default:
            background = Palette.paper
            card = Palette.cardPaper
            ink = Palette.ink
            soft = Palette.inkSoft
            seal = Palette.sealLight
        }
    }

    /// 卡片外框线（很淡的一圈墨）。
    public var hairline: Color { ink.opacity(0.10) }

    /// 分类印记的底色。
    public var chipFill: Color { soft.opacity(0.14) }
}

public extension View {
    /// 用 `@Environment(\.colorScheme)` 取一份配色方案。
    func surfacePalette(_ colorScheme: ColorScheme) -> SurfacePalette {
        SurfacePalette(colorScheme: colorScheme)
    }
}

// MARK: - Grug 手绘层（只用 SwiftUI，不引入 PencilKit / SwiftData）

/// 一笔手画的框：四条边都不是直线，顶点还错开一点点、首尾不严丝合缝。
/// 用作卡片、输入框、按钮的描边，代替规规矩矩的 `strokeBorder`。
public struct SketchFrame: Shape {

    /// 抖动的强弱，传 0 就回到直线。
    public var wobble: CGFloat
    /// 固定种子：同一张卡片每帧都画成同一副样子，不闪。
    public var seed: CGFloat

    public init(wobble: CGFloat = 2.2, seed: CGFloat = 0) {
        self.wobble = wobble
        self.seed = seed
    }

    public func path(in rect: CGRect) -> Path {
        var path = Path()
        guard rect.width > 4, rect.height > 4 else { return path }
        let w = rect.width
        let h = rect.height
        let s = seed
        /// 用几个正弦拼出「像手抖、又不乱」的偏移。
        func j(_ t: CGFloat, _ phase: CGFloat) -> CGFloat {
            wobble * (sin(t * 0.9 + phase + s) * 0.6 + sin(t * 2.3 + phase * 1.7 + s * 1.3) * 0.4)
        }

        // 顶边：从左到右，中间上下偏一点
        let topStart = CGPoint(x: rect.minX + j(0, 0), y: rect.minY + j(0, 1.1))
        path.move(to: topStart)
        path.addCurve(
            to: CGPoint(x: rect.maxX + j(0, 2.3), y: rect.minY + j(1, 0.4)),
            control1: CGPoint(x: rect.minX + w * 0.34, y: rect.minY + j(1.2, 0.2)),
            control2: CGPoint(x: rect.minX + w * 0.68, y: rect.minY + j(0.8, 2.9))
        )
        // 右边：从上到下
        path.addCurve(
            to: CGPoint(x: rect.maxX + j(1.4, 3.1), y: rect.maxY + j(0.6, 1.7)),
            control1: CGPoint(x: rect.maxX + j(0.5, 4.2), y: rect.minY + h * 0.35),
            control2: CGPoint(x: rect.maxX + j(1.9, 0.9), y: rect.minY + h * 0.66)
        )
        // 底边：从右到左
        path.addCurve(
            to: CGPoint(x: rect.minX + j(2.6, 0.3), y: rect.maxY + j(1.8, 3.3)),
            control1: CGPoint(x: rect.minX + w * 0.66, y: rect.maxY + j(0.7, 1.1)),
            control2: CGPoint(x: rect.minX + w * 0.32, y: rect.maxY + j(1.5, 2.2))
        )
        // 左边：从下到上，收在起点旁边留个小口子
        path.addCurve(
            to: CGPoint(x: rect.minX + j(0.3, 2.0) + 1.5, y: rect.minY + j(0, 1.1) + 1.5),
            control1: CGPoint(x: rect.minX + j(1.7, 0.5), y: rect.minY + h * 0.68),
            control2: CGPoint(x: rect.minX + j(0.2, 3.6), y: rect.minY + h * 0.34)
        )
        return path
    }
}

/// 一条手画的下划线：中间略轻、两头略重，像随手划的一道。
public struct SketchUnderline: Shape {
    public var seed: CGFloat
    public init(seed: CGFloat = 0) { self.seed = seed }

    public func path(in rect: CGRect) -> Path {
        var path = Path()
        let y = rect.midY
        let h = rect.height
        path.move(to: CGPoint(x: rect.minX, y: y + h * 0.12))
        path.addCurve(
            to: CGPoint(x: rect.maxX, y: y - h * 0.10),
            control1: CGPoint(x: rect.minX + rect.width * 0.30, y: y - h * 0.55 + sin(seed) * h * 0.1),
            control2: CGPoint(x: rect.minX + rect.width * 0.70, y: y + h * 0.42 + cos(seed) * h * 0.1)
        )
        return path
    }
}

/// 一条手画的竖线（时间线用）：上下不直，微微晃。
public struct SketchLine: Shape {
    public var seed: CGFloat
    public init(seed: CGFloat = 0) { self.seed = seed }

    public func path(in rect: CGRect) -> Path {
        var path = Path()
        let x = rect.midX
        let w = max(rect.width, 2)
        path.move(to: CGPoint(x: x + sin(seed) * w * 0.3, y: rect.minY))
        path.addCurve(
            to: CGPoint(x: x + cos(seed * 1.3) * w * 0.3, y: rect.maxY),
            control1: CGPoint(x: x + w * 0.5 * sin(seed + 1.1), y: rect.minY + rect.height * 0.33),
            control2: CGPoint(x: x - w * 0.5 * cos(seed + 0.6), y: rect.minY + rect.height * 0.66)
        )
        return path
    }
}

/// 手描一圈边：把 `SketchFrame` 描出来，线宽可以自己调。
public struct SketchBorder: View {
    public var color: Color
    public var lineWidth: CGFloat
    public var wobble: CGFloat
    public var seed: CGFloat

    public init(color: Color, lineWidth: CGFloat = 1.6, wobble: CGFloat = 2.2, seed: CGFloat = 0) {
        self.color = color
        self.lineWidth = lineWidth
        self.wobble = wobble
        self.seed = seed
    }

    public var body: some View {
        SketchFrame(wobble: wobble, seed: seed)
            .stroke(color, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round, lineJoin: .round))
            .allowsHitTesting(false)
    }
}

/// 一张「手画边 + 纸块」的卡片底，省得每处都拼两遍。
public struct SketchCardBackground: View {
    public var fill: Color
    public var border: Color
    public var lineWidth: CGFloat
    public var seed: CGFloat

    public init(fill: Color, border: Color, lineWidth: CGFloat = 1.6, seed: CGFloat = 0) {
        self.fill = fill
        self.border = border
        self.lineWidth = lineWidth
        self.seed = seed
    }

    public var body: some View {
        ZStack {
            SketchFrame(wobble: 2.0, seed: seed).fill(fill)
            SketchBorder(color: border, lineWidth: lineWidth, wobble: 2.0, seed: seed)
        }
    }
}

/// 纸面的细颗粒：几粒几乎看不见的小点，给暖白纸一点「摸得到」的温度。
/// 用定长数组画，纯 `Canvas`，不读图、不发请求。
public struct PaperGrain: View {
    public var color: Color
    public var density: Int

    public init(color: Color, density: Int = 34) {
        self.color = color
        self.density = density
    }

    public var body: some View {
        Canvas { context, size in
            guard size.width > 0, size.height > 0, density > 0 else { return }
            for index in 0..<density {
                // 用下标拼出伪随机的位子（每粒点是确定性的）
                let fx = CGFloat((index &* 37) % 97) / 97.0
                let fy = CGFloat((index &* 59) % 89) / 89.0
                let jitterX = CGFloat((index &* 13) % 7) * 1.1
                let jitterY = CGFloat((index &* 17) % 5) * 1.0
                let x = fx * size.width + jitterX
                let y = fy * size.height + jitterY
                guard x < size.width, y < size.height else { continue }
                let r = CGFloat(0.6 + CGFloat(index % 3) * 0.4)
                context.fill(
                    Path(ellipseIn: CGRect(x: x, y: y, width: r * 2, height: r * 2)),
                    with: .color(color)
                )
            }
        }
        .allowsHitTesting(false)
    }
}

/// 整页用的「暖白纸」底：纸色 + 细颗粒。页面 ZStack 最底层铺它。
public struct PaperBackground: View {
    public var colorScheme: ColorScheme
    public init(colorScheme: ColorScheme) { self.colorScheme = colorScheme }

    public var body: some View {
        let palette = SurfacePalette(colorScheme: colorScheme)
        ZStack {
            palette.background
            PaperGrain(
                color: palette.ink.opacity(colorScheme == .dark ? 0.05 : 0.045),
                density: 46
            )
        }
        .ignoresSafeArea()
    }
}
