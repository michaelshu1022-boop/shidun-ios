//
//  ShareCardView.swift
//
//  「分享卡片」——把今天这一句连同画作、随感与小石印记，印成一张 Grug 风 4:5 竖版海报。
//  基准尺寸 360×450 pt，离屏渲染 scale = 3.0 产出精准 1080×1350 px 高清图（约 5.8 MB），
//  预览与导出完全等比一致，彻底修复裁切与主线程 52MB 内存尖峰问题。
//

import SwiftUI
import PencilKit
import UIKit

// MARK: - 纸张主题（保留原有 4 套 + Grug 招牌 4 色纸面）

enum ShareCardTheme: String, CaseIterable, Identifiable, Sendable {

    case cream        // 暖米纸
    case kraft        // 牛皮纸
    case inkWash      // 淡墨纸
    case slateNight   // 石板夜色
    case forest       // 松林绿（Grug）
    case sky          // 晴空蓝（Grug）
    case mint         // 淡薄荷（Grug）
    case dusk         // 夜海橙（Grug）

    var id: String { rawValue }

    var title: String {
        switch self {
        case .cream: return "暖米纸"
        case .kraft: return "牛皮纸"
        case .inkWash: return "淡墨纸"
        case .slateNight: return "石板夜色"
        case .forest: return "松林"
        case .sky: return "晴空"
        case .mint: return "薄荷"
        case .dusk: return "夜海"
        }
    }

    var moodLine: String {
        switch self {
        case .cream: return "像新拆的稿纸，干净暖白"
        case .kraft: return "像牛皮纸信封，古旧一点"
        case .inkWash: return "像淡墨铺过的宣纸，凉一点"
        case .slateNight: return "像夜里的一块石板，深色底"
        case .forest: return "深森林绿纸配暖白墨"
        case .sky: return "晴朗天蓝纸配深海墨"
        case .mint: return "清爽淡薄荷纸配深苔墨"
        case .dusk: return "深夜海蓝纸配暖橙墨"
        }
    }

    var isDark: Bool {
        switch self {
        case .slateNight, .forest, .dusk: return true
        case .cream, .kraft, .inkWash, .sky, .mint: return false
        }
    }

    /// 纸面主色
    var paper: Color {
        switch self {
        case .cream: return Color(hex: 0xFAF6EC)
        case .kraft: return Color(hex: 0xE8D9BE)
        case .inkWash: return Color(hex: 0xF2F1EC)
        case .slateNight: return Color(hex: 0x202226)
        case .forest: return Palette.forestPaper
        case .sky: return Palette.skyPaper
        case .mint: return Palette.mintPaper
        case .dusk: return Palette.duskPaper
        }
    }

    /// 纸面内层衬底
    var paperInner: Color {
        switch self {
        case .cream: return Color(hex: 0xFFFCF5)
        case .kraft: return Color(hex: 0xEFE1C9)
        case .inkWash: return Color(hex: 0xFBFBF8)
        case .slateNight: return Color(hex: 0x2A2D33)
        case .forest: return Palette.forestCard
        case .sky: return Palette.skyCard
        case .mint: return Palette.mintCard
        case .dusk: return Palette.duskCard
        }
    }

    /// 墨色（正文与涂鸦统一单色）
    var ink: Color {
        switch self {
        case .cream: return Color(hex: 0x24211D)
        case .kraft: return Color(hex: 0x3A2E1F)
        case .inkWash: return Color(hex: 0x26282B)
        case .slateNight: return Color(hex: 0xF0ECE2)
        case .forest: return Palette.forestInk
        case .sky: return Palette.skyInk
        case .mint: return Palette.mintInk
        case .dusk: return Palette.duskInk
        }
    }

    /// 次要字色
    var soft: Color {
        switch self {
        case .cream: return Color(hex: 0x6F675C)
        case .kraft: return Color(hex: 0x6F5C3F)
        case .inkWash: return Color(hex: 0x656B72)
        case .slateNight: return Color(hex: 0xA4ACB6)
        case .forest: return Palette.forestSoft
        case .sky: return Palette.skySoft
        case .mint: return Palette.mintSoft
        case .dusk: return Palette.duskSoft
        }
    }

    /// 印章/点缀色
    var seal: Color {
        switch self {
        case .cream: return Color(hex: 0xB84623)
        case .kraft: return Color(hex: 0x9F3B1D)
        case .inkWash: return Color(hex: 0xAE4C2E)
        case .slateNight: return Color(hex: 0xE67A54)
        case .forest: return Palette.forestSeal
        case .sky: return Palette.skySeal
        case .mint: return Palette.mintSeal
        case .dusk: return Palette.duskSeal
        }
    }

    var grain: Color {
        isDark ? Color.white.opacity(0.05) : Color(hex: 0x6B5F4C).opacity(0.065)
    }

    /// 从当前 App 的 PaperSurface 映射默认分享纸色。
    static func from(surface: PaperSurface, colorScheme: ColorScheme) -> ShareCardTheme {
        switch surface {
        case .paper: return .cream
        case .cave: return .slateNight
        case .forest: return .forest
        case .sky: return .sky
        case .mint: return .mint
        case .dusk: return .dusk
        case .system: return colorScheme == .dark ? .slateNight : .cream
        }
    }
}

// MARK: - 卡片内容

struct ShareCardContent: Equatable {
    var wisdomText: String
    var themeTitle: String
    var dateLine: String
    var noteText: String
    var drawing: PKDrawing

    init(wisdomText: String, themeTitle: String, dateLine: String, noteText: String, drawing: PKDrawing) {
        self.wisdomText = wisdomText
        self.themeTitle = themeTitle
        self.dateLine = dateLine
        self.noteText = noteText
        self.drawing = drawing
    }
}

// MARK: - 卡片本体（360×450 pt，@3x 导出即 1080×1350 px）

@MainActor
struct ShareCardView: View {

    let content: ShareCardContent
    let theme: ShareCardTheme
    var showsDoodle: Bool = true
    var showsNote: Bool = true

    static let baseWidth: CGFloat = 360
    static let baseHeight: CGFloat = 450

    private var hasDoodle: Bool {
        showsDoodle && !content.drawing.strokes.isEmpty
    }
    private var noteToShow: String {
        showsNote ? content.noteText.trimmingCharacters(in: .whitespacesAndNewlines) : ""
    }
    private var hasNote: Bool { !noteToShow.isEmpty }

    var body: some View {
        ZStack {
            theme.paper
            PaperGrain(color: theme.grain, density: 90)

            // 手描外框（轻巧不厚重）
            SketchFrame(wobble: 2.2, seed: 1.4)
                .stroke(theme.ink.opacity(0.28), style: StrokeStyle(lineWidth: 1.3, lineCap: .round, lineJoin: .round))
                .padding(12)

            VStack(alignment: .leading, spacing: 14) {
                topRow

                // Grug 经典构图：有涂鸦时画作居中放在语录上方，成为这张纸的主插画
                if hasDoodle {
                    DoodleMark(drawing: content.drawing, color: theme.ink)
                        .frame(maxWidth: .infinity)
                        .frame(height: hasNote ? 112 : 148)
                        .padding(.vertical, 2)
                } else {
                    Spacer(minLength: 8)
                }

                statement

                if hasNote {
                    noteBox
                }

                Spacer(minLength: 4)

                bottomRow
            }
            .padding(.horizontal, 28)
            .padding(.vertical, 26)
        }
        .frame(width: Self.baseWidth, height: Self.baseHeight)
    }

    // MARK: 顶部：日期 + 分类

    private var topRow: some View {
        HStack(alignment: .center, spacing: 8) {
            if !content.dateLine.isEmpty {
                Text(content.dateLine)
                    .font(.system(size: 11, weight: .medium, design: .serif))
                    .foregroundStyle(theme.seal)
                    .lineLimit(1)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(
                        SketchFrame(wobble: 1.3, seed: 6.3)
                            .stroke(theme.seal.opacity(0.75), style: StrokeStyle(lineWidth: 1.2, lineCap: .round))
                    )
            }

            Spacer(minLength: 0)

            if !content.themeTitle.isEmpty {
                Text(content.themeTitle)
                    .font(.system(size: 11, weight: .medium, design: .serif))
                    .foregroundStyle(theme.soft)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(
                        SketchFrame(wobble: 1.2, seed: 8.2)
                            .stroke(theme.soft.opacity(0.50), style: StrokeStyle(lineWidth: 1.0, lineCap: .round))
                    )
            }
        }
    }

    // MARK: 语录

    private var statement: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(content.wisdomText)
                .font(.system(size: statementSize, weight: .semibold, design: .serif))
                .foregroundStyle(theme.ink)
                .lineSpacing(7)
                .kerning(0.4)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)

            SketchUnderline(seed: 0.8)
                .stroke(theme.seal.opacity(0.65), style: StrokeStyle(lineWidth: 1.8, lineCap: .round))
                .frame(height: 5)
                .padding(.trailing, 96)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var statementSize: CGFloat {
        let count = content.wisdomText.count
        if hasDoodle && hasNote {
            return count <= 20 ? 20 : 17
        }
        if count <= 18 { return 25 }
        if count <= 30 { return 21 }
        return 18
    }

    // MARK: 随感

    private var noteBox: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text("随感")
                .font(.system(size: 10, weight: .medium, design: .serif))
                .foregroundStyle(theme.soft)
            Text(noteToShow)
                .font(.system(size: 12, weight: .regular, design: .serif))
                .foregroundStyle(theme.ink)
                .lineSpacing(4)
                .lineLimit(3)
                .multilineTextAlignment(.leading)
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            SketchFrame(wobble: 1.4, seed: 5.6)
                .fill(theme.paperInner.opacity(0.75))
        )
        .overlay(
            SketchFrame(wobble: 1.4, seed: 5.6)
                .stroke(theme.ink.opacity(0.20), style: StrokeStyle(lineWidth: 1.0, lineCap: .round))
        )
    }

    // MARK: 底部：落款 + 阿砾

    private var bottomRow: some View {
        HStack(alignment: .bottom, spacing: 12) {
            HStack(spacing: 8) {
                ZStack {
                    SketchFrame(wobble: 1.2, seed: 9.1)
                        .fill(theme.seal.opacity(0.9))
                    Text("砾")
                        .font(.system(size: 13, weight: .semibold, design: .serif))
                        .foregroundStyle(theme.paper)
                }
                .frame(width: 24, height: 24)

                VStack(alignment: .leading, spacing: 1) {
                    Text("小石记")
                        .font(.system(size: 13, weight: .semibold, design: .serif))
                        .foregroundStyle(theme.ink)
                    Text("每天捡一块小石头")
                        .font(.system(size: 9.5, weight: .regular, design: .serif))
                        .foregroundStyle(theme.soft)
                }
            }

            Spacer(minLength: 0)

            Aliyi(
                size: 56,
                mood: .calm,
                lineColor: theme.ink,
                bodyColor: theme.ink.opacity(0.10),
                showsStriations: true,
                animated: false
            )
        }
    }
}

// MARK: - 把 PKDrawing 印到卡片上

/// 按实际笔画边界等比缩放并适配纸面墨色（修复 PKDrawing.image 非可选编译错误、裁切与浅深色反差问题）。
@MainActor
struct DoodleMark: View {

    let drawing: PKDrawing
    let color: Color

    var body: some View {
        GeometryReader { geo in
            if geo.size.width > 2, geo.size.height > 2, !drawing.strokes.isEmpty {
                let bounds = drawing.bounds
                if bounds.width > 0.5, bounds.height > 0.5 {
                    let insetBounds = bounds.insetBy(dx: -12, dy: -12)
                    let image = drawing.image(from: insetBounds, scale: 3.0)
                    Image(uiImage: image)
                        .renderingMode(.template)
                        .resizable()
                        .interpolation(.high)
                        .scaledToFit()
                        .foregroundStyle(color)
                        .frame(width: geo.size.width, height: geo.size.height)
                }
            }
        }
    }
}

// MARK: - 把卡片渲成图

/// 360×450 pt × 3.0 scale = 1080×1350 px 高清图，主线程耗时低、内存占用约 5.8 MB。
@MainActor
struct ShareCardRenderer {

    static let scale: CGFloat = 3.0

    static func render(
        content: ShareCardContent,
        theme: ShareCardTheme,
        showsDoodle: Bool,
        showsNote: Bool
    ) -> UIImage? {
        let view = ShareCardView(
            content: content,
            theme: theme,
            showsDoodle: showsDoodle,
            showsNote: showsNote
        )
        let renderer = ImageRenderer(content: view)
        renderer.scale = scale
        renderer.isOpaque = true
        renderer.proposedSize = ProposedViewSize(
            width: ShareCardView.baseWidth,
            height: ShareCardView.baseHeight
        )
        return renderer.uiImage
    }
}

// MARK: - 预览

#Preview("纸张主题") {
    ScrollView {
        VStack(spacing: 20) {
            ForEach(ShareCardTheme.allCases) { theme in
                ShareCardView(
                    content: ShareCardContent(
                        wisdomText: "今天只捡一块小石头，捡完就够了。",
                        themeTitle: "动手",
                        dateLine: "2026 年 12 月 26 日",
                        noteText: "下午把抽屉收拾了一下，心也跟着空了。",
                        drawing: PKDrawing()
                    ),
                    theme: theme
                )
            }
        }
        .padding(20)
    }
}
