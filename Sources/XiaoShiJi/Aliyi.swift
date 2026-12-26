//
//  Aliyi.swift
//
//  吉祥物「阿砾」——一块会有情绪的小石头。
//  全部用 SwiftUI 的 Canvas 手绘矢量，不依赖任何图片文件，深浅纸面都清晰。
//
//  五张脸（AliyiMood）：
//   · calm      淡定：平眉、小嘴弯线，最常出现的「在家」状态
//   · thinking  思考：眉头一高一低，眼睛往上瞟
//   · giggle    偷乐：眼睛弯成月牙，嘴咧开，脸颊一点红
//   · cheer     鼓劲：眉毛上挑，嘴大张，头顶一道小劲气
//   · sleepy    犯困：眼睛成短线，嘴一点，头顶飘一个小 z
//
//  微动画（全部克制，遵循 Reduce Motion 与前后台生命周期）：
//   · 呼吸：整体 1.0 ↔ 1.018 的极慢缩放，约 4.4 秒一个周期
//   · 眨眼：每 3~6 秒随机眨一次，0.12 秒闭眼
//   · 轻点：0.92 倍轻弹一下 + 快速眨眼 + 冒出一个回应气泡（AliyiVoice）
//

import SwiftUI

// MARK: - 神态

public enum AliyiMood: String, CaseIterable, Identifiable, Sendable {
    case calm
    case thinking
    case giggle
    case cheer
    case sleepy

    public var id: String { rawValue }

    /// 读屏用的口语名字。
    public var spokenName: String {
        switch self {
        case .calm: return "淡定"
        case .thinking: return "思考"
        case .giggle: return "偷乐"
        case .cheer: return "鼓劲"
        case .sleepy: return "犯困"
        }
    }
}

// MARK: - 阿砾本体

@MainActor
public struct Aliyi: View {

    public var size: CGFloat
    public var mood: AliyiMood
    public var lineColor: Color
    public var faceColor: Color
    public var bodyColor: Color
    public var showsStriations: Bool
    /// 是否需要微动画（列表里成排的小阿砾关掉，省电）。
    public var animated: Bool
    /// 外部轻点计数：每次递增触发一次轻弹与眨眼。
    public var blinkTrigger: Int

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var isBlinking = false
    @State private var isBreathing = false
    @State private var isBouncing = false
    @State private var tapTask: Task<Void, Never>?

    public init(
        size: CGFloat = 96,
        mood: AliyiMood = .calm,
        lineColor: Color = Palette.ink,
        faceColor: Color? = nil,
        bodyColor: Color = Palette.stone.opacity(0.22),
        showsStriations: Bool = true,
        animated: Bool = true,
        blinkTrigger: Int = 0
    ) {
        self.size = size
        self.mood = mood
        self.lineColor = lineColor
        self.faceColor = faceColor ?? lineColor
        self.bodyColor = bodyColor
        self.showsStriations = showsStriations
        self.animated = animated
        self.blinkTrigger = blinkTrigger
    }

    /// 是否处于前台且允许微动画。
    private var isLiving: Bool {
        animated && !reduceMotion && scenePhase == .active
    }

    /// 眨眼：0 = 睁眼，1 = 闭眼。
    private var blinkFactor: Double {
        isBlinking ? 1 : 0
    }

    public var body: some View {
        Canvas { context, canvasSize in
            draw(context: &context, size: canvasSize, blink: blinkFactor)
        }
        .frame(width: size, height: size * 0.86)
        .scaleEffect(
            x: isBouncing ? 0.94 : 1.0,
            y: isBouncing ? 0.90 : (isBreathing ? 1.018 : 1.0),
            anchor: .bottom
        )
        .onAppear { syncBreathing() }
        .onDisappear {
            tapTask?.cancel()
            tapTask = nil
            isBlinking = false
            isBouncing = false
            isBreathing = false
        }
        .onChange(of: isLiving) { _, _ in
            syncBreathing()
        }
        .task(id: isLiving) {
            guard isLiving else {
                isBlinking = false
                return
            }
            while !Task.isCancelled {
                let wait = Double.random(in: 3.0...6.0)
                try? await Task.sleep(for: .seconds(wait))
                guard !Task.isCancelled else { break }
                isBlinking = true
                try? await Task.sleep(for: .milliseconds(120))
                isBlinking = false
            }
        }
        .onChange(of: blinkTrigger) { _, _ in
            triggerTapReaction()
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("阿砾，\(mood.spokenName)")
    }

    // MARK: 生命周期

    private func syncBreathing() {
        if isLiving {
            guard !isBreathing else { return }
            withAnimation(.easeInOut(duration: 2.2).repeatForever(autoreverses: true)) {
                isBreathing = true
            }
        } else {
            withAnimation(.easeOut(duration: 0.2)) {
                isBreathing = false
            }
        }
    }

    private func triggerTapReaction() {
        guard animated else { return }
        tapTask?.cancel()
        tapTask = Task { @MainActor in
            isBlinking = true
            if !reduceMotion {
                withAnimation(.easeOut(duration: 0.1)) { isBouncing = true }
            }
            try? await Task.sleep(for: .milliseconds(120))
            guard !Task.isCancelled else { return }
            isBlinking = false
            if !reduceMotion {
                withAnimation(.easeOut(duration: 0.18)) { isBouncing = false }
            }
        }
    }

    // MARK: 画

    private func draw(context: inout GraphicsContext, size canvasSize: CGSize, blink: Double) {
        let w = canvasSize.width
        let h = canvasSize.height
        let lineWidth = max(1.5, w * 0.028)

        // ── 身体：一块不对称的圆角鹅卵石 ──────────────────────
        var body = Path()
        body.move(to: CGPoint(x: w * 0.12, y: h * 0.62))
        body.addCurve(
            to: CGPoint(x: w * 0.48, y: h * 0.10),
            control1: CGPoint(x: w * 0.10, y: h * 0.28),
            control2: CGPoint(x: w * 0.24, y: h * 0.12)
        )
        body.addCurve(
            to: CGPoint(x: w * 0.90, y: h * 0.50),
            control1: CGPoint(x: w * 0.74, y: h * 0.08),
            control2: CGPoint(x: w * 0.92, y: h * 0.26)
        )
        body.addCurve(
            to: CGPoint(x: w * 0.50, y: h * 0.92),
            control1: CGPoint(x: w * 0.88, y: h * 0.80),
            control2: CGPoint(x: w * 0.72, y: h * 0.92)
        )
        body.addCurve(
            to: CGPoint(x: w * 0.12, y: h * 0.62),
            control1: CGPoint(x: w * 0.28, y: h * 0.92),
            control2: CGPoint(x: w * 0.14, y: h * 0.84)
        )
        body.closeSubpath()

        context.fill(body, with: .color(bodyColor))
        context.stroke(
            body,
            with: .color(lineColor),
            style: StrokeStyle(lineWidth: lineWidth, lineCap: .round, lineJoin: .round)
        )

        // ── 头顶三道生长纹 ─────────────────────────────────
        if showsStriations {
            var stripes = Path()
            stripes.move(to: CGPoint(x: w * 0.34, y: h * 0.24))
            stripes.addQuadCurve(to: CGPoint(x: w * 0.52, y: h * 0.15), control: CGPoint(x: w * 0.42, y: h * 0.14))
            stripes.move(to: CGPoint(x: w * 0.40, y: h * 0.32))
            stripes.addQuadCurve(to: CGPoint(x: w * 0.60, y: h * 0.22), control: CGPoint(x: w * 0.50, y: h * 0.21))
            stripes.move(to: CGPoint(x: w * 0.46, y: h * 0.41))
            stripes.addQuadCurve(to: CGPoint(x: w * 0.68, y: h * 0.30), control: CGPoint(x: w * 0.57, y: h * 0.29))
            context.stroke(
                stripes,
                with: .color(lineColor.opacity(0.55)),
                style: StrokeStyle(lineWidth: lineWidth * 0.7, lineCap: .round)
            )
        }

        drawFace(context: &context, w: w, h: h, lineWidth: lineWidth, blink: blink)

        // ── 朱砂小印（石头「出生」的那点） ────────────────────
        let seal = CGRect(x: w * 0.80, y: h * 0.74, width: w * 0.10, height: w * 0.10)
        context.fill(Path(ellipseIn: seal), with: .color(Palette.seal.opacity(0.85)))
    }

    private func drawFace(context: inout GraphicsContext, w: CGFloat, h: CGFloat, lineWidth: CGFloat, blink: Double) {
        switch mood {
        case .calm:      drawCalm(&context, w, h, lineWidth, blink)
        case .thinking:  drawThinking(&context, w, h, lineWidth, blink)
        case .giggle:    drawGiggle(&context, w, h, lineWidth, blink)
        case .cheer:     drawCheer(&context, w, h, lineWidth, blink)
        case .sleepy:    drawSleepy(&context, w, h, lineWidth)
        }
    }

    // MARK: 五张脸

    private func drawCalm(_ c: inout GraphicsContext, _ w: CGFloat, _ h: CGFloat, _ lw: CGFloat, _ blink: Double) {
        drawDotEyes(&c, w, h, blink)
        var brow = Path()
        brow.move(to: CGPoint(x: w * 0.32, y: h * 0.38))
        brow.addQuadCurve(to: CGPoint(x: w * 0.44, y: h * 0.37), control: CGPoint(x: w * 0.38, y: h * 0.34))
        brow.move(to: CGPoint(x: w * 0.58, y: h * 0.36))
        brow.addQuadCurve(to: CGPoint(x: w * 0.72, y: h * 0.36), control: CGPoint(x: w * 0.65, y: h * 0.33))
        strokeBrows(&c, brow, lw)

        var mouth = Path()
        mouth.move(to: CGPoint(x: w * 0.46, y: h * 0.68))
        mouth.addQuadCurve(to: CGPoint(x: w * 0.56, y: h * 0.67), control: CGPoint(x: w * 0.51, y: h * 0.71))
        strokeMouth(&c, mouth, lw)
    }

    private func drawThinking(_ c: inout GraphicsContext, _ w: CGFloat, _ h: CGFloat, _ lw: CGFloat, _ blink: Double) {
        // 眼睛略往上瞟：点上移一丁点
        drawDotEyes(&c, w, h, blink, liftY: -h * 0.026)
        // 一高一低且内端低的眉 = 在想事
        var brow = Path()
        brow.move(to: CGPoint(x: w * 0.30, y: h * 0.35))
        brow.addQuadCurve(to: CGPoint(x: w * 0.46, y: h * 0.40), control: CGPoint(x: w * 0.39, y: h * 0.31))
        brow.move(to: CGPoint(x: w * 0.74, y: h * 0.33))
        brow.addQuadCurve(to: CGPoint(x: w * 0.58, y: h * 0.40), control: CGPoint(x: w * 0.66, y: h * 0.29))
        strokeBrows(&c, brow, lw)

        // 小嘴抿成一短横
        var mouth = Path()
        mouth.move(to: CGPoint(x: w * 0.47, y: h * 0.68))
        mouth.addQuadCurve(to: CGPoint(x: w * 0.55, y: h * 0.68), control: CGPoint(x: w * 0.51, y: h * 0.665))
        strokeMouth(&c, mouth, lw)
    }

    private func drawGiggle(_ c: inout GraphicsContext, _ w: CGFloat, _ h: CGFloat, _ lw: CGFloat, _ blink: Double) {
        // 眼弯成月牙（麦萌弧）
        var eyes = Path()
        eyes.move(to: CGPoint(x: w * 0.335, y: h * 0.495))
        eyes.addQuadCurve(to: CGPoint(x: w * 0.435, y: h * 0.495), control: CGPoint(x: w * 0.385, y: h * 0.425))
        eyes.move(to: CGPoint(x: w * 0.615, y: h * 0.495))
        eyes.addQuadCurve(to: CGPoint(x: w * 0.735, y: h * 0.495), control: CGPoint(x: w * 0.675, y: h * 0.415))
        c.stroke(eyes, with: .color(faceColor), style: StrokeStyle(lineWidth: lw * 0.95, lineCap: .round))

        // 眉毛飞起一点
        var brow = Path()
        brow.move(to: CGPoint(x: w * 0.32, y: h * 0.335))
        brow.addQuadCurve(to: CGPoint(x: w * 0.44, y: h * 0.325), control: CGPoint(x: w * 0.38, y: h * 0.30))
        brow.move(to: CGPoint(x: w * 0.60, y: h * 0.325))
        brow.addQuadCurve(to: CGPoint(x: w * 0.73, y: h * 0.33), control: CGPoint(x: w * 0.67, y: h * 0.30))
        strokeBrows(&c, brow, lw)

        // 嘴咧开一小口
        var mouth = Path()
        mouth.move(to: CGPoint(x: w * 0.43, y: h * 0.645))
        mouth.addQuadCurve(to: CGPoint(x: w * 0.60, y: h * 0.645), control: CGPoint(x: w * 0.515, y: h * 0.755))
        mouth.closeSubpath()
        c.fill(mouth, with: .color(faceColor.opacity(0.20)))
        c.stroke(mouth, with: .color(faceColor), style: StrokeStyle(lineWidth: lw * 0.8, lineCap: .round, lineJoin: .round))

        // 两团羞红
        let leftBlush = CGRect(x: w * 0.245, y: h * 0.585, width: w * 0.115, height: h * 0.055)
        let rightBlush = CGRect(x: w * 0.675, y: h * 0.565, width: w * 0.12, height: h * 0.055)
        c.fill(Path(ellipseIn: leftBlush), with: .color(Palette.seal.opacity(0.20)))
        c.fill(Path(ellipseIn: rightBlush), with: .color(Palette.seal.opacity(0.20)))
    }

    private func drawCheer(_ c: inout GraphicsContext, _ w: CGFloat, _ h: CGFloat, _ lw: CGFloat, _ blink: Double) {
        drawDotEyes(&c, w, h, blink, liftY: -h * 0.008)
        // 眉毛上挑
        var brow = Path()
        brow.move(to: CGPoint(x: w * 0.31, y: h * 0.375))
        brow.addQuadCurve(to: CGPoint(x: w * 0.44, y: h * 0.315), control: CGPoint(x: w * 0.37, y: h * 0.30))
        brow.move(to: CGPoint(x: w * 0.59, y: h * 0.308))
        brow.addQuadCurve(to: CGPoint(x: w * 0.725, y: h * 0.372), control: CGPoint(x: w * 0.67, y: h * 0.295))
        strokeBrows(&c, brow, lw)

        // 张开的嘴（圆一点，像在喊「行」）
        let mouth = CGRect(x: w * 0.465, y: h * 0.625, width: w * 0.14, height: h * 0.115)
        c.fill(Path(ellipseIn: mouth), with: .color(faceColor.opacity(0.16)))
        c.stroke(Path(ellipseIn: mouth), with: .color(faceColor), style: StrokeStyle(lineWidth: lw * 0.8, lineCap: .round, lineJoin: .round))

        // 头顶两道小劲气（短斜线，留出顶部余量避免小尺寸裁切）
        var sparks = Path()
        sparks.move(to: CGPoint(x: w * 0.70, y: h * 0.145))
        sparks.addLine(to: CGPoint(x: w * 0.77, y: h * 0.08))
        sparks.move(to: CGPoint(x: w * 0.79, y: h * 0.165))
        sparks.addLine(to: CGPoint(x: w * 0.90, y: h * 0.12))
        c.stroke(sparks, with: .color(Palette.seal.opacity(0.75)), style: StrokeStyle(lineWidth: lw * 0.75, lineCap: .round))
    }

    private func drawSleepy(_ c: inout GraphicsContext, _ w: CGFloat, _ h: CGFloat, _ lw: CGFloat) {
        // 眼睛：两条短线（闭着）
        var eyes = Path()
        eyes.move(to: CGPoint(x: w * 0.33, y: h * 0.50))
        eyes.addQuadCurve(to: CGPoint(x: w * 0.44, y: h * 0.50), control: CGPoint(x: w * 0.385, y: h * 0.535))
        eyes.move(to: CGPoint(x: w * 0.61, y: h * 0.495))
        eyes.addQuadCurve(to: CGPoint(x: w * 0.73, y: h * 0.495), control: CGPoint(x: w * 0.67, y: h * 0.53))
        c.stroke(eyes, with: .color(faceColor), style: StrokeStyle(lineWidth: lw * 0.9, lineCap: .round))

        // 眉：无精打采地平着
        var brow = Path()
        brow.move(to: CGPoint(x: w * 0.33, y: h * 0.395))
        brow.addQuadCurve(to: CGPoint(x: w * 0.45, y: h * 0.40), control: CGPoint(x: w * 0.39, y: h * 0.395))
        brow.move(to: CGPoint(x: w * 0.60, y: h * 0.40))
        brow.addQuadCurve(to: CGPoint(x: w * 0.72, y: h * 0.405), control: CGPoint(x: w * 0.66, y: h * 0.40))
        strokeBrows(&c, brow, lw, opacity: 0.7)

        // 小嘴：一点
        let mouth = CGRect(x: w * 0.495, y: h * 0.675, width: w * 0.055, height: h * 0.045)
        c.fill(Path(ellipseIn: mouth), with: .color(faceColor.opacity(0.75)))

        // 头顶小 z 字（两个，一大一小，留出顶部余量避免小尺寸裁切）
        for (index, rect) in [
            CGRect(x: w * 0.66, y: h * 0.065, width: w * 0.12, height: h * 0.095),
            CGRect(x: w * 0.79, y: h * 0.04, width: w * 0.08, height: h * 0.065)
        ].enumerated() {
            var z = Path()
            z.move(to: CGPoint(x: rect.minX, y: rect.minY))
            z.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
            z.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
            z.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
            c.stroke(
                z,
                with: .color(faceColor.opacity(index == 0 ? 0.65 : 0.45)),
                style: StrokeStyle(lineWidth: lw * 0.7, lineCap: .round, lineJoin: .round)
            )
        }
    }

    // MARK: 共用零件

    /// 两颗不齐的小点眼睛；blink > 0 时压成一条短横（闭眼）。
    private func drawDotEyes(_ c: inout GraphicsContext, _ w: CGFloat, _ h: CGFloat, _ blink: Double, liftY: CGFloat = 0) {
        if blink > 0.5 {
            var line = Path()
            line.move(to: CGPoint(x: w * 0.335, y: h * 0.50 + liftY))
            line.addLine(to: CGPoint(x: w * 0.44, y: h * 0.50 + liftY))
            line.move(to: CGPoint(x: w * 0.615, y: h * 0.49 + liftY))
            line.addLine(to: CGPoint(x: w * 0.735, y: h * 0.49 + liftY))
            c.stroke(line, with: .color(faceColor), style: StrokeStyle(lineWidth: max(1.2, w * 0.026), lineCap: .round))
            return
        }
        let leftEye = CGRect(x: w * 0.36, y: h * 0.46 + liftY, width: w * 0.065, height: h * 0.08)
        let rightEye = CGRect(x: w * 0.62, y: h * 0.44 + liftY, width: w * 0.075, height: h * 0.09)
        c.fill(Path(ellipseIn: leftEye), with: .color(faceColor))
        c.fill(Path(ellipseIn: rightEye), with: .color(faceColor))
    }

    private func strokeBrows(_ c: inout GraphicsContext, _ path: Path, _ lw: CGFloat, opacity: Double = 1) {
        c.stroke(path, with: .color(faceColor.opacity(opacity)), style: StrokeStyle(lineWidth: lw * 0.85, lineCap: .round))
    }

    private func strokeMouth(_ c: inout GraphicsContext, _ path: Path, _ lw: CGFloat) {
        c.stroke(path, with: .color(faceColor), style: StrokeStyle(lineWidth: lw * 0.8, lineCap: .round))
    }
}

// MARK: - 轻点阿砾时说的话

/// 阿砾的口头禅：轻点一下随机说一句，不重复上一句。
public enum AliyiVoice {

    public static let lines: [String] = [
        "嗯，我在。",
        "今天的石头，捡一块就够。",
        "别急，急也没用，我试过。",
        "你来了就好。",
        "我先睡一会儿，你慢慢看。",
        "这块石头有点凉，对吧。",
        "话不多，但都是真的。",
        "明天的事，明天再捡。"
    ]

    /// 挑一句，避开上一次说过的。
    public static func nextLine(after previous: String?) -> String {
        let pool = lines.filter { $0 != previous }
        return pool.randomElement() ?? lines[0]
    }
}

// MARK: - 预览

#Preview("阿砾的五张脸") {
    ScrollView {
        VStack(spacing: 24) {
            ForEach(AliyiMood.allCases) { mood in
                HStack(spacing: 20) {
                    Aliyi(size: 120, mood: mood, animated: false)
                    Text(mood.spokenName)
                        .font(TypeStyle.body)
                }
            }
        }
        .padding(32)
    }
    .background(Palette.paper)
}
