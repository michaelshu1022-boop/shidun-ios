//
//  DoodleInk.swift
//
//  涂鸦用的「暖色墨水」：色板 + 笔具。
//  首支「随纸墨」自动与当前 Grug 纸面（暖白/暗洞/松林/晴空/薄荷/夜海）的主墨色一致，
//  保证落笔即「一纸一墨」，同时保留矿物/植物色点缀。
//

import SwiftUI
import PencilKit
import UIKit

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
        case .pen: return "钢笔：笔画清晰，适合写字画线"
        case .pencil: return "铅笔：轻一点，像草稿"
        case .marker: return "马克笔：半透明，适合画块面"
        case .eraser: return "橡皮：擦掉画错的地方"
        }
    }

    public var grugIcon: GrugIconKind {
        switch self {
        case .pen: return .pen
        case .pencil: return .pencil
        case .marker: return .marker
        case .eraser: return .eraser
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

    /// 构造 PencilKit 工具（橡皮为矢量擦除）。
    public func makePKTool(color: UIColor, width: CGFloat) -> PKTool {
        switch self {
        case .pen:
            return PKInkingTool(.pen, color: color, width: width)
        case .pencil:
            return PKInkingTool(.pencil, color: color, width: width)
        case .marker:
            return PKInkingTool(.marker, color: color, width: width * 1.45)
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
        case .warmInk: return "随纸墨"
        case .cinnabar: return "朱砂红"
        case .stoneBlue: return "石青"
        case .mossGreen: return "苔绿"
        case .ochre: return "赭石"
        case .clayBrown: return "陶土棕"
        case .riceWhite: return "米白"
        }
    }

    private var lightHex: UInt32 {
        switch self {
        case .warmInk: return 0x24211D
        case .cinnabar: return 0xC9522C
        case .stoneBlue: return 0x3D5E6B
        case .mossGreen: return 0x4E613E
        case .ochre: return 0xA36E2D
        case .clayBrown: return 0x7D4F32
        case .riceWhite: return 0xEDE7DA
        }
    }

    private var darkHex: UInt32 {
        switch self {
        case .warmInk: return 0xF0ECE2
        case .cinnabar: return 0xEC7A54
        case .stoneBlue: return 0x93BACB
        case .mossGreen: return 0xA8BE8E
        case .ochre: return 0xE2B165
        case .clayBrown: return 0xCA946C
        case .riceWhite: return 0xFAF7F0
        }
    }

    public func color(for palette: SurfacePalette) -> Color {
        if self == .warmInk {
            return palette.ink
        }
        return Color(hex: palette.isDark ? darkHex : lightHex)
    }

    public func uiColor(for palette: SurfacePalette) -> UIColor {
        let hex = self == .warmInk ? palette.inkHex : (palette.isDark ? darkHex : lightHex)
        return UIColor(
            red: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: 1
        )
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

    public var needsStrokeOnLight: Bool { self == .riceWhite }
}
