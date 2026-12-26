//
//  Theme.swift
//
//  设计 token（与 app/DESIGN.md 第 2.2 节一一对应）。
//  颜色值都写死在这里，不用系统默认色，避免不同 iOS 版本看起来不一样。
//

import SwiftUI

public enum Palette {

    // 纸面与墨色
    /// 米纸（浅色背景）
    public static let paper = Color(hex: 0xF7F2E7)
    /// 炭灰（深色背景）
    public static let cave = Color(hex: 0x1C1A17)
    /// 暖墨（浅色正文）
    public static let ink = Color(hex: 0x2F2B26)
    /// 米白（深色正文）
    public static let chalk = Color(hex: 0xEDE7DA)

    // 强调
    /// 石头皮灰（次要文字、线条）
    public static let stone = Color(hex: 0x8E9299)
    /// 朱砂印（只用于极少位置：印章、主按钮）
    public static let seal = Color(hex: 0xC9522C)

    // 语义
    /// 卡片底色（比纸面略亮/略暗一档）
    public static let cardPaper = Color(hex: 0xFFFDF8)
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
    public static let chipRadius: CGFloat = 1000
    public static let pagePadding: CGFloat = 24
    public static let cardPadding: CGFloat = 24
    public static let sectionGap: CGFloat = 32
    public static let itemGap: CGFloat = 12
}

/// 字体：用系统自带的数列字体，中文下按字号 + 字重取（不引入第三方字体，离线可用）。
public enum TypeStyle {
    /// 今日这句（大字）。
    public static let statement = Font.system(size: 32, weight: .medium, design: .serif)
    /// 今日这句（小屏/长句时使用）。
    public static let statementCompact = Font.system(size: 26, weight: .medium, design: .serif)
    /// 页面标题。
    public static let title = Font.system(size: 22, weight: .semibold)
    /// 小节标题。
    public static let sectionTitle = Font.system(size: 17, weight: .semibold)
    /// 正文。
    public static let body = Font.system(size: 17, weight: .regular)
    /// 次要说明。
    public static let footnote = Font.system(size: 13, weight: .regular)
    /// 印章/标签。
    public static let label = Font.system(size: 12, weight: .medium)
}
