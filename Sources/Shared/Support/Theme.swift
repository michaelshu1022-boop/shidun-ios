//
//  Theme.swift
//
//  设计 token + Grug「一纸一墨」多色纸面体系 + 全手绘基础图形层。
//  只依赖 SwiftUI，不引入 PencilKit / SwiftData / UIKit，供主 App 与小组件共用。
//

import SwiftUI

public enum Palette {

    // 纸面与墨色（暖白纸 / 暗洞）
    /// 暖白纸（浅色背景）——Grug 式大留白
    public static let paper = Color(hex: 0xFAF7F0)
    /// 炭灰（深色背景）
    public static let cave = Color(hex: 0x181715)
    /// 暖墨（浅色正文）
    public static let ink = Color(hex: 0x24211D)
    /// 米白（深色正文）
    public static let chalk = Color(hex: 0xF0ECE2)

    // Grug 经典纯色纸面（一纸一墨，均校验 WCAG AA ≥ 4.5:1）
    /// 松林（深森林绿纸 + 暖米白墨）
    public static let forestPaper = Color(hex: 0x1E4633)
    public static let forestCard = Color(hex: 0x25523D)
    public static let forestInk = Color(hex: 0xF4EFE2)
    public static let forestSoft = Color(hex: 0xC6D9CC)
    public static let forestSeal = Color(hex: 0xF2B880)

    /// 晴空（天蓝纸 + 深海墨）
    public static let skyPaper = Color(hex: 0x89C2EB)
    public static let skyCard = Color(hex: 0x99CCF0)
    public static let skyInk = Color(hex: 0x142230)
    public static let skySoft = Color(hex: 0x243B52)
    public static let skySeal = Color(hex: 0x8F2D14)

    /// 薄荷（淡薄荷绿纸 + 深苔墨）
    public static let mintPaper = Color(hex: 0xD8EFE2)
    public static let mintCard = Color(hex: 0xE4F5EC)
    public static let mintInk = Color(hex: 0x1B3327)
    public static let mintSoft = Color(hex: 0x3A5B4B)
    public static let mintSeal = Color(hex: 0xA93B1A)

    /// 夜海（深海蓝纸 + 暖橙墨，致敬 Grug 招牌橙黑夜色）
    public static let duskPaper = Color(hex: 0x16213A)
    public static let duskCard = Color(hex: 0x1E2C4D)
    public static let duskInk = Color(hex: 0xF69D59)
    public static let duskSoft = Color(hex: 0xD4A882)
    public static let duskSeal = Color(hex: 0xFFBC7D)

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
    public static let cardCave = Color(hex: 0x23211E)

    /// 次要文字（浅色）
    public static let inkSoft = Color(hex: 0x625B50)
    /// 次要文字（深色）
    public static let chalkSoft = Color(hex: 0xABA395)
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
    public static let pagePadding: CGFloat = 24
    public static let cardPadding: CGFloat = 24
    public static let sectionGap: CGFloat = 28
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
    public static var title: Font { .system(.title2, design: .serif, weight: .semibold) }
    /// 小节标题。
    public static var sectionTitle: Font { .system(.headline, design: .serif, weight: .semibold) }
    /// 正文。
    public static var body: Font { .system(.body) }
    /// 次要说明。
    public static var footnote: Font { .system(.footnote) }
    /// 印章/标签。
    public static var label: Font { .system(.caption, weight: .medium) }
}

// MARK: - 外观（支持全 7 套 Grug 一纸一墨配色）

/// 任意 PaperSurface + ColorScheme 解析出的一套完整纸面配色。
public struct SurfacePalette: Sendable {

    public let background: Color
    public let card: Color
    public let ink: Color
    public let soft: Color
    public let seal: Color
    public let isDark: Bool
    /// 主墨水的 24-bit 十六进制值（供 PencilKit 涂鸦与主纸面「一纸一墨」自动对齐）。
    public let inkHex: UInt32

    public init(colorScheme: ColorScheme) {
        self.init(surface: .system, colorScheme: colorScheme)
    }

    public init(surface: PaperSurface, colorScheme: ColorScheme) {
        switch surface {
        case .paper:
            background = Palette.paper
            card = Palette.cardPaper
            ink = Palette.ink
            soft = Palette.inkSoft
            seal = Palette.sealLight
            isDark = false
            inkHex = 0x24211D
        case .cave:
            background = Palette.cave
            card = Palette.cardCave
            ink = Palette.chalk
            soft = Palette.chalkSoft
            seal = Palette.sealDark
            isDark = true
            inkHex = 0xF0ECE2
        case .forest:
            background = Palette.forestPaper
            card = Palette.forestCard
            ink = Palette.forestInk
            soft = Palette.forestSoft
            seal = Palette.forestSeal
            isDark = true
            inkHex = 0xF4EFE2
        case .sky:
            background = Palette.skyPaper
            card = Palette.skyCard
            ink = Palette.skyInk
            soft = Palette.skySoft
            seal = Palette.skySeal
            isDark = false
            inkHex = 0x142230
        case .mint:
            background = Palette.mintPaper
            card = Palette.mintCard
            ink = Palette.mintInk
            soft = Palette.mintSoft
            seal = Palette.mintSeal
            isDark = false
            inkHex = 0x1B3327
        case .dusk:
            background = Palette.duskPaper
            card = Palette.duskCard
            ink = Palette.duskInk
            soft = Palette.duskSoft
            seal = Palette.duskSeal
            isDark = true
            inkHex = 0xF69D59
        case .system:
            if colorScheme == .dark {
                background = Palette.cave
                card = Palette.cardCave
                ink = Palette.chalk
                soft = Palette.chalkSoft
                seal = Palette.sealDark
                isDark = true
                inkHex = 0xF0ECE2
            } else {
                background = Palette.paper
                card = Palette.cardPaper
                ink = Palette.ink
                soft = Palette.inkSoft
                seal = Palette.sealLight
                isDark = false
                inkHex = 0x24211D
            }
        }
    }

    /// 卡片/区块外框线（很淡的一圈墨）。
    public var hairline: Color { ink.opacity(isDark ? 0.16 : 0.12) }

    /// 分类印记的底色。
    public var chipFill: Color { ink.opacity(isDark ? 0.12 : 0.08) }

    /// 纸面颗粒色。
    public var grain: Color { ink.opacity(isDark ? 0.06 : 0.045) }
}

public extension View {
    /// 用 `@Environment(\.colorScheme)` 取一份配色方案。
    func surfacePalette(_ colorScheme: ColorScheme, surface: PaperSurface = .system) -> SurfacePalette {
        SurfacePalette(surface: surface, colorScheme: colorScheme)
    }
}

// MARK: - Grug 手绘层（只用 SwiftUI，不引入 PencilKit / SwiftData）

/// 一笔手画的框：四条边都不是直线，顶点还错开一点点、首尾不严丝合缝。
public struct SketchFrame: Shape, Sendable {

    /// 抖动的强弱，传 0 就回到直线。
    public let wobble: CGFloat
    /// 固定种子：同一张卡片每帧都画成同一副样子，不闪。
    public let seed: CGFloat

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
        func j(_ t: CGFloat, _ phase: CGFloat) -> CGFloat {
            wobble * (sin(t * 0.9 + phase + s) * 0.6 + sin(t * 2.3 + phase * 1.7 + s * 1.3) * 0.4)
        }

        let topStart = CGPoint(x: rect.minX + j(0, 0), y: rect.minY + j(0, 1.1))
        path.move(to: topStart)
        path.addCurve(
            to: CGPoint(x: rect.maxX + j(0, 2.3), y: rect.minY + j(1, 0.4)),
            control1: CGPoint(x: rect.minX + w * 0.34, y: rect.minY + j(1.2, 0.2)),
            control2: CGPoint(x: rect.minX + w * 0.68, y: rect.minY + j(0.8, 2.9))
        )
        path.addCurve(
            to: CGPoint(x: rect.maxX + j(1.4, 3.1), y: rect.maxY + j(0.6, 1.7)),
            control1: CGPoint(x: rect.maxX + j(0.5, 4.2), y: rect.minY + h * 0.35),
            control2: CGPoint(x: rect.maxX + j(1.9, 0.9), y: rect.minY + h * 0.66)
        )
        path.addCurve(
            to: CGPoint(x: rect.minX + j(2.6, 0.3), y: rect.maxY + j(1.8, 3.3)),
            control1: CGPoint(x: rect.minX + w * 0.66, y: rect.maxY + j(0.7, 1.1)),
            control2: CGPoint(x: rect.minX + w * 0.32, y: rect.maxY + j(1.5, 2.2))
        )
        path.addCurve(
            to: CGPoint(x: rect.minX + j(0.3, 2.0) + 1.5, y: rect.minY + j(0, 1.1) + 1.5),
            control1: CGPoint(x: rect.minX + j(1.7, 0.5), y: rect.minY + h * 0.68),
            control2: CGPoint(x: rect.minX + j(0.2, 3.6), y: rect.minY + h * 0.34)
        )
        return path
    }
}

/// 一条手画的下划线：中间略轻、两头略重，像随手划的一道。
public struct SketchUnderline: Shape, Sendable {
    public let seed: CGFloat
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
public struct SketchLine: Shape, Sendable {
    public let seed: CGFloat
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

/// 纸面的细颗粒：几粒几乎看不见的小点，给纸面一点「摸得到」的温度。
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

/// 整页用的纸底：支持全部 7 套 Grug 一纸一墨配色 + 细颗粒。
public struct PaperBackground: View {
    public var surface: PaperSurface
    public var colorScheme: ColorScheme

    public init(colorScheme: ColorScheme, surface: PaperSurface = .system) {
        self.colorScheme = colorScheme
        self.surface = surface
    }

    public var body: some View {
        let palette = SurfacePalette(surface: surface, colorScheme: colorScheme)
        ZStack {
            palette.background
            PaperGrain(color: palette.grain, density: 46)
        }
        .ignoresSafeArea()
    }
}
