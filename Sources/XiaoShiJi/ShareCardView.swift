//
//  ShareCardView.swift
//
//  「分享卡片」——把今天这一句连同阿砾、涂鸦、随感，印成一张竖版小卡片。
//
//  这一份只负责「画」：给定内容，摆出一张 4:5 的明信片。
//  它由 `ImageRenderer` 离屏渲染成一张高清图（@3x），不走屏幕像素。
//  所以：
//   · 这里的一切都必须是可以在建模前就定下来的（不读环境色，不依赖手势）；
//   · 颜色全部取自己选的「卡片主题」，和 App 的深色/浅色模式无关；
//   · 阿砾只画静态的一帧（`animated: false`），不跑动画。
//
//  放在 XiaoShiJi/ 而不是 Shared/——它用了 SwiftUI 的 ImageRenderer，
//  属于「手机上那一层」，不该拖进扩展里。
//

import SwiftUI
import PencilKit
import UIKit

// MARK: - 四套纸张主题

/// 分享卡片的四套纸张：都是暖的，只是深浅和冷暖不一样。
enum ShareCardTheme: String, CaseIterable, Identifiable, Sendable {

    case cream        // 暖米纸
    case kraft        // 牛皮纸
    case inkWash      // 淡墨纸
    case slateNight   // 石板夜色

    var id: String { rawValue }

    var title: String {
        switch self {
        case .cream: return "暖米纸"
        case .kraft: return "牛皮纸"
        case .inkWash: return "淡墨纸"
        case .slateNight: return "石板夜色"
        }
    }

    /// 一句话说清这套纸是什么感觉（给读屏用）。
    var moodLine: String {
        switch self {
        case .cream: return "像新拆的稿纸，干净暖白"
        case .kraft: return "像牛皮纸信封，古旧一点"
        case .inkWash: return "像淡墨铺过的宣纸，凉一点"
        case .slateNight: return "像夜里的一块石板，深色底"
        }
    }

    var isDark: Bool { self == .slateNight }

    /// 纸面主色
    var paper: Color {
        switch self {
        case .cream: return Color(hex: 0xFAF6EC)
        case .kraft: return Color(hex: 0xE8D9BE)
        case .inkWash: return Color(hex: 0xF2F1EC)
        case .slateNight: return Color(hex: 0x23262B)
        }
    }

    /// 纸面上一层更亮/更暗的底，垫在卡片里侧
    var paperInner: Color {
        switch self {
        case .cream: return Color(hex: 0xFFFCF5)
        case .kraft: return Color(hex: 0xEFE1C9)
        case .inkWash: return Color(hex: 0xFBFBF8)
        case .slateNight: return Color(hex: 0x2B2F35)
        }
    }

    /// 墨色（正文）
    var ink: Color {
        switch self {
        case .cream: return Color(hex: 0x2A2723)
        case .kraft: return Color(hex: 0x3A2E1F)
        case .inkWash: return Color(hex: 0x26282B)
        case .slateNight: return Color(hex: 0xEDE7DB)
        }
    }

    /// 淡淡的字（注脚、日期）
    var soft: Color {
        switch self {
        case .cream: return Color(hex: 0x8C8275)
        case .kraft: return Color(hex: 0x8A7551)
        case .inkWash: return Color(hex: 0x7C8288)
        case .slateNight: return Color(hex: 0x9AA2AC)
        }
    }

    /// 朱砂印章的颜色（这几套里都还是它，像盖上去的那一枚）
    var seal: Color {
        switch self {
        case .cream: return Color(hex: 0xC9522C)
        case .kraft: return Color(hex: 0xB04424)
        case .inkWash: return Color(hex: 0xBE5A3A)
        case .slateNight: return Color(hex: 0xD9714C)
        }
    }

    /// 纸上打点的颗粒色（极淡）
    var grain: Color {
        isDark ? Color.white.opacity(0.05) : Color(hex: 0x6B5F4C).opacity(0.07)
    }
}

// MARK: - 卡片内容

/// 一张分享卡片要印的东西。都是值，方便预览、方便换内容。
struct ShareCardContent: Equatable {

    var wisdomText: String
    var themeTitle: String
    /// 日期那一行，例如「二〇二六年十二月二十六日」；空就不画。
    var dateLine: String
    /// 笔记（已去掉首尾空白）；空就不画。
    var noteText: String
    /// 用户涂鸦；nil 或没有笔画就不画。
    var drawing: PKDrawing

    init(wisdomText: String, themeTitle: String, dateLine: String, noteText: String, drawing: PKDrawing) {
        self.wisdomText = wisdomText
        self.themeTitle = themeTitle
        self.dateLine = dateLine
        self.noteText = noteText
        self.drawing = drawing
    }
}

// MARK: - 卡片本体

/// 4:5 的竖版明信片。宽度自己定，内部按比例摆。
/// 注意：它不能读 `@Environment(\.colorScheme)`——离屏渲染时不带这层，
/// 所以颜色一律来自 `theme`。
struct ShareCardView: View {

    let content: ShareCardContent
    let theme: ShareCardTheme
    var showsDoodle: Bool = true
    var showsNote: Bool = true

    /// 设计稿宽度（别的尺寸按它等比排）。
    private let baseWidth: CGFloat = 1080
    /// 宽高比 4:5
    private var cardHeight: CGFloat { baseWidth * 5 / 4 }

    private var hasDoodle: Bool {
        showsDoodle && !content.drawing.strokes.isEmpty
    }
    private var noteToShow: String {
        showsNote ? content.noteText : ""
    }
    private var hasNote: Bool { !noteToShow.isEmpty }

    var body: some View {
        ZStack {
            // 纸
            theme.paper

            // 颗粒
            PaperGrain(color: theme.grain, density: 120)

            // 一圈手描的边（离边留一点空）
            SketchFrame(wobble: 5.0, seed: 1.4)
                .stroke(theme.ink.opacity(0.30), style: StrokeStyle(lineWidth: 3.4, lineCap: .round, lineJoin: .round))
                .padding(34)

            // 细一点的内框，像画框里的卡纸
            SketchFrame(wobble: 3.4, seed: 4.1)
                .stroke(theme.ink.opacity(0.14), style: StrokeStyle(lineWidth: 2.0, lineCap: .round, lineJoin: .round))
                .padding(52)

            VStack(alignment: .leading, spacing: 0) {
                topRow
                Spacer(minLength: 0)
                statement
                Spacer(minLength: 0)
                bottomRow
            }
            .padding(.horizontal, 104)
            .padding(.vertical, 96)
        }
        .frame(width: baseWidth, height: cardHeight)
    }

    // MARK: 顶部：日期 + 分类

    private var topRow: some View {
        HStack(alignment: .center, spacing: 16) {
            // 日期印章：一个手画的圈，里面竖着写日期
            ZStack {
                SketchFrame(wobble: 2.4, seed: 6.3)
                    .stroke(theme.seal.opacity(0.85), style: StrokeStyle(lineWidth: 2.6, lineCap: .round))
                Text(content.dateLine)
                    .font(.system(size: 27, weight: .medium, design: .serif))
                    .foregroundStyle(theme.seal)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .padding(.horizontal, 14)
            }
            .frame(height: 56)

            Spacer(minLength: 0)

            // 分类印记：小小的、手圈的标签
            Text(content.themeTitle)
                .font(.system(size: 28, weight: .medium, design: .serif))
                .foregroundStyle(theme.soft)
                .padding(.horizontal, 18)
                .padding(.vertical, 8)
                .background(
                    SketchFrame(wobble: 2.0, seed: 8.2)
                        .stroke(theme.soft.opacity(0.55), style: StrokeStyle(lineWidth: 2.0, lineCap: .round))
                )
        }
    }

    // MARK: 中间的语录

    private var statement: some View {
        VStack(alignment: .leading, spacing: 30) {
            Text(content.wisdomText)
                .font(.system(size: statementSize, weight: .semibold, design: .serif))
                .foregroundStyle(theme.ink)
                .lineSpacing(22)
                .kerning(1.5)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)

            // 手画下划线
            SketchUnderline(seed: 0.8)
                .stroke(theme.seal.opacity(0.65), style: StrokeStyle(lineWidth: 4.0, lineCap: .round))
                .frame(height: 12)
                .padding(.trailing, 260)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// 字多字少，字号跟着收一点，别挤。
    private var statementSize: CGFloat {
        let count = content.wisdomText.count
        if count <= 20 { return 78 }
        if count <= 34 { return 66 }
        if count <= 52 { return 56 }
        return 48
    }

    // MARK: 底部：涂鸦 / 随感 / 阿砾 / 落款

    private var bottomRow: some View {
        HStack(alignment: .bottom, spacing: 30) {
            VStack(alignment: .leading, spacing: 22) {
                if hasDoodle { doodleBox }
                if hasNote { noteBox }
                brandMark
            }

            Spacer(minLength: 0)

            // 阿砾：静态一帧（不跑动画），站在纸角上
            Aliyi(
                size: 210,
                mood: .calm,
                lineColor: theme.ink,
                bodyColor: theme.ink.opacity(0.10),
                showsStriations: true,
                animated: false
            )
        }
    }

    private var doodleBox: some View {
        ZStack {
            SketchFrame(wobble: 2.6, seed: 2.4)
                .fill(theme.paperInner)
            DoodleMark(drawing: content.drawing, color: theme.ink)
        }
        .frame(width: 400, height: 250)
        .clipShape(SketchFrame(wobble: 2.6, seed: 2.4))
        .overlay(
            SketchFrame(wobble: 2.6, seed: 2.4)
                .stroke(theme.ink.opacity(0.24), style: StrokeStyle(lineWidth: 2.2, lineCap: .round))
        )
    }

    private var noteBox: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("随感")
                .font(.system(size: 24, weight: .medium, design: .serif))
                .foregroundStyle(theme.soft)
            Text(noteToShow)
                .font(.system(size: 30, weight: .regular, design: .serif))
                .foregroundStyle(theme.ink)
                .lineSpacing(12)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 22)
        .padding(.vertical, 18)
        .background(
            SketchFrame(wobble: 2.4, seed: 5.6)
                .fill(theme.paperInner)
        )
        .overlay(
            SketchFrame(wobble: 2.4, seed: 5.6)
                .stroke(theme.ink.opacity(0.22), style: StrokeStyle(lineWidth: 2.0, lineCap: .round))
        )
    }

    /// 落款：品牌名 + 一句小字。原创中文品牌「小石记」。
    private var brandMark: some View {
        HStack(spacing: 14) {
            // 朱砂小印
            ZStack {
                SketchFrame(wobble: 2.2, seed: 9.1)
                    .fill(theme.seal.opacity(0.9))
                Text("砾")
                    .font(.system(size: 30, weight: .semibold, design: .serif))
                    .foregroundStyle(theme.paper)
            }
            .frame(width: 54, height: 54)

            VStack(alignment: .leading, spacing: 4) {
                Text("小石记")
                    .font(.system(size: 34, weight: .semibold, design: .serif))
                    .foregroundStyle(theme.ink)
                Text("每天捡一块小石头")
                    .font(.system(size: 22, weight: .regular, design: .serif))
                    .foregroundStyle(theme.soft)
            }
        }
    }
}

// MARK: - 把 PKDrawing 印到卡片上

/// 离屏渲染时用的是 ImageRenderer，`PKCanvasView` 不出像素；
/// 所以涂鸦要走 `PKDrawing.image(from:scale:)` 先变成一张图，再贴上去。
/// 底色是透明，纸色由外面的 `SketchFrame` 打底。
struct DoodleMark: View {

    let drawing: PKDrawing
    let color: Color

    var body: some View {
        GeometryReader { geo in
            if let image = drawing.image(from: CGRect(origin: .zero, size: geo.size), scale: 3.0) {
                Image(uiImage: image)
                    .resizable()
                    .interpolation(.high)
                    .scaledToFit()
                    .frame(width: geo.size.width, height: geo.size.height)
            }
        }
    }
}

// MARK: - 把卡片渲成图

/// 卡片渲染器：给内容和主题，吐出一张 3 倍图。
/// `@MainActor`：`ImageRenderer` 和 UIKit 都要在主线程。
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
        renderer.proposedSize = ProposedViewSize(width: 1080, height: 1350)
        return renderer.uiImage
    }
}

// MARK: - 预览

#Preview("四套纸") {
    ScrollView {
        VStack(spacing: 20) {
            ForEach(ShareCardTheme.allCases) { theme in
                ShareCardView(
                    content: ShareCardContent(
                        wisdomText: "今天只捡一块小石头，捡完就够了。",
                        themeTitle: "动手",
                        dateLine: "二〇二六年十二月二十六日",
                        noteText: "下午把抽屉收拾了一下，心也跟着空了。",
                        drawing: PKDrawing()
                    ),
                    theme: theme
                )
                .frame(width: 380, height: 475)
                .clipped()
            }
        }
        .padding(20)
    }
}
