//
//  Aliyi.swift
//
//  吉祥物「阿砾」——一组天然禅意手绘叠石（Cairn Pebbles）。
//  全部用 SwiftUI 的 Canvas 手绘矢量，不依赖任何图片文件，深浅纸面都清晰。
//  克制极简、绝不拟人化（无五官），仅以三块有机河卵石的错落平衡、
//  双笔铅笔轮廓、斜线排线阴影、石旁小草芽与呼吸微光传达安静陪伴感。
//
//  五种气韵（AliyiMood）：
//   · calm      淡定：三石安稳叠落，石旁一株嫩芽，右上角一颗静谧微光轻闪
//   · thinking  思考：中石与顶石微倾寻衡，顶石上方浮起三颗渐升微光点
//   · giggle    偷乐：顶上碎石轻快微浮，双叶嫩芽舒展，两颗小星芒一明一暗
//   · cheer     鼓劲：叠石挺拔轻扬，顶石上方绽放三道温暖手绘微芒
//   · sleepy    犯困：三石低落紧偎入暮，右上方浮现一弯极细手绘新月与微星
//
//  微动画（全部克制，遵循 Reduce Motion 与前后台生命周期）：
//   · 呼吸：整体 1.0 ↔ 1.02 的极慢舒展起伏，约 6.0 秒一个沉静周期（放慢约 35%）
//   · 微光脉冲：每 3.8~6.8 秒随机轻闪一次（isBlinking 控制微光亮度脉冲）
//   · 轻点：温柔轻压回弹 + 舒缓弹性微晃（-3.8° → +2.1° → 0°）+ 微光柔和点亮
//

import SwiftUI

// MARK: - 气韵（非拟人叠石姿态与氛围）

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

// MARK: - 阿砾本体（天然禅意叠石）

@MainActor
public struct Aliyi: View {

    public var size: CGFloat
    public var mood: AliyiMood
    public var lineColor: Color
    /// 气氛微光与点缀线条颜色（默认与主描边色一致）。
    public var faceColor: Color
    public var bodyColor: Color
    public var showsStriations: Bool
    /// 是否需要微动画（列表或静态导出里关掉，省电）。
    public var animated: Bool
    /// 外部轻点计数：每次递增触发一次弹性微晃与微光闪烁。
    public var blinkTrigger: Int

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    /// 微光闪烁脉冲布尔状态（亮 → 停 → 柔，用于石顶星芒与氛围光呼吸）。
    @State private var isBlinking = false
    @State private var isBreathing = false
    @State private var isBouncing = false
    @State private var wobbleDegrees: Double = 0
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

    /// 微光脉冲强度：0 = 柔亮常驻，1 = 闪烁峰值。
    private var glowPulse: Double {
        isBlinking ? 1.0 : 0.0
    }

    public var body: some View {
        Canvas { context, canvasSize in
            drawCairn(context: &context, size: canvasSize, pulse: glowPulse)
        }
        .frame(width: size, height: size * 0.86)
        .scaleEffect(
            x: isBouncing ? 1.04 : (isBreathing ? 1.012 : 1.0),
            y: isBouncing ? 0.92 : (isBreathing ? 1.022 : 1.0),
            anchor: .bottom
        )
        .offset(y: isBreathing && !isBouncing ? -size * 0.012 : 0)
        .rotationEffect(.degrees(wobbleDegrees), anchor: .bottom)
        .onAppear { syncBreathing() }
        .onDisappear {
            tapTask?.cancel()
            tapTask = nil
            isBlinking = false
            isBouncing = false
            isBreathing = false
            wobbleDegrees = 0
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
                let wait = Double.random(in: 3.8...6.8)
                try? await Task.sleep(for: .seconds(wait))
                guard !Task.isCancelled else { break }
                isBlinking = true
                try? await Task.sleep(for: .milliseconds(320))
                isBlinking = false
            }
        }
        .onChange(of: blinkTrigger) { _, _ in
            triggerTapReaction()
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("阿砾叠石，\(mood.spokenName)")
    }

    // MARK: - 生命周期与交互微动效

    private func syncBreathing() {
        if isLiving {
            guard !isBreathing else { return }
            // 放慢约 35%（单程 3.0s，完整一次呼吸约 6.0s），让叠石更沉静从容
            withAnimation(.easeInOut(duration: 3.0).repeatForever(autoreverses: true)) {
                isBreathing = true
            }
        } else {
            withAnimation(.easeOut(duration: 0.35)) {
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
                withAnimation(.easeOut(duration: 0.14)) {
                    isBouncing = true
                    wobbleDegrees = -3.8
                }
            }
            try? await Task.sleep(for: .milliseconds(150))
            guard !Task.isCancelled else { return }
            if !reduceMotion {
                withAnimation(.spring(response: 0.56, dampingFraction: 0.72)) {
                    isBouncing = false
                    wobbleDegrees = 2.1
                }
            }
            try? await Task.sleep(for: .milliseconds(220))
            guard !Task.isCancelled else { return }
            isBlinking = false
            if !reduceMotion {
                withAnimation(.spring(response: 0.65, dampingFraction: 0.78)) {
                    wobbleDegrees = 0
                }
            }
        }
    }

    // MARK: - 禅意叠石绘制

    private struct CairnPosture {
        let midOffset: CGPoint
        let midTilt: CGFloat
        let topOffset: CGPoint
        let topTilt: CGFloat
        let baseSquash: CGFloat
    }

    private var posture: CairnPosture {
        switch mood {
        case .calm:
            return CairnPosture(
                midOffset: CGPoint(x: -0.015, y: 0.0),
                midTilt: -4.2,
                topOffset: CGPoint(x: 0.018, y: 0.0),
                topTilt: 4.5,
                baseSquash: 1.0
            )
        case .thinking:
            return CairnPosture(
                midOffset: CGPoint(x: -0.032, y: -0.006),
                midTilt: -7.5,
                topOffset: CGPoint(x: -0.014, y: -0.012),
                topTilt: 8.0,
                baseSquash: 1.0
            )
        case .giggle:
            return CairnPosture(
                midOffset: CGPoint(x: 0.012, y: -0.014),
                midTilt: 3.6,
                topOffset: CGPoint(x: -0.008, y: -0.042),
                topTilt: -7.2,
                baseSquash: 0.98
            )
        case .cheer:
            return CairnPosture(
                midOffset: CGPoint(x: 0.006, y: -0.018),
                midTilt: -2.0,
                topOffset: CGPoint(x: 0.010, y: -0.036),
                topTilt: 2.5,
                baseSquash: 1.04
            )
        case .sleepy:
            return CairnPosture(
                midOffset: CGPoint(x: -0.012, y: 0.022),
                midTilt: -2.2,
                topOffset: CGPoint(x: 0.014, y: 0.042),
                topTilt: 2.0,
                baseSquash: 0.92
            )
        }
    }

    private func drawCairn(context: inout GraphicsContext, size canvasSize: CGSize, pulse: Double) {
        let w = canvasSize.width
        let h = canvasSize.height
        let lw = max(1.35, w * 0.028)
        let p = posture

        // 1. 底部手绘托线（极轻铅笔地面笔触）
        drawGroundSketch(&context, w: w, h: h, lw: lw)

        // 2. 石旁小草芽（贴靠大鹅卵石左下方，随气韵轻柔舒展）
        drawSideSprout(&context, w: w, h: h, lw: lw)

        // 3. 底部大鹅卵石（稳重扁圆，双笔轮廓 + 生长石纹 + 右下斜线排线）
        let baseCenter = CGPoint(x: w * 0.515, y: h * 0.725)
        let baseRx = w * 0.325
        let baseRy = h * 0.168 * p.baseSquash
        drawPebble(
            &context,
            center: baseCenter,
            rx: baseRx,
            ry: baseRy,
            tiltDegrees: -1.6,
            seed: 0.5,
            lw: lw,
            washOpacity: 1.0,
            hatchCount: 4,
            drawGrain: showsStriations
        )

        // 4. 中间略斜小石（错落承托，细腻排线阴影）
        let midCenter = CGPoint(
            x: w * (0.505 + p.midOffset.x),
            y: h * (0.478 + p.midOffset.y)
        )
        let midRx = w * 0.215
        let midRy = h * 0.118 * (0.5 + 0.5 * p.baseSquash)
        drawPebble(
            &context,
            center: midCenter,
            rx: midRx,
            ry: midRy,
            tiltDegrees: p.midTilt,
            seed: 2.1,
            lw: lw * 0.94,
            washOpacity: 1.12,
            hatchCount: 3,
            drawGrain: false
        )

        // 5. 顶上迷你碎石（小巧圆润，点睛之笔）
        let topCenter = CGPoint(
            x: w * (0.515 + p.topOffset.x),
            y: h * (0.285 + p.topOffset.y)
        )
        let topRx = w * 0.118
        let topRy = h * 0.084
        drawPebble(
            &context,
            center: topCenter,
            rx: topRx,
            ry: topRy,
            tiltDegrees: p.topTilt,
            seed: 4.3,
            lw: lw * 0.88,
            washOpacity: 1.22,
            hatchCount: 0,
            drawGrain: false,
            drawTopSheen: true
        )

        // 6. 石旁呼吸微光与五种气韵微绘（零五官）
        drawMoodAtmosphere(&context, w: w, h: h, lw: lw, pulse: pulse, topCenter: topCenter)

        // 7. 极小朱砂落款点（落在右下角石边地面，克制如手帐小印）
        let sealSize = max(3.2, w * 0.056)
        let sealRect = CGRect(
            x: w * 0.845,
            y: h * 0.825,
            width: sealSize,
            height: sealSize * 0.94
        )
        context.fill(Path(ellipseIn: sealRect), with: .color(Palette.seal.opacity(0.76)))
    }

    // MARK: - 单块天然河卵石绘制

    private func drawPebble(
        _ c: inout GraphicsContext,
        center: CGPoint,
        rx: CGFloat,
        ry: CGFloat,
        tiltDegrees: CGFloat,
        seed: CGFloat,
        lw: CGFloat,
        washOpacity: Double,
        hatchCount: Int,
        drawGrain: Bool,
        drawTopSheen: Bool = false
    ) {
        let primary = pebblePath(
            center: center,
            rx: rx,
            ry: ry,
            tiltDegrees: tiltDegrees,
            wobble: 0.036,
            seed: seed,
            flatBottom: 0.14,
            asymmetry: seed.truncatingRemainder(dividingBy: 2.0) < 1.0 ? 0.06 : -0.05
        )

        // 柔和石头底色（略留出自然手涂层次）
        c.fill(primary, with: .color(bodyColor.opacity(min(1.0, washOpacity))))

        // 右下弧面细腻铅笔斜线排线阴影
        if hatchCount > 0 {
            drawPebbleHatching(
                &c,
                center: center,
                rx: rx,
                ry: ry,
                tiltDegrees: tiltDegrees,
                count: hatchCount,
                lw: lw
            )
        }

        // 天然石纹（仅底部大石、且受 showsStriations 控制）
        if drawGrain {
            var grain = Path()
            grain.move(to: CGPoint(x: center.x - rx * 0.64, y: center.y - ry * 0.14))
            grain.addQuadCurve(
                to: CGPoint(x: center.x - rx * 0.08, y: center.y - ry * 0.28),
                control: CGPoint(x: center.x - rx * 0.36, y: center.y - ry * 0.42)
            )
            grain.move(to: CGPoint(x: center.x - rx * 0.56, y: center.y + ry * 0.24))
            grain.addQuadCurve(
                to: CGPoint(x: center.x + rx * 0.06, y: center.y + ry * 0.14),
                control: CGPoint(x: center.x - rx * 0.24, y: center.y - ry * 0.02)
            )
            c.stroke(
                grain,
                with: .color(lineColor.opacity(0.36)),
                style: StrokeStyle(lineWidth: lw * 0.54, lineCap: .round)
            )
        }

        // 顶石轻盈高光弧线
        if drawTopSheen {
            var sheen = Path()
            sheen.move(to: CGPoint(x: center.x - rx * 0.44, y: center.y - ry * 0.34))
            sheen.addQuadCurve(
                to: CGPoint(x: center.x + rx * 0.26, y: center.y - ry * 0.42),
                control: CGPoint(x: center.x - rx * 0.08, y: center.y - ry * 0.60)
            )
            c.stroke(
                sheen,
                with: .color(lineColor.opacity(0.32)),
                style: StrokeStyle(lineWidth: lw * 0.5, lineCap: .round)
            )
        }

        // 第二道：轻微错位复描，形成手绘铅笔的「回笔」肌理
        let echo = pebblePath(
            center: CGPoint(x: center.x + lw * 0.36, y: center.y + lw * 0.28),
            rx: rx * 0.985,
            ry: ry * 0.975,
            tiltDegrees: tiltDegrees + 0.9,
            wobble: 0.032,
            seed: seed + 1.45,
            flatBottom: 0.12,
            asymmetry: 0.03
        )
        c.stroke(
            echo,
            with: .color(lineColor.opacity(0.34)),
            style: StrokeStyle(lineWidth: lw * 0.54, lineCap: .round, lineJoin: .round)
        )

        // 第一道：主手绘单线轮廓
        c.stroke(
            primary,
            with: .color(lineColor),
            style: StrokeStyle(lineWidth: lw, lineCap: .round, lineJoin: .round)
        )
    }

    /// 8 顶点解析切线有机河卵石路径：轮廓丰盈圆润，无生硬尖角。
    private func pebblePath(
        center: CGPoint,
        rx: CGFloat,
        ry: CGFloat,
        tiltDegrees: CGFloat,
        wobble: CGFloat,
        seed: CGFloat,
        flatBottom: CGFloat,
        asymmetry: CGFloat
    ) -> Path {
        let count = 8
        let rad = tiltDegrees * .pi / 180.0
        let cosT = cos(rad)
        let sinT = sin(rad)
        let kappa: CGFloat = (4.0 / 3.0) * tan(.pi / CGFloat(2 * count))

        func pointAt(_ theta: CGFloat) -> CGPoint {
            let c = cos(theta)
            let s = sin(theta)
            let modR = 1.0
                + wobble * sin(2.0 * theta + seed * 1.7)
                + wobble * 0.55 * cos(3.0 * theta - seed * 2.1)
            let lx = rx * c * modR * (1.0 + asymmetry * 0.6 * c)
            let plump = 1.0 + 0.28 * (c * c) * (s * s)
            var ly = ry * s * modR * plump
            if s > 0 {
                ly *= (1.0 - flatBottom * s * s)
            }
            return CGPoint(
                x: center.x + lx * cosT - ly * sinT,
                y: center.y + lx * sinT + ly * cosT
            )
        }

        var vertices: [CGPoint] = []
        var tangents: [CGPoint] = []
        vertices.reserveCapacity(count)
        tangents.reserveCapacity(count)

        let eps: CGFloat = 0.002
        for k in 0..<count {
            let theta = (2.0 * .pi * CGFloat(k) / CGFloat(count)) - (.pi * 0.5)
            let pt = pointAt(theta)
            let pPlus = pointAt(theta + eps)
            let pMinus = pointAt(theta - eps)
            let tx = (pPlus.x - pMinus.x) / (2.0 * eps) * kappa
            let ty = (pPlus.y - pMinus.y) / (2.0 * eps) * kappa
            vertices.append(pt)
            tangents.append(CGPoint(x: tx, y: ty))
        }

        var path = Path()
        path.move(to: vertices[0])
        for k in 0..<count {
            let next = (k + 1) % count
            let p0 = vertices[k]
            let p1 = vertices[next]
            let t0 = tangents[k]
            let t1 = tangents[next]
            path.addCurve(
                to: p1,
                control1: CGPoint(x: p0.x + t0.x, y: p0.y + t0.y),
                control2: CGPoint(x: p1.x - t1.x, y: p1.y - t1.y)
            )
        }
        path.closeSubpath()
        return path
    }

    /// 河卵石右下方的细腻铅笔斜线排线阴影。
    private func drawPebbleHatching(
        _ c: inout GraphicsContext,
        center: CGPoint,
        rx: CGFloat,
        ry: CGFloat,
        tiltDegrees: CGFloat,
        count: Int,
        lw: CGFloat
    ) {
        let rad = tiltDegrees * .pi / 180.0
        let cosT = cos(rad)
        let sinT = sin(rad)
        func local(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(
                x: center.x + x * cosT - y * sinT,
                y: center.y + x * sinT + y * cosT
            )
        }

        var hatch = Path()
        for idx in 0..<count {
            let t = CGFloat(idx) / CGFloat(max(1, count - 1))
            let xStart = rx * (0.28 + t * 0.44)
            let yStart = ry * (0.64 - t * 0.14)
            let xEnd = xStart + rx * 0.17
            let yEnd = yStart - ry * (0.56 - t * 0.08)
            hatch.move(to: local(xStart, yStart))
            hatch.addLine(to: local(xEnd, yEnd))
        }
        let shadowAlpha = mood == .sleepy ? 0.28 : 0.22
        c.stroke(
            hatch,
            with: .color(lineColor.opacity(shadowAlpha)),
            style: StrokeStyle(lineWidth: lw * 0.48, lineCap: .round)
        )
    }

    // MARK: - 地面笔触与石旁小草芽

    private func drawGroundSketch(_ c: inout GraphicsContext, w: CGFloat, h: CGFloat, lw: CGFloat) {
        var ground = Path()
        ground.move(to: CGPoint(x: w * 0.18, y: h * 0.905))
        ground.addQuadCurve(
            to: CGPoint(x: w * 0.84, y: h * 0.898),
            control: CGPoint(x: w * 0.51, y: h * 0.922)
        )
        ground.move(to: CGPoint(x: w * 0.30, y: h * 0.946))
        ground.addQuadCurve(
            to: CGPoint(x: w * 0.72, y: h * 0.940),
            control: CGPoint(x: w * 0.51, y: h * 0.955)
        )
        c.stroke(
            ground,
            with: .color(lineColor.opacity(0.28)),
            style: StrokeStyle(lineWidth: lw * 0.56, lineCap: .round)
        )
    }

    private func drawSideSprout(_ c: inout GraphicsContext, w: CGFloat, h: CGFloat, lw: CGFloat) {
        let lift: CGFloat = (mood == .cheer || mood == .giggle) ? -h * 0.025 : (mood == .sleepy ? h * 0.02 : 0)
        let base = CGPoint(x: w * 0.165, y: h * 0.855)
        let tip = CGPoint(x: w * 0.135, y: h * 0.655 + lift)

        var sprout = Path()
        // 轻弯草茎
        sprout.move(to: base)
        sprout.addQuadCurve(to: tip, control: CGPoint(x: w * 0.115, y: h * 0.76))

        // 左侧嫩叶
        let leafLRoot = CGPoint(x: w * 0.130, y: h * 0.725 + lift * 0.5)
        let leafLTip = CGPoint(x: w * 0.075, y: h * 0.645 + lift)
        sprout.move(to: leafLRoot)
        sprout.addQuadCurve(to: leafLTip, control: CGPoint(x: w * 0.068, y: h * 0.705 + lift * 0.6))
        sprout.addQuadCurve(to: leafLRoot, control: CGPoint(x: w * 0.122, y: h * 0.658 + lift * 0.8))

        // 右侧小芽叶
        let leafRRoot = CGPoint(x: w * 0.136, y: h * 0.678 + lift * 0.8)
        let leafRTip = CGPoint(x: w * 0.198, y: h * 0.640 + lift)
        sprout.move(to: leafRRoot)
        sprout.addQuadCurve(to: leafRTip, control: CGPoint(x: w * 0.172, y: h * 0.618 + lift))
        sprout.addQuadCurve(to: leafRRoot, control: CGPoint(x: w * 0.166, y: h * 0.692 + lift * 0.8))

        c.stroke(
            sprout,
            with: .color(lineColor.opacity(0.74)),
            style: StrokeStyle(lineWidth: lw * 0.60, lineCap: .round, lineJoin: .round)
        )
    }

    // MARK: - 五种非拟人氛围微绘（呼吸微光）

    private func drawMoodAtmosphere(
        _ c: inout GraphicsContext,
        w: CGFloat,
        h: CGFloat,
        lw: CGFloat,
        pulse: Double,
        topCenter: CGPoint
    ) {
        let glowAlpha = 0.58 + 0.38 * pulse
        let glowScale = CGFloat(1.0 + 0.16 * pulse)

        switch mood {
        case .calm:
            // 右上方一颗静谧四角微光 + 伴随极细光点
            let starCenter = CGPoint(x: w * 0.74, y: h * 0.175)
            drawFourPointStar(&c, center: starCenter, r: w * 0.062 * glowScale, lw: lw * 0.62, opacity: glowAlpha)
            let dotRect = CGRect(
                x: w * 0.815,
                y: h * 0.245,
                width: max(2.2, w * 0.028),
                height: max(2.2, w * 0.026)
            )
            c.fill(Path(ellipseIn: dotRect), with: .color(faceColor.opacity(0.45 + 0.30 * pulse)))

        case .thinking:
            // 三颗由小到大轻缓上升的手绘思绪光点（零人脸）
            let dots: [(CGFloat, CGFloat, CGFloat, Double)] = [
                (0.66, 0.225, 0.024, 0.45 + 0.25 * pulse),
                (0.715, 0.155, 0.032, 0.60 + 0.30 * pulse),
                (0.785, 0.095, 0.040, 0.72 + 0.25 * pulse),
            ]
            for (dx, dy, dr, op) in dots {
                let r = max(2.0, w * dr * (0.94 + 0.12 * glowScale))
                let rect = CGRect(x: w * dx - r * 0.5, y: h * dy - r * 0.5, width: r, height: r * 0.94)
                c.stroke(
                    Path(ellipseIn: rect),
                    with: .color(faceColor.opacity(op)),
                    style: StrokeStyle(lineWidth: lw * 0.56, lineCap: .round)
                )
            }

        case .giggle:
            // 一大一小两颗欢喜四角手绘星芒
            drawFourPointStar(
                &c,
                center: CGPoint(x: w * 0.745, y: h * 0.155),
                r: w * 0.066 * glowScale,
                lw: lw * 0.62,
                opacity: glowAlpha
            )
            drawFourPointStar(
                &c,
                center: CGPoint(x: w * 0.295, y: h * 0.195),
                r: w * 0.044 * (1.12 - 0.10 * CGFloat(pulse)),
                lw: lw * 0.54,
                opacity: 0.48 + 0.34 * pulse
            )

        case .cheer:
            // 顶石上方三道温暖清朗的手绘微芒（朱砂点睛）
            var rays = Path()
            let originY = topCenter.y - h * 0.11
            rays.move(to: CGPoint(x: w * 0.43, y: originY))
            rays.addLine(to: CGPoint(x: w * 0.38, y: originY - h * 0.095 * glowScale))
            rays.move(to: CGPoint(x: w * 0.525, y: originY - h * 0.02))
            rays.addLine(to: CGPoint(x: w * 0.53, y: originY - h * 0.125 * glowScale))
            rays.move(to: CGPoint(x: w * 0.62, y: originY + h * 0.005))
            rays.addLine(to: CGPoint(x: w * 0.68, y: originY - h * 0.085 * glowScale))
            c.stroke(
                rays,
                with: .color(Palette.seal.opacity(0.64 + 0.28 * pulse)),
                style: StrokeStyle(lineWidth: lw * 0.68, lineCap: .round)
            )

        case .sleepy:
            // 右上方极细手绘弯月与一颗安静微星
            let moonCenter = CGPoint(x: w * 0.755, y: h * 0.18)
            let mr = w * 0.056
            var moon = Path()
            moon.move(to: CGPoint(x: moonCenter.x + mr * 0.28, y: moonCenter.y - mr * 0.92))
            moon.addQuadCurve(
                to: CGPoint(x: moonCenter.x + mr * 0.52, y: moonCenter.y + mr * 0.82),
                control: CGPoint(x: moonCenter.x - mr * 1.05, y: moonCenter.y + mr * 0.04)
            )
            moon.addQuadCurve(
                to: CGPoint(x: moonCenter.x + mr * 0.28, y: moonCenter.y - mr * 0.92),
                control: CGPoint(x: moonCenter.x - mr * 0.22, y: moonCenter.y + mr * 0.06)
            )
            c.stroke(
                moon,
                with: .color(faceColor.opacity(0.55 + 0.25 * pulse)),
                style: StrokeStyle(lineWidth: lw * 0.56, lineCap: .round, lineJoin: .round)
            )
            drawFourPointStar(
                &c,
                center: CGPoint(x: w * 0.835, y: h * 0.125),
                r: w * 0.034 * glowScale,
                lw: lw * 0.48,
                opacity: 0.42 + 0.36 * pulse
            )
        }
    }

    private func drawFourPointStar(
        _ c: inout GraphicsContext,
        center: CGPoint,
        r: CGFloat,
        lw: CGFloat,
        opacity: Double
    ) {
        let top = CGPoint(x: center.x, y: center.y - r)
        let right = CGPoint(x: center.x + r * 0.92, y: center.y)
        let bottom = CGPoint(x: center.x, y: center.y + r)
        let left = CGPoint(x: center.x - r * 0.92, y: center.y)

        var star = Path()
        star.move(to: top)
        star.addQuadCurve(to: right, control: center)
        star.addQuadCurve(to: bottom, control: center)
        star.addQuadCurve(to: left, control: center)
        star.addQuadCurve(to: top, control: center)
        star.closeSubpath()

        c.fill(star, with: .color(faceColor.opacity(opacity * 0.22)))
        c.stroke(
            star,
            with: .color(faceColor.opacity(opacity)),
            style: StrokeStyle(lineWidth: lw, lineCap: .round, lineJoin: .round)
        )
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

#Preview("阿砾禅意叠石 · 五种气韵") {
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
