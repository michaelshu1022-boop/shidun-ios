//
//  ShareCardView.swift
//  小石记 · XiaoShiJi
//
//  「分享卡片」——把今天这一句连同手帐照片、手绘涂鸦、随感与叠石印记，印成一张 Grug 风 4:5 竖版海报。
//  基准尺寸 360×450 pt，离屏渲染 scale = 3.0 产出精准 1080×1350 px 高清图（约 5.8 MB），
//  全卡片排版使用 GrugFont 手写体，无多余分类标签，支持微倾手绘拍立得照片 + 和纸胶带与单色涂鸦拼贴，
//  并与全 10 套 PaperSurface（含薰衣草紫 / 晨黄 / 暖陶）纸墨色值完整对齐。
//

import SwiftUI
import PencilKit
import UIKit

// MARK: - 纸张主题（经典 4 套 + Grug 7 套纯色纸面，共 11 套）

public enum ShareCardTheme: String, CaseIterable, Identifiable, Sendable {

    case cream        // 暖米纸
    case kraft        // 牛皮纸
    case inkWash      // 淡墨纸
    case slateNight   // 石板夜色
    case forest       // 松林（Grug）
    case sky          // 晴空（Grug）
    case mint         // 薄荷（Grug）
    case dusk         // 夜海（Grug）
    case sunlit       // 晨黄（Grug 招牌黄纸）
    case terracotta   // 暖陶（Grug 暖陶纸）
    case lavender     // 薰衣草（Grug 薰衣草淡紫纸）

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .cream: return "暖米纸"
        case .kraft: return "牛皮纸"
        case .inkWash: return "淡墨纸"
        case .slateNight: return "石板夜色"
        case .forest: return "松林"
        case .sky: return "晴空"
        case .mint: return "薄荷"
        case .dusk: return "夜海"
        case .sunlit: return "晨黄"
        case .terracotta: return "暖陶"
        case .lavender: return "薰衣草"
        }
    }

    public var moodLine: String {
        switch self {
        case .cream: return "像新拆的稿纸，干净暖白"
        case .kraft: return "像牛皮纸信封，古旧一点"
        case .inkWash: return "像淡墨铺过的宣纸，凉一点"
        case .slateNight: return "像夜里的一块石板，深色底"
        case .forest: return "深森林绿纸配浅鹅黄墨"
        case .sky: return "晴空蓝纸配深松绿墨"
        case .mint: return "淡薄荷纸配暗酒红墨"
        case .dusk: return "深靛夜纸配暖橙墨"
        case .sunlit: return "亮晨黄纸配森林绿墨"
        case .terracotta: return "暖陶红纸配深赭墨"
        case .lavender: return "薰衣草淡紫纸配深炭墨"
        }
    }

    public var isDark: Bool {
        switch self {
        case .slateNight, .forest, .dusk:
            return true
        case .cream, .kraft, .inkWash, .sky, .mint, .sunlit, .terracotta, .lavender:
            return false
        }
    }

    /// 纸面主色（直接复用 Palette 共享纸面色，与 SurfacePalette 一纸一墨严格对齐）
    public var paper: Color {
        switch self {
        case .cream: return Palette.paper
        case .kraft: return Color(hex: 0xE8D9BE)
        case .inkWash: return Color(hex: 0xF2F1EC)
        case .slateNight: return Palette.cave
        case .forest: return Palette.forestPaper
        case .sky: return Palette.skyPaper
        case .mint: return Palette.mintPaper
        case .dusk: return Palette.duskPaper
        case .sunlit: return Palette.sunlitPaper
        case .terracotta: return Palette.terracottaPaper
        case .lavender: return Palette.lavenderPaper
        }
    }

    /// 纸面内层衬底
    public var paperInner: Color {
        switch self {
        case .cream: return Palette.cardPaper
        case .kraft: return Color(hex: 0xEFE1C9)
        case .inkWash: return Color(hex: 0xFBFBF8)
        case .slateNight: return Palette.cardCave
        case .forest: return Palette.forestCard
        case .sky: return Palette.skyCard
        case .mint: return Palette.mintCard
        case .dusk: return Palette.duskCard
        case .sunlit: return Palette.sunlitCard
        case .terracotta: return Palette.terracottaCard
        case .lavender: return Palette.lavenderCard
        }
    }

    /// 主墨色（正文、线条与涂鸦统一单色）
    public var ink: Color {
        switch self {
        case .cream: return Palette.ink
        case .kraft: return Color(hex: 0x3A2E1F)
        case .inkWash: return Color(hex: 0x26282B)
        case .slateNight: return Palette.chalk
        case .forest: return Palette.forestInk
        case .sky: return Palette.skyInk
        case .mint: return Palette.mintInk
        case .dusk: return Palette.duskInk
        case .sunlit: return Palette.sunlitInk
        case .terracotta: return Palette.terracottaInk
        case .lavender: return Palette.lavenderInk
        }
    }

    /// 次要字色
    public var soft: Color {
        switch self {
        case .cream: return Palette.inkSoft
        case .kraft: return Color(hex: 0x6F5C3F)
        case .inkWash: return Color(hex: 0x656B72)
        case .slateNight: return Palette.chalkSoft
        case .forest: return Palette.forestSoft
        case .sky: return Palette.skySoft
        case .mint: return Palette.mintSoft
        case .dusk: return Palette.duskSoft
        case .sunlit: return Palette.sunlitSoft
        case .terracotta: return Palette.terracottaSoft
        case .lavender: return Palette.lavenderSoft
        }
    }

    /// 印章/点缀色
    public var seal: Color {
        switch self {
        case .cream: return Palette.sealLight
        case .kraft: return Color(hex: 0x9F3B1D)
        case .inkWash: return Color(hex: 0xAE4C2E)
        case .slateNight: return Palette.sealDark
        case .forest: return Palette.forestSeal
        case .sky: return Palette.skySeal
        case .mint: return Palette.mintSeal
        case .dusk: return Palette.duskSeal
        case .sunlit: return Palette.sunlitSeal
        case .terracotta: return Palette.terracottaSeal
        case .lavender: return Palette.lavenderSeal
        }
    }

    public var grain: Color {
        ink.opacity(isDark ? 0.055 : 0.048)
    }

    /// 从当前 App 的全部 10 套 `PaperSurface` 完整映射默认分享纸色。
    public static func from(surface: PaperSurface, colorScheme: ColorScheme) -> ShareCardTheme {
        switch surface {
        case .paper: return .cream
        case .cave: return .slateNight
        case .forest: return .forest
        case .sky: return .sky
        case .mint: return .mint
        case .dusk: return .dusk
        case .sunlit: return .sunlit
        case .terracotta: return .terracotta
        case .lavender: return .lavender
        case .system: return colorScheme == .dark ? .slateNight : .cream
        }
    }
}

// MARK: - 卡片内容

public struct ShareCardContent: Equatable {
    public var wisdomText: String
    public var wisdomGloss: String?
    public var wisdomSource: String?
    public var themeTitle: String
    public var dateLine: String
    public var noteText: String
    public var drawing: PKDrawing
    public var photoImage: UIImage?
    public var photoImages: [UIImage]
    public var photoCount: Int

    public init(
        wisdomText: String,
        wisdomGloss: String? = nil,
        wisdomSource: String? = nil,
        themeTitle: String = "",
        dateLine: String,
        noteText: String,
        drawing: PKDrawing,
        photoImage: UIImage? = nil,
        photoImages: [UIImage] = [],
        photoCount: Int = 0
    ) {
        self.wisdomText = wisdomText
        self.wisdomGloss = wisdomGloss
        self.wisdomSource = wisdomSource
        self.themeTitle = themeTitle
        self.dateLine = dateLine
        self.noteText = noteText
        self.drawing = drawing
        self.photoImage = photoImage ?? photoImages.first
        if !photoImages.isEmpty {
            self.photoImages = photoImages
        } else if let photoImage {
            self.photoImages = [photoImage]
        } else {
            self.photoImages = []
        }
        self.photoCount = max(photoCount, self.photoImages.count)
    }
}

// MARK: - 卡片本体（360×450 pt，@3x 导出即精确 1080×1350 px）

@MainActor
public struct ShareCardView: View {

    public let content: ShareCardContent
    public let theme: ShareCardTheme
    public var showsDoodle: Bool
    public var showsNote: Bool
    public var showsPhoto: Bool

    public static let baseWidth: CGFloat = 360
    public static let baseHeight: CGFloat = 450

    public init(
        content: ShareCardContent,
        theme: ShareCardTheme,
        showsDoodle: Bool = true,
        showsNote: Bool = true,
        showsPhoto: Bool = true
    ) {
        self.content = content
        self.theme = theme
        self.showsDoodle = showsDoodle
        self.showsNote = showsNote
        self.showsPhoto = showsPhoto
    }

    private var displayPhotos: [UIImage] {
        guard showsPhoto else { return [] }
        if !content.photoImages.isEmpty {
            return Array(content.photoImages.prefix(3))
        }
        if let single = content.photoImage {
            return [single]
        }
        return []
    }

    private var hasPhoto: Bool {
        !displayPhotos.isEmpty
    }

    private var hasDoodle: Bool {
        showsDoodle && !content.drawing.strokes.isEmpty
    }

    private var hasVisualTop: Bool {
        hasPhoto || hasDoodle
    }

    private var noteToShow: String {
        showsNote ? content.noteText.trimmingCharacters(in: .whitespacesAndNewlines) : ""
    }

    private var hasNote: Bool { !noteToShow.isEmpty }

    private var polaroidPaper: Color {
        theme.isDark ? Color(hex: 0xEFEAE0) : Color(hex: 0xFFFDF8)
    }

    private var footerSignature: String {
        let datePart: String
        if let compact = Self.compactStampDate(from: content.dateLine) {
            datePart = "小石记 \(compact)"
        } else {
            datePart = "小石记"
        }
        if let source = content.wisdomSource, !source.isEmpty {
            return "\(source) · \(datePart)"
        }
        return datePart
    }

    public var body: some View {
        ZStack {
            // 纯单色纸面 + 轻纸面颗粒
            theme.paper
            PaperGrain(color: theme.grain, density: 86)

            // 极轻手描纸边（保留 Grug 手绘呼吸感，不厚重）
            SketchFrame(wobble: 2.0, seed: 1.4)
                .stroke(
                    theme.ink.opacity(0.22),
                    style: StrokeStyle(lineWidth: 1.2, lineCap: .round, lineJoin: .round)
                )
                .padding(12)

            VStack(alignment: .leading, spacing: 12) {
                topRow

                // 上半手帐区：微倾多图拍立得照片 + 胶带 / 手绘涂鸦 / 两者错落拼贴
                upperJournalStage

                statement

                if hasNote {
                    noteBlock
                }

                Spacer(minLength: 6)

                bottomRow
            }
            .padding(.horizontal, 28)
            .padding(.vertical, 24)
        }
        .frame(width: Self.baseWidth, height: Self.baseHeight)
    }

    // MARK: 顶部：干净的手写日期（彻底无分类标签，纯手绘数字）

    private var topRow: some View {
        HStack(alignment: .center, spacing: 8) {
            if !content.dateLine.isEmpty {
                Text(content.dateLine)
                    .font(GrugFont.fixed(size: 12.5))
                    .tracking(0.25)
                    .foregroundStyle(theme.soft)
                    .lineLimit(1)
                    .rotationEffect(.degrees(-0.6))
            }
            Spacer(minLength: 0)
        }
    }

    // MARK: 上半手帐视觉区（多图拍立得扇形拼贴 + 涂鸦同台）

    @ViewBuilder
    private var upperJournalStage: some View {
        if displayPhotos.count >= 2 {
            // 多张照片（2-3 张）：自然扇形摊开拍立得拼贴，若有涂鸦则轻柔同台叠墨
            let count = displayPhotos.count
            let cardW: CGFloat = count == 2 ? (hasNote ? 104 : 118) : (hasNote ? 84 : 96)
            let cardH: CGFloat = count == 2 ? (hasNote ? 76 : 92) : (hasNote ? 68 : 80)

            ZStack {
                ForEach(Array(displayPhotos.enumerated()), id: \.offset) { idx, img in
                    let fan = Self.multiPhotoFan(index: idx, count: count)
                    polaroidSticker(
                        image: img,
                        photoWidth: cardW,
                        photoHeight: cardH,
                        tiltDegrees: fan.tilt,
                        showsPeekBack: false
                    )
                    .offset(x: fan.dx, y: fan.dy)
                }

                if hasDoodle {
                    DoodleMark(drawing: content.drawing, color: theme.ink)
                        .frame(maxWidth: .infinity)
                        .frame(height: hasNote ? 112 : 136)
                        .opacity(0.92)
                }
            }
            .frame(maxWidth: .infinity)
            .frame(minHeight: hasNote ? 116 : 142)
            .padding(.vertical, 2)
        } else if let photo = displayPhotos.first, hasDoodle {
            // 单张照片 + 涂鸦同台拼贴：左侧微倾手绘拍立得与胶带，右侧舒展呈现手绘笔迹
            ZStack(alignment: .leading) {
                polaroidSticker(
                    image: photo,
                    photoWidth: 112,
                    photoHeight: hasNote ? 86 : 104,
                    tiltDegrees: -3.8,
                    showsPeekBack: content.photoCount > 1
                )
                .offset(x: 2, y: 2)

                HStack(spacing: 0) {
                    Spacer(minLength: 106)
                    DoodleMark(drawing: content.drawing, color: theme.ink)
                        .frame(maxWidth: .infinity)
                        .frame(height: hasNote ? 116 : 138)
                        .rotationEffect(.degrees(1.5))
                }
            }
            .frame(maxWidth: .infinity)
            .frame(minHeight: hasNote ? 118 : 140)
            .padding(.vertical, 2)
        } else if let photo = displayPhotos.first {
            // 仅单张照片：居中微倾拍立得 + 胶带
            HStack {
                Spacer(minLength: 0)
                polaroidSticker(
                    image: photo,
                    photoWidth: hasNote ? 156 : 182,
                    photoHeight: hasNote ? 106 : 132,
                    tiltDegrees: -2.4,
                    showsPeekBack: content.photoCount > 1
                )
                Spacer(minLength: 0)
            }
            .padding(.vertical, 3)
        } else if hasDoodle {
            // 仅涂鸦：Grug 经典手绘留白构图
            DoodleMark(drawing: content.drawing, color: theme.ink)
                .frame(maxWidth: .infinity)
                .frame(height: hasNote ? 120 : 162)
                .padding(.vertical, 2)
        } else {
            Spacer(minLength: 18)
        }
    }

    private static func multiPhotoFan(index: Int, count: Int) -> (dx: CGFloat, dy: CGFloat, tilt: Double) {
        if count == 2 {
            return index == 0 ? (-58, 4, -8.5) : (58, -3, 7.2)
        }
        switch index {
        case 0: return (-82, 6, -10.5)
        case 1: return (82, 4, 9.5)
        default: return (0, -5, -1.8)
        }
    }

    private func polaroidSticker(
        image: UIImage,
        photoWidth: CGFloat,
        photoHeight: CGFloat,
        tiltDegrees: Double,
        showsPeekBack: Bool
    ) -> some View {
        let framePadding: CGFloat = 7
        let bottomChin: CGFloat = 17
        let totalWidth = photoWidth + framePadding * 2
        let totalHeight = photoHeight + framePadding + bottomChin

        return ZStack(alignment: .top) {
            // 多张照片时在底层露出一张微倾纸边，延续堆叠质感
            if showsPeekBack {
                SketchFrame(wobble: 1.4, seed: 8.6)
                    .fill(polaroidPaper.opacity(0.92))
                    .overlay(
                        SketchFrame(wobble: 1.4, seed: 8.6)
                            .stroke(
                                Color(hex: 0x2A2622).opacity(0.24),
                                style: StrokeStyle(lineWidth: 1.0, lineCap: .round, lineJoin: .round)
                            )
                    )
                    .frame(width: totalWidth, height: totalHeight)
                    .rotationEffect(.degrees(-tiltDegrees + 3.4))
                    .offset(x: 6, y: 4)
                    .shadow(color: Color.black.opacity(theme.isDark ? 0.22 : 0.08), radius: 4, y: 2)
            }

            VStack(spacing: 0) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .frame(width: photoWidth, height: photoHeight)
                    .clipped()
                    .clipShape(SketchFrame(wobble: 0.8, seed: 3.1))
                    .overlay(
                        SketchFrame(wobble: 0.8, seed: 3.1)
                            .stroke(
                                Color(hex: 0x2A2622).opacity(0.16),
                                style: StrokeStyle(lineWidth: 0.8, lineCap: .round, lineJoin: .round)
                            )
                    )
                    .padding(.top, framePadding)
                    .padding(.horizontal, framePadding)

                HStack {
                    Spacer(minLength: 0)
                    if content.photoCount > 1 {
                        Text("\(content.photoCount) 张")
                            .font(GrugFont.fixed(size: 8.5))
                            .foregroundStyle(Color(hex: 0x5D554B).opacity(0.75))
                    }
                }
                .padding(.horizontal, framePadding + 2)
                .frame(height: bottomChin)
            }
            .frame(width: totalWidth, height: totalHeight)
            .background(
                SketchFrame(wobble: 1.5, seed: 2.2)
                    .fill(polaroidPaper)
            )
            .overlay(
                SketchFrame(wobble: 1.5, seed: 2.2)
                    .stroke(
                        Color(hex: 0x2A2622).opacity(0.26),
                        style: StrokeStyle(lineWidth: 1.1, lineCap: .round, lineJoin: .round)
                    )
            )
            .shadow(
                color: Color.black.opacity(theme.isDark ? 0.34 : 0.14),
                radius: 7,
                y: 4
            )

            // 顶部半透明手绘和纸胶带
            ZStack {
                SketchTape(teethCount: 5, seed: 4.1)
                    .fill(theme.paper.opacity(theme.isDark ? 0.28 : 0.44))
                SketchTape(teethCount: 5, seed: 4.1)
                    .fill(theme.seal.opacity(0.25))
                SketchTape(teethCount: 5, seed: 4.1)
                    .stroke(
                        theme.ink.opacity(0.24),
                        style: StrokeStyle(lineWidth: 0.85, lineCap: .round, lineJoin: .round)
                    )
            }
            .frame(width: 50, height: 14)
            .rotationEffect(.degrees(-2.8))
            .offset(y: -7)
        }
        .rotationEffect(.degrees(tiltDegrees))
        .padding(.top, 5)
    }

    // MARK: 手写大语录 + 细手绘下划线

    private var statement: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(content.wisdomText)
                .font(GrugFont.fixed(size: statementSize))
                .tracking(0.35)
                .foregroundStyle(theme.ink)
                .lineSpacing(statementLineSpacing)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)

            if let gloss = content.wisdomGloss, !gloss.isEmpty {
                Text(gloss)
                    .font(GrugFont.fixed(size: hasVisualTop && hasNote ? 12.5 : 14))
                    .tracking(0.25)
                    .foregroundStyle(theme.ink.opacity(0.68))
                    .lineSpacing(4.5)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
            }

            SketchUnderline(seed: 0.8)
                .stroke(
                    theme.ink.opacity(0.52),
                    style: StrokeStyle(lineWidth: 1.6, lineCap: .round)
                )
                .frame(width: 112, height: 5)
                .padding(.top, 2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var statementSize: CGFloat {
        let count = content.wisdomText.count
        if hasVisualTop && hasNote {
            if count <= 18 { return 20 }
            if count <= 28 { return 18 }
            return 16
        }
        if hasVisualTop || hasNote {
            if count <= 16 { return 24.5 }
            if count <= 26 { return 21 }
            return 18
        }
        if count <= 14 { return 29 }
        if count <= 24 { return 25 }
        return 21
    }

    private var statementLineSpacing: CGFloat {
        statementSize >= 24 ? 9 : 6.5
    }

    // MARK: 单纸面无框手写随感

    private var noteBlock: some View {
        HStack(alignment: .top, spacing: 10) {
            SketchLine(seed: 5.6)
                .stroke(
                    theme.ink.opacity(0.32),
                    style: StrokeStyle(lineWidth: 1.4, lineCap: .round)
                )
                .frame(width: 4)
                .padding(.vertical, 2)

            VStack(alignment: .leading, spacing: 3) {
                Text("随感")
                    .font(GrugFont.fixed(size: 10.5))
                    .tracking(0.3)
                    .foregroundStyle(theme.soft)

                Text(noteToShow)
                    .font(GrugFont.fixed(size: 13))
                    .tracking(0.2)
                    .foregroundStyle(theme.ink.opacity(0.88))
                    .lineSpacing(4)
                    .lineLimit(3)
                    .multilineTextAlignment(.leading)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 2)
    }

    // MARK: 底部：落款「小石记 M.d」+ 新版非拟人叠石

    private var bottomRow: some View {
        HStack(alignment: .bottom, spacing: 12) {
            HStack(alignment: .center, spacing: 9) {
                ZStack {
                    SketchFrame(wobble: 1.2, seed: 9.1)
                        .fill(theme.seal.opacity(0.92))
                    SketchFrame(wobble: 1.2, seed: 9.1)
                        .stroke(
                            theme.ink.opacity(0.35),
                            style: StrokeStyle(lineWidth: 0.9, lineCap: .round, lineJoin: .round)
                        )
                    Text("石")
                        .font(GrugFont.fixed(size: 13))
                        .foregroundStyle(theme.paper)
                }
                .frame(width: 24, height: 24)

                Text(footerSignature)
                    .font(GrugFont.fixed(size: 14.5))
                    .tracking(0.35)
                    .foregroundStyle(theme.ink)
                    .rotationEffect(.degrees(0.5))
            }

            Spacer(minLength: 0)

            Aliyi(
                size: 48,
                mood: .calm,
                lineColor: theme.ink,
                bodyColor: theme.ink.opacity(0.08),
                showsStriations: true,
                animated: false
            )
        }
    }

    /// 从 `2026 年 12 月 27 日` / `12 月 27 日` / `12.27` 提取简洁的 `M.d` 落款日期。
    private static func compactStampDate(from dateLine: String) -> String? {
        let digits = dateLine
            .split { !$0.isNumber }
            .compactMap { Int($0) }
        guard digits.count >= 2 else { return nil }
        let month = digits[digits.count - 2]
        let day = digits[digits.count - 1]
        guard (1...12).contains(month), (1...31).contains(day) else { return nil }
        return "\(month).\(day)"
    }
}

// MARK: - 把 PKDrawing 印到卡片上（保留彩墨原色，随纸墨自动跟随纸面主墨色）

/// 按实际笔画边界等比缩放并印到分享卡片上（`@3x` 清晰导出）。
@MainActor
public struct DoodleMark: View {

    public let drawing: PKDrawing
    public let color: Color

    public init(drawing: PKDrawing, color: Color) {
        self.drawing = drawing
        self.color = color
    }

    public var body: some View {
        GeometryReader { geo in
            if geo.size.width > 2, geo.size.height > 2, !drawing.strokes.isEmpty {
                let bounds = drawing.bounds
                if bounds.width > 0.5, bounds.height > 0.5 {
                    let insetBounds = bounds.insetBy(dx: -12, dy: -12)
                    let hasColors = DoodleInk.hasCustomColorStrokes(in: drawing)
                    let rendered = renderImage(in: insetBounds, preserveColors: hasColors)
                    if hasColors {
                        Image(uiImage: rendered)
                            .renderingMode(.original)
                            .resizable()
                            .interpolation(.high)
                            .scaledToFit()
                            .frame(width: geo.size.width, height: geo.size.height)
                    } else {
                        Image(uiImage: rendered)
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

    private func renderImage(in rect: CGRect, preserveColors: Bool) -> UIImage {
        let drawing: PKDrawing = preserveColors
            ? DoodleInk.recoloringAdaptiveStrokes(in: self.drawing, to: UIColor(color)).drawing
            : self.drawing
        var output: UIImage?
        UITraitCollection(userInterfaceStyle: .light).performAsCurrent {
            output = drawing.image(from: rect, scale: 3.0)
        }
        return output ?? drawing.image(from: rect, scale: 3.0)
    }
}

// MARK: - 把卡片渲成高清图

/// 360×450 pt × 3.0 scale = 精确 1080×1350 px 高清图，主线程耗时低、内存占用约 5.8 MB。
@MainActor
public struct ShareCardRenderer {

    public static let scale: CGFloat = 3.0

    public static func render(
        content: ShareCardContent,
        theme: ShareCardTheme,
        showsDoodle: Bool,
        showsNote: Bool,
        showsPhoto: Bool = true
    ) -> UIImage? {
        let view = ShareCardView(
            content: content,
            theme: theme,
            showsDoodle: showsDoodle,
            showsNote: showsNote,
            showsPhoto: showsPhoto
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

#Preview("Grug 手写分享卡片 · 11 套纸面") {
    ScrollView {
        VStack(spacing: 20) {
            ForEach(ShareCardTheme.allCases) { theme in
                ShareCardView(
                    content: ShareCardContent(
                        wisdomText: "今天只捡一块小石头，捡完就够了。",
                        dateLine: "2026 年 12 月 27 日",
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
