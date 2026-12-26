//
//  DoodleInk.swift
//
//  涂鸦用的「暖色墨水」：色板 + 笔具。
//  颜色都是低饱和的矿物/植物色，放在米纸与炭灰上都柔和，不会跳出画面的纸感。
//  每个颜色都给浅色/深色两套值，深色纸面上提亮一点，笔画才看得清。
//

import SwiftUI
import PencilKit

/// 一支笔。`PenTool` 管笔具种类，`DoodleInk` 管颜色，两者在工具栏上分开选。
public enum PenTool: String, CaseIterable, Identifiable, Sendable {
    case pen
    case pencil
    case marker
    case eraser

    public var id: String { rawValue }

    /// 工具栏与读屏用的中文名。
    public var title: String {
        switch self {
        case .pen: return "钢笔"
        case .pencil: return "铅笔"
        case .marker: return "马克笔"
        case .eraser: return "橡皮"
        }
    }

    public var hint: String {
        switch self {
        case .pen: return "钢笔：笔画清晰，适合写字"
        case .pencil: return "铅笔：轻一点，像草稿"
        case .marker: return "马克笔：半透明，适合画块面"
        case .eraser: return "橡皮：擦掉画错的地方"
        }
    }

    public var systemImage: String {
        switch self {
        case .pen: return "pencil.tip"
        case .pencil: return "pencil"
        case .marker: return "highlighter"
        case .eraser: return "eraser"
        }
    }

    /// iOS 16+ 的 `PKToolPicker` 里对应的工具（橡皮单独构造）。
    @available(iOS 16.0, *)
    public func makePKTool(color: UIColor, width: CGFloat) -> PKTool {
        switch self {
        case .pen:
            return PKInkingTool(.pen, color: color, width: width)
        case .pencil:
            return PKInkingTool(.pencil, color: color, width: width)
        case .marker:
            return PKInkingTool(.marker, color: color, width: width * 1.4)
        case .eraser:
            return PKEraserTool(.vector)
        }
    }
}

/// 暖色墨水色板。
public enum DoodleInk: String, CaseIterable, Identifiable, Sendable {
    case warmInk
    case cinnabar
    case stoneBlue
    case mossGreen
    case ochre
    case clayBrown
    case riceWhite

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .warmInk: return "暖墨"
        case .cinnabar: return "朱砂红"
        case .stoneBlue: return "石青"
        case .mossGreen: return "苔绿"
        case .ochre: return "赭石"
        case .clayBrown: return "陶土棕"
        case .riceWhite: return "米白"
        }
    }

    /// 浅色纸面上的颜色。
    private var lightHex: UInt32 {
        switch self {
        case .warmInk: return 0x2F2B26
        case .cinnabar: return 0xC9522C
        case .stoneBlue: return 0x4A6B78
        case .mossGreen: return 0x5C6E4A
        case .ochre: return 0xB07B3A
        case .clayBrown: return 0x8A5A3B
        case .riceWhite: return 0xEDE7DA
        }
    }

    /// 深色纸面上的颜色（提亮一档，米白改成暖灰墨）。
    private var darkHex: UInt32 {
        switch self {
        case .warmInk: return 0xE4DCCB
        case .cinnabar: return 0xE2704A
        case .stoneBlue: return 0x8AAEBE
        case .mossGreen: return 0x9DB184
        case .ochre: return 0xD9A75C
        case .clayBrown: return 0xC08A63
        case .riceWhite: return 0xF7F2E7
        }
    }

    public func color(for colorScheme: ColorScheme) -> Color {
        Color(hex: colorScheme == .dark ? darkHex : lightHex)
    }

    public func uiColor(for colorScheme: ColorScheme) -> UIColor {
        let hex = colorScheme == .dark ? darkHex : lightHex
        return UIColor(
            red: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: 1
        )
    }

    /// 深色纸面上「米白」那支其实也看得见，但要让色点在小圆里有边。
    public var needsStrokeOnLight: Bool { self == .riceWhite }
}
