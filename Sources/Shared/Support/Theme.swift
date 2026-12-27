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

    // Grug 经典纯色纸面（对齐官方实机截图色值，一纸一墨，全部校验 WCAG AA ≥ 4.5:1）
    /// 松林（深松绿纸 + 浅鹅黄墨）
    public static let forestPaper = Color(hex: 0x034232)
    public static let forestCard = Color(hex: 0x07523F)
    public static let forestInk = Color(hex: 0xE6E2B3)
    public static let forestSoft = Color(hex: 0xBCC5A6)
    public static let forestSeal = Color(hex: 0xF5B971)

    /// 晴空（晴空蓝纸 + 深松绿墨）
    public static let skyPaper = Color(hex: 0x76C5FF)
    public static let skyCard = Color(hex: 0x8CD0FF)
    public static let skyInk = Color(hex: 0x0A4035)
    public static let skySoft = Color(hex: 0x165246)
    public static let skySeal = Color(hex: 0x8C2512)

    /// 薄荷（淡薄荷绿纸 + 暗酒红墨，还原 Grug 官方撞色）
    public static let mintPaper = Color(hex: 0xC7F9E4)
    public static let mintCard = Color(hex: 0xD6FBEB)
    public static let mintInk = Color(hex: 0x7D1E16)
    public static let mintSoft = Color(hex: 0x6E312B)
    public static let mintSeal = Color(hex: 0x9E261B)

    /// 夜海（深靛黑纸 + 暖橙墨，还原 Grug 招牌橙黑夜色）
    public static let duskPaper = Color(hex: 0x0B0B1A)
    public static let duskCard = Color(hex: 0x14142B)
    public static let duskInk = Color(hex: 0xF28C38)
    public static let duskSoft = Color(hex: 0xCCA07A)
    public static let duskSeal = Color(hex: 0xFFB56B)

    /// 晨黄（亮黄纸面 + 森林绿墨，还原 Grug 招牌黄色大号涂鸦小组件）
    public static let sunlitPaper = Color(hex: 0xFFDF00)
    public static let sunlitCard = Color(hex: 0xFFE73B)
    public static let sunlitInk = Color(hex: 0x2B5B3B)
    public static let sunlitSoft = Color(hex: 0x3A6146)
    public static let sunlitSeal = Color(hex: 0x9C2D11)

    /// 暖陶（暖陶红纸 + 深赭墨，WCAG AA ≥ 4.5:1）
    public static let terracottaPaper = Color(hex: 0xD9855D)
    public static let terracottaCard = Color(hex: 0xE29671)
    public static let terracottaInk = Color(hex: 0x231610)
    public static let terracottaSoft = Color(hex: 0x42281C)
    public static let terracottaSeal = Color(hex: 0x5B1907)

    /// 薰衣草（薰衣草淡紫纸 + 深炭墨，复刻官方淡紫主屏，WCAG AA ≥ 4.5:1）
    public static let lavenderPaper = Color(hex: 0xC9B8EE)
    public static let lavenderCard = Color(hex: 0xD4C6F3)
    public static let lavenderInk = Color(hex: 0x181620)
    public static let lavenderSoft = Color(hex: 0x3D364D)
    public static let lavenderSeal = Color(hex: 0x6E2448)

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

/// 字体：全部路由至 `GrugFont` 手绘字体体系，离线可用、支持 Dynamic Type 与无障碍缩放。
/// 使用 computed `static var` 兼容 Xcode 15.4 严格并发检查（iOS 17 SDK 中 Font 尚未标记 Sendable）。
public enum TypeStyle {
    /// 欢迎页 / 封面超大标题。
    public static var hero: Font { GrugFont.hero }
    /// 今日这句（大字）。
    public static var statement: Font { GrugFont.statement }
    /// 今日这句（小屏/长句时使用）。
    public static var statementCompact: Font { GrugFont.statementCompact }
    /// 页面标题。
    public static var title: Font { GrugFont.title }
    /// 小节标题。
    public static var sectionTitle: Font { GrugFont.sectionTitle }
    /// 正文。
    public static var body: Font { GrugFont.body }
    /// 个人随感 / 轻量笔记。
    public static var note: Font { GrugFont.note }
    /// 次要说明。
    public static var footnote: Font { GrugFont.caption }
    /// 次要说明（与 `GrugFont.caption` 对齐）。
    public static var caption: Font { GrugFont.caption }
    /// 印章/标签。
    public static var label: Font { GrugFont.label }
    /// 极小落款/角标。
    public static var micro: Font { GrugFont.micro }
}

// MARK: - 外观（支持全 10 套 Grug 一纸一墨配色）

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
            inkHex = 0xE6E2B3
        case .sky:
            background = Palette.skyPaper
            card = Palette.skyCard
            ink = Palette.skyInk
            soft = Palette.skySoft
            seal = Palette.skySeal
            isDark = false
            inkHex = 0x0A4035
        case .mint:
            background = Palette.mintPaper
            card = Palette.mintCard
            ink = Palette.mintInk
            soft = Palette.mintSoft
            seal = Palette.mintSeal
            isDark = false
            inkHex = 0x7D1E16
        case .dusk:
            background = Palette.duskPaper
            card = Palette.duskCard
            ink = Palette.duskInk
            soft = Palette.duskSoft
            seal = Palette.duskSeal
            isDark = true
            inkHex = 0xF28C38
        case .sunlit:
            background = Palette.sunlitPaper
            card = Palette.sunlitCard
            ink = Palette.sunlitInk
            soft = Palette.sunlitSoft
            seal = Palette.sunlitSeal
            isDark = false
            inkHex = 0x2B5B3B
        case .terracotta:
            background = Palette.terracottaPaper
            card = Palette.terracottaCard
            ink = Palette.terracottaInk
            soft = Palette.terracottaSoft
            seal = Palette.terracottaSeal
            isDark = false
            inkHex = 0x231610
        case .lavender:
            background = Palette.lavenderPaper
            card = Palette.lavenderCard
            ink = Palette.lavenderInk
            soft = Palette.lavenderSoft
            seal = Palette.lavenderSeal
            isDark = false
            inkHex = 0x181620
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

public extension PaperSurface {
    /// 色点预览：纸面底色。
    var swatchPaperColor: Color { Color(hex: swatchPaperHex) }
    /// 色点预览：主墨色。
    var swatchInkColor: Color { Color(hex: swatchInkHex) }
    /// 色点预览：印章色。
    var swatchSealColor: Color { Color(hex: swatchSealHex) }
}

public extension View {
    /// 用 `@Environment(\.colorScheme)` 取一份配色方案。
    func surfacePalette(_ colorScheme: ColorScheme, surface: PaperSurface = .system) -> SurfacePalette {
        SurfacePalette(surface: surface, colorScheme: colorScheme)
    }
}

// MARK: - Grug 手绘层（只用 SwiftUI，不引入 PencilKit / SwiftData）

/// 一笔手画的框：四条边带着柔和的手绘微颤，转角微微圆润、起落笔自然松弛。
public struct SketchFrame: Shape, Sendable {

    /// 抖动的强弱，传 0 就回到柔和圆角框。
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
        let amp = min(abs(wobble), min(w, h) * 0.075)
        let corner = min(min(w, h) * 0.11, 10)

        func tremor(_ t: CGFloat, _ phase: CGFloat) -> CGFloat {
            guard amp > 0 else { return 0 }
            let primary = sin(t * 1.15 + phase + s) * 0.58
            let secondary = sin(t * 2.45 + phase * 1.63 + s * 1.37) * 0.28
            let fine = cos(t * 4.1 + phase * 0.8 + s * 2.1) * 0.14
            return amp * (primary + secondary + fine)
        }

        let start = CGPoint(x: rect.minX + corner + tremor(0.1, 0.2), y: rect.minY + tremor(0.1, 1.3))
        path.move(to: start)

        // 顶边（柔和两段微颤）
        let topMid = CGPoint(x: rect.midX + tremor(0.5, 0.7) * 0.4, y: rect.minY + tremor(0.9, 0.4))
        let topRightIn = CGPoint(x: rect.maxX - corner + tremor(1.3, 1.9), y: rect.minY + tremor(1.4, 0.8))
        path.addQuadCurve(
            to: topMid,
            control: CGPoint(x: rect.minX + w * 0.27, y: rect.minY + tremor(0.4, 2.2))
        )
        path.addQuadCurve(
            to: topRightIn,
            control: CGPoint(x: rect.minX + w * 0.74, y: rect.minY + tremor(1.1, 2.9))
        )

        // 右上柔和手绘转角 + 右边
        let rightTopOut = CGPoint(x: rect.maxX + tremor(1.7, 3.1), y: rect.minY + corner + tremor(1.8, 1.2))
        path.addQuadCurve(
            to: rightTopOut,
            control: CGPoint(x: rect.maxX + tremor(1.5, 0.3) * 0.4, y: rect.minY + tremor(1.6, 2.4) * 0.4)
        )
        let rightMid = CGPoint(x: rect.maxX + tremor(2.2, 4.0), y: rect.midY + tremor(2.1, 1.5) * 0.4)
        let rightBottomIn = CGPoint(x: rect.maxX + tremor(2.7, 0.9), y: rect.maxY - corner + tremor(2.6, 2.0))
        path.addQuadCurve(
            to: rightMid,
            control: CGPoint(x: rect.maxX + tremor(1.9, 4.4), y: rect.minY + h * 0.28)
        )
        path.addQuadCurve(
            to: rightBottomIn,
            control: CGPoint(x: rect.maxX + tremor(2.5, 1.1), y: rect.minY + h * 0.74)
        )

        // 右下柔和转角 + 底边
        let bottomRightOut = CGPoint(x: rect.maxX - corner + tremor(3.0, 2.5), y: rect.maxY + tremor(3.1, 1.7))
        path.addQuadCurve(
            to: bottomRightOut,
            control: CGPoint(x: rect.maxX + tremor(2.8, 3.4) * 0.4, y: rect.maxY + tremor(2.9, 0.6) * 0.4)
        )
        let bottomMid = CGPoint(x: rect.midX + tremor(3.4, 0.5) * 0.4, y: rect.maxY + tremor(3.6, 2.8))
        let bottomLeftIn = CGPoint(x: rect.minX + corner + tremor(4.0, 1.4), y: rect.maxY + tremor(4.1, 3.3))
        path.addQuadCurve(
            to: bottomMid,
            control: CGPoint(x: rect.minX + w * 0.73, y: rect.maxY + tremor(3.3, 1.2))
        )
        path.addQuadCurve(
            to: bottomLeftIn,
            control: CGPoint(x: rect.minX + w * 0.26, y: rect.maxY + tremor(3.9, 2.3))
        )

        // 左下柔和转角 + 左边
        let leftBottomOut = CGPoint(x: rect.minX + tremor(4.4, 0.7), y: rect.maxY - corner + tremor(4.5, 2.9))
        path.addQuadCurve(
            to: leftBottomOut,
            control: CGPoint(x: rect.minX + tremor(4.2, 1.8) * 0.4, y: rect.maxY + tremor(4.3, 3.7) * 0.4)
        )
        let leftMid = CGPoint(x: rect.minX + tremor(4.9, 1.6), y: rect.midY + tremor(4.8, 0.9) * 0.4)
        let leftTopIn = CGPoint(x: rect.minX + tremor(5.3, 3.5), y: rect.minY + corner + tremor(5.4, 1.1))
        path.addQuadCurve(
            to: leftMid,
            control: CGPoint(x: rect.minX + tremor(4.6, 0.5), y: rect.minY + h * 0.72)
        )
        path.addQuadCurve(
            to: leftTopIn,
            control: CGPoint(x: rect.minX + tremor(5.1, 3.8), y: rect.minY + h * 0.27)
        )

        // 左上自然收笔（轻微错开一点点，留出手绘收尾韵味）
        let end = CGPoint(
            x: start.x + (amp > 0 ? min(1.0, amp * 0.42) : 0),
            y: start.y + (amp > 0 ? min(0.8, amp * 0.32) : 0)
        )
        path.addQuadCurve(
            to: end,
            control: CGPoint(x: rect.minX + tremor(5.6, 2.1) * 0.4, y: rect.minY + tremor(5.7, 0.9) * 0.4)
        )
        return path
    }
}

/// 一条手画的下划线：柔和微弧、两段自然微颤，像用炭笔随手划过纸面。
public struct SketchUnderline: Shape, Sendable {
    public let seed: CGFloat
    public init(seed: CGFloat = 0) { self.seed = seed }

    public func path(in rect: CGRect) -> Path {
        var path = Path()
        guard rect.width > 2 else { return path }
        let y = rect.midY
        let h = max(rect.height, 2)
        let lift = sin(seed * 1.17) * h * 0.16
        let dip = cos(seed * 0.83) * h * 0.14
        let midY = y + sin(seed * 1.9 + 0.6) * h * 0.08

        path.move(to: CGPoint(x: rect.minX, y: y + h * 0.12 + lift * 0.35))
        path.addQuadCurve(
            to: CGPoint(x: rect.minX + rect.width * 0.52, y: midY),
            control: CGPoint(x: rect.minX + rect.width * 0.26, y: y - h * 0.28 + lift)
        )
        path.addQuadCurve(
            to: CGPoint(x: rect.maxX, y: y - h * 0.08 + dip * 0.35),
            control: CGPoint(x: rect.minX + rect.width * 0.78, y: y + h * 0.24 + dip)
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

/// 竖长不规则波浪/毛边手绘胶囊框（复刻 Grug 底部日历栏当前选中日的分享大框）：
/// 左右边缘有机的波浪起伏、上下柔和手绘摇曳，支持直接 `.stroke` 与 `.fill`。
public struct SketchWavyCapsule: Shape, Sendable {
    /// 左右波浪与边缘手绘振幅。
    public let amplitude: CGFloat
    /// 单侧波浪起伏数量（建议 4...7）。
    public let waveCount: Int
    /// 固定种子，保证每帧稳定不闪烁。
    public let seed: CGFloat

    public init(amplitude: CGFloat = 2.6, waveCount: Int = 5, seed: CGFloat = 0) {
        self.amplitude = amplitude
        self.waveCount = max(2, waveCount)
        self.seed = seed
    }

    public func path(in rect: CGRect) -> Path {
        var path = Path()
        guard rect.width > 8, rect.height > 8 else { return path }

        let amp = min(abs(amplitude), min(rect.width, rect.height) * 0.12)
        let insetRect = rect.insetBy(dx: amp + 0.8, dy: amp * 0.7 + 0.8)
        guard insetRect.width > 2, insetRect.height > 2 else { return path }

        let w = insetRect.width
        let h = insetRect.height
        let rx = min(w * 0.36, h * 0.24)
        let ry = min(h * 0.22, w * 0.36)
        let s = seed

        var points: [CGPoint] = []
        points.reserveCapacity(waveCount * 4 + 14)

        // 顶边（柔和手绘拱弧 + 轻微摇曳）
        let topSteps = 5
        for i in 0...topSteps {
            let t = CGFloat(i) / CGFloat(topSteps)
            let x = insetRect.minX + rx + (w - rx * 2) * t
            let arch = -sin(t * .pi) * ry * 0.28
            let sway = amp * 0.42 * sin(t * 5.2 + s + 0.4)
            points.append(CGPoint(x: x, y: insetRect.minY + arch + sway))
        }

        // 右上柔和弯角
        points.append(CGPoint(
            x: insetRect.maxX - rx * 0.22 + amp * 0.25 * cos(s + 1.1),
            y: insetRect.minY + ry * 0.34
        ))

        // 右侧有机波浪毛边（每半波一个顶点，由中点平滑曲线串联出柔和波浪）
        let rightSamples = waveCount * 2
        let sideTop = insetRect.minY + ry * 0.85
        let sideBottom = insetRect.maxY - ry * 0.85
        for i in 0...rightSamples {
            let t = CGFloat(i) / CGFloat(rightSamples)
            let y = sideTop + (sideBottom - sideTop) * t
            let sign: CGFloat = (i % 2 == 0) ? 1.0 : -0.78
            let organic = 0.72 + 0.34 * sin(CGFloat(i) * 1.67 + s * 1.13)
            let xOffset = sign * amp * organic
            let yJitter = (sideBottom - sideTop) / CGFloat(rightSamples) * 0.08 * cos(CGFloat(i) * 2.1 + s)
            points.append(CGPoint(x: insetRect.maxX + xOffset, y: y + yJitter))
        }

        // 右下柔和弯角
        points.append(CGPoint(
            x: insetRect.maxX - rx * 0.22 + amp * 0.25 * sin(s + 2.3),
            y: insetRect.maxY - ry * 0.34
        ))

        // 底边（柔和手绘摇曳）
        for i in 0...topSteps {
            let t = CGFloat(i) / CGFloat(topSteps)
            let x = insetRect.maxX - rx - (w - rx * 2) * t
            let arch = sin(t * .pi) * ry * 0.28
            let sway = amp * 0.42 * cos(t * 4.9 + s * 1.2 + 0.9)
            points.append(CGPoint(x: x, y: insetRect.maxY + arch + sway))
        }

        // 左下柔和弯角
        points.append(CGPoint(
            x: insetRect.minX + rx * 0.22 - amp * 0.25 * cos(s + 3.1),
            y: insetRect.maxY - ry * 0.34
        ))

        // 左侧有机波浪毛边（与右侧相位错开，避免对称呆板）
        let leftSamples = waveCount * 2
        for i in 0...leftSamples {
            let t = CGFloat(i) / CGFloat(leftSamples)
            let y = sideBottom - (sideBottom - sideTop) * t
            let sign: CGFloat = (i % 2 == 0) ? -1.0 : 0.76
            let organic = 0.70 + 0.36 * cos(CGFloat(i) * 1.83 + s * 1.41 + 1.2)
            let xOffset = sign * amp * organic
            let yJitter = (sideBottom - sideTop) / CGFloat(leftSamples) * 0.08 * sin(CGFloat(i) * 1.9 + s + 0.7)
            points.append(CGPoint(x: insetRect.minX + xOffset, y: y + yJitter))
        }

        // 左上柔和弯角
        points.append(CGPoint(
            x: insetRect.minX + rx * 0.22 - amp * 0.25 * sin(s + 4.0),
            y: insetRect.minY + ry * 0.34
        ))

        guard points.count >= 3 else { return path }

        // 用中点二次贝塞尔闭合，保证整圈 C1 平滑无尖角
        let firstMid = CGPoint(
            x: (points[points.count - 1].x + points[0].x) * 0.5,
            y: (points[points.count - 1].y + points[0].y) * 0.5
        )
        path.move(to: firstMid)
        for index in 0..<points.count {
            let current = points[index]
            let next = points[(index + 1) % points.count]
            let mid = CGPoint(x: (current.x + next.x) * 0.5, y: (current.y + next.y) * 0.5)
            path.addQuadCurve(to: mid, control: current)
        }
        path.closeSubpath()
        return path
    }
}

/// 斜线来回涂满的手绘黑圆点（复刻 Grug 顶栏右上角换纸色按钮）：
/// 搭配 `.stroke(color, style: StrokeStyle(lineWidth: ..., lineCap: .round, lineJoin: .round))` 呈现真实炭笔涂圆质感。
public struct SketchScribbledDot: Shape, Sendable {
    /// 内部斜向来回涂抹的笔画趟数。
    public let strokePasses: Int
    /// 固定种子，控制微颤与涂抹角度微偏。
    public let seed: CGFloat

    public init(strokePasses: Int = 7, seed: CGFloat = 0) {
        self.strokePasses = max(3, strokePasses)
        self.seed = seed
    }

    public func path(in rect: CGRect) -> Path {
        var path = Path()
        let side = min(rect.width, rect.height)
        guard side > 4 else { return path }

        let cx = rect.midX
        let cy = rect.midY
        let radius = side * 0.44
        let s = seed

        // 1. 略带手绘微颤的外圈圆轮廓（收笔微叠）
        let ringSegments = 12
        var ringPoints: [CGPoint] = []
        ringPoints.reserveCapacity(ringSegments + 2)
        for i in 0...ringSegments {
            let theta = CGFloat(i) / CGFloat(ringSegments) * .pi * 2.0 + 0.12
            let rJitter = 1.0 + 0.065 * sin(theta * 3.0 + s) + 0.035 * cos(theta * 5.0 + s * 1.7)
            let r = radius * rJitter
            ringPoints.append(CGPoint(x: cx + cos(theta) * r, y: cy + sin(theta) * r))
        }

        if let first = ringPoints.first {
            path.move(to: first)
            for i in 1..<ringPoints.count {
                let prev = ringPoints[i - 1]
                let cur = ringPoints[i]
                let mid = CGPoint(x: (prev.x + cur.x) * 0.5, y: (prev.y + cur.y) * 0.5)
                path.addQuadCurve(to: mid, control: prev)
            }
            if let last = ringPoints.last {
                path.addLine(to: last)
            }
        }

        // 2. 连续斜线来回涂满圆内（-42° 左右，不抬笔折返）
        let angle = -CGFloat.pi * 0.24 + sin(s) * 0.07
        let dirX = cos(angle)
        let dirY = sin(angle)
        let perpX = -dirY
        let perpY = dirX

        var scribbleStarted = false
        for i in 0..<strokePasses {
            let progress = strokePasses > 1 ? CGFloat(i) / CGFloat(strokePasses - 1) : 0.5
            let u = (progress * 2.0 - 1.0) * 0.80
            let chordHalf = sqrt(max(0.08, 1.0 - u * u)) * radius * (0.94 + 0.08 * sin(CGFloat(i) * 1.9 + s))
            let baseX = cx + perpX * (u * radius)
            let baseY = cy + perpY * (u * radius)

            let startSign: CGFloat = (i % 2 == 0) ? -1.0 : 1.0
            let endSign: CGFloat = -startSign

            let pStart = CGPoint(
                x: baseX + dirX * (chordHalf * startSign),
                y: baseY + dirY * (chordHalf * startSign)
            )
            let pEnd = CGPoint(
                x: baseX + dirX * (chordHalf * endSign),
                y: baseY + dirY * (chordHalf * endSign)
            )
            let bow = radius * 0.06 * sin(CGFloat(i) * 2.3 + s + 0.5)
            let control = CGPoint(
                x: baseX + perpX * bow,
                y: baseY + perpY * bow
            )

            if !scribbleStarted {
                path.move(to: pStart)
                scribbleStarted = true
            } else {
                path.addLine(to: pStart)
            }
            path.addQuadCurve(to: pEnd, control: control)
        }

        return path
    }
}

/// 手绘半透明和纸胶带不规则锯齿小纸条（用于堆叠拍立得照片顶部的贴纸感）：
/// 左右短边为撕裂锯齿，上下长边微微起伏，闭合路径支持 `.fill` 与 `.stroke`。
public struct SketchTape: Shape, Sendable {
    /// 短边撕裂锯齿数量。
    public let teethCount: Int
    /// 固定种子，让每条胶带撕痕各不相同。
    public let seed: CGFloat

    public init(teethCount: Int = 5, seed: CGFloat = 0) {
        self.teethCount = max(2, teethCount)
        self.seed = seed
    }

    public func path(in rect: CGRect) -> Path {
        var path = Path()
        guard rect.width > 6, rect.height > 4 else { return path }

        let w = rect.width
        let h = rect.height
        let s = seed
        let maxTooth = min(w * 0.085, max(2.2, h * 0.24))
        let edgeWave = min(h * 0.07, 1.4)

        let topLeft = CGPoint(x: rect.minX + maxTooth * 0.35, y: rect.minY + edgeWave * sin(s + 0.3))
        let topRight = CGPoint(x: rect.maxX - maxTooth * 0.35, y: rect.minY + edgeWave * cos(s + 1.1))
        let bottomRight = CGPoint(x: rect.maxX - maxTooth * 0.30, y: rect.maxY + edgeWave * sin(s + 2.1))
        let bottomLeft = CGPoint(x: rect.minX + maxTooth * 0.30, y: rect.maxY + edgeWave * cos(s + 2.9))

        // 上边（柔和微弧）
        path.move(to: topLeft)
        path.addQuadCurve(
            to: topRight,
            control: CGPoint(x: rect.midX, y: rect.minY - edgeWave * (0.6 + 0.5 * sin(s + 0.7)))
        )

        // 右短边不规则撕裂锯齿
        let rightSteps = teethCount * 2
        for i in 1..<rightSteps {
            let t = CGFloat(i) / CGFloat(rightSteps)
            let yBase = topRight.y + (bottomRight.y - topRight.y) * t
            let yJitter = (h / CGFloat(rightSteps)) * 0.18 * sin(CGFloat(i) * 2.1 + s)
            let isValley = (i % 2 == 1)
            let depth = maxTooth * (0.58 + 0.42 * abs(sin(CGFloat(i) * 1.73 + s * 1.2)))
            let x = isValley ? (rect.maxX - depth) : (rect.maxX - maxTooth * 0.12 * abs(cos(CGFloat(i) + s)))
            path.addLine(to: CGPoint(x: x, y: yBase + yJitter))
        }
        path.addLine(to: bottomRight)

        // 下边（柔和微弧）
        path.addQuadCurve(
            to: bottomLeft,
            control: CGPoint(x: rect.midX, y: rect.maxY + edgeWave * (0.6 + 0.5 * cos(s + 1.9)))
        )

        // 左短边不规则撕裂锯齿（自下而上）
        let leftSteps = teethCount * 2
        for i in 1..<leftSteps {
            let t = CGFloat(i) / CGFloat(leftSteps)
            let yBase = bottomLeft.y - (bottomLeft.y - topLeft.y) * t
            let yJitter = (h / CGFloat(leftSteps)) * 0.18 * cos(CGFloat(i) * 1.9 + s + 0.8)
            let isValley = (i % 2 == 1)
            let depth = maxTooth * (0.56 + 0.44 * abs(cos(CGFloat(i) * 1.61 + s * 1.35)))
            let x = isValley ? (rect.minX + depth) : (rect.minX + maxTooth * 0.12 * abs(sin(CGFloat(i) + s)))
            path.addLine(to: CGPoint(x: x, y: yBase + yJitter))
        }

        path.closeSubpath()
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

/// 手绘微颤圆：替代呆板几何 Circle，用于纸色色点、墨点与手绘小徽标。
public struct SketchCircle: Shape, Sendable {
    public let wobble: CGFloat
    public let seed: CGFloat

    public init(wobble: CGFloat = 1.4, seed: CGFloat = 0) {
        self.wobble = wobble
        self.seed = seed
    }

    public func path(in rect: CGRect) -> Path {
        var path = Path()
        let side = min(rect.width, rect.height)
        guard side > 2 else { return path }
        let cx = rect.midX
        let cy = rect.midY
        let baseR = side * 0.5
        let amp = min(wobble, side * 0.11)
        let count = 12
        var pts: [CGPoint] = []
        pts.reserveCapacity(count)
        for i in 0..<count {
            let theta = (CGFloat(i) / CGFloat(count)) * .pi * 2
            let wave = sin(theta * 2 + seed * 1.37) * 0.52 + cos(theta * 3 - seed * 2.11) * 0.48
            let r = baseR + wave * amp
            pts.append(CGPoint(x: cx + cos(theta) * r, y: cy + sin(theta) * r))
        }
        let firstMid = CGPoint(
            x: (pts[count - 1].x + pts[0].x) * 0.5,
            y: (pts[count - 1].y + pts[0].y) * 0.5
        )
        path.move(to: firstMid)
        for i in 0..<count {
            let next = pts[(i + 1) % count]
            let mid = CGPoint(x: (pts[i].x + next.x) * 0.5, y: (pts[i].y + next.y) * 0.5)
            path.addQuadCurve(to: mid, control: pts[i])
        }
        path.closeSubpath()
        return path
    }
}

/// 纸面的细颗粒：几粒几乎看不见的小点，给纸面一点「摸得到」的温度。
/// 合并为单次 `Path` 填充并实现 `Equatable`，避免弹簧动画与滚动时重复触发多段 Canvas 绘制。
public struct PaperGrain: View, Equatable {
    public var color: Color
    public var density: Int

    public init(color: Color, density: Int = 34) {
        self.color = color
        self.density = density
    }

    public var body: some View {
        Canvas { context, size in
            guard size.width > 0, size.height > 0, density > 0 else { return }
            var dots = Path()
            for index in 0..<density {
                let fx = CGFloat((index &* 37) % 97) / 97.0
                let fy = CGFloat((index &* 59) % 89) / 89.0
                let jitterX = CGFloat((index &* 13) % 7) * 1.1
                let jitterY = CGFloat((index &* 17) % 5) * 1.0
                let x = fx * size.width + jitterX
                let y = fy * size.height + jitterY
                guard x < size.width, y < size.height else { continue }
                let r = CGFloat(0.6 + CGFloat(index % 3) * 0.4)
                dots.addEllipse(in: CGRect(x: x, y: y, width: r * 2, height: r * 2))
            }
            context.fill(dots, with: .color(color))
        }
        .allowsHitTesting(false)
    }
}

/// 整页用的纸底：支持全部 10 套 Grug 一纸一墨配色 + 细颗粒。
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
                .equatable()
        }
        .ignoresSafeArea()
    }
}
