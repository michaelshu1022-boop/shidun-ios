//
//  FallingPebblesView.swift
//  小石记 · XiaoShiJi
//
//  极轻盈、禅意、真实的「细小石头粒缓缓掉落」物理粒子层。
//  使用 `TimelineView` + `Canvas` 零视图重建绘制 5–6 顶点有机小碎石轮廓，
//  具备缓慢轻重力、柔和飘摆与旋转、底部 88%–95% 区域一次极轻微物理轻弹后淡出，
//  支持静谧环境态（3.5–6s 轻落 1–2 粒）与交互触发态（burstTrigger 递增洒下 7–11 粒）。
//  全程遵循 `accessibilityReduceMotion`、`scenePhase` 后台暂停，且不拦截任何点击与涂鸦手势。
//

import SwiftUI

// MARK: - 飘落小石粒物理粒子层

@MainActor
public struct FallingPebblesView: View {

    public var color: Color
    public var accentColor: Color?
    public var burstTrigger: Int
    public var ambientEnabled: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase

    @State private var engine = FallingPebbleEngine()
    @State private var burstActive: Bool = false
    @State private var burstWatchToken: Int = 0

    public init(
        color: Color,
        accentColor: Color? = nil,
        burstTrigger: Int = 0,
        ambientEnabled: Bool = true
    ) {
        self.color = color
        self.accentColor = accentColor
        self.burstTrigger = burstTrigger
        self.ambientEnabled = ambientEnabled
    }

    private var isPaused: Bool {
        reduceMotion || scenePhase != .active || (!ambientEnabled && !burstActive)
    }

    public var body: some View {
        TimelineView(.animation(paused: isPaused)) { timeline in
            Canvas(rendersAsynchronously: false) { context, size in
                guard !reduceMotion, size.width > 1, size.height > 1 else { return }

                if scenePhase == .active {
                    engine.step(
                        at: timeline.date.timeIntervalSinceReferenceDate,
                        in: size,
                        ambientEnabled: ambientEnabled
                    )
                }

                engine.draw(
                    in: &context,
                    primaryColor: color,
                    accentColor: accentColor
                )
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onChange(of: burstTrigger) { _, _ in
            guard !reduceMotion, scenePhase == .active else { return }
            engine.enqueueBurst(count: Int.random(in: 7...11))
            if !ambientEnabled {
                burstActive = true
                burstWatchToken &+= 1
            }
        }
        .onChange(of: reduceMotion) { _, reduced in
            if reduced {
                engine.reset()
                burstActive = false
            }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active {
                engine.markPaused()
            }
        }
        .onChange(of: ambientEnabled) { _, enabled in
            if enabled {
                engine.scheduleAmbientSoon()
            } else if engine.hasLiveParticles {
                burstActive = true
                burstWatchToken &+= 1
            } else {
                burstActive = false
            }
        }
        .onDisappear {
            engine.markPaused()
        }
        .task(id: burstWatchToken) {
            guard !ambientEnabled, burstActive else { return }
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(450))
                guard !Task.isCancelled else { return }
                if !engine.hasLiveParticles {
                    burstActive = false
                    return
                }
            }
        }
    }
}

// MARK: - 轻重力小石粒物理引擎

@MainActor
private final class FallingPebbleEngine {

    private struct PebbleParticle: Sendable {
        var x: CGFloat
        var y: CGFloat
        var vx: CGFloat
        var vy: CGFloat
        var gravity: CGFloat
        var drag: CGFloat
        var swayAmplitude: CGFloat
        var swayFrequency: CGFloat
        var swayPhase: CGFloat
        var angle: CGFloat
        var angularVelocity: CGFloat
        /// 粒子视觉直径（2.2pt – 5.4pt）。
        var diameter: CGFloat
        /// 5–6 顶点标准化有机碎石轮廓（局部坐标，已含比例缩放）。
        var unitVertices: [CGPoint]
        var isHollow: Bool
        var strokeWidth: CGFloat
        var usesAccent: Bool
        /// 基础克制透明度（0.18 – 0.38）。
        var baseOpacity: Double
        /// 落地轻弹的垂直高度比例（0.88 – 0.95）。
        var floorRatio: CGFloat
        var restitution: CGFloat
        var bounceCount: Int
        var isSettling: Bool
        var settleAge: Double
        var settleDuration: Double
        /// 错峰释放延迟（秒）。
        var delay: Double
        var age: Double
        var maxLifetime: Double
    }

    private var particles: [PebbleParticle] = []
    private var lastTimestamp: TimeInterval?
    private var nextAmbientCountdown: Double = Double.random(in: 0.9...1.8)
    private var pendingBurstCounts: [Int] = []

    private let maxParticleCount: Int = 38

    var hasLiveParticles: Bool {
        !particles.isEmpty || !pendingBurstCounts.isEmpty
    }

    func markPaused() {
        lastTimestamp = nil
    }

    func reset() {
        particles.removeAll(keepingCapacity: false)
        pendingBurstCounts.removeAll(keepingCapacity: false)
        lastTimestamp = nil
        nextAmbientCountdown = Double.random(in: 0.9...1.8)
    }

    func scheduleAmbientSoon() {
        nextAmbientCountdown = min(nextAmbientCountdown, Double.random(in: 0.8...1.6))
    }

    func enqueueBurst(count: Int) {
        pendingBurstCounts.append(max(1, count))
    }

    func step(at timestamp: TimeInterval, in size: CGSize, ambientEnabled: Bool) {
        let dt: Double
        if let last = lastTimestamp {
            let raw = timestamp - last
            // 限制单步时长，避免切回前台或偶发掉帧时粒子瞬间跳变
            dt = raw > 0 ? min(raw, 1.0 / 20.0) : 0
        } else {
            dt = 0
        }
        lastTimestamp = timestamp

        // 1. 消费待释放的触发批次（burstTrigger）
        if !pendingBurstCounts.isEmpty {
            let batches = pendingBurstCounts
            pendingBurstCounts.removeAll(keepingCapacity: true)
            for count in batches {
                spawnBurst(count: count, in: size)
            }
        }

        // 2. 静谧环境态：每 3.5–6.0 秒轻柔掉落 1–2 粒细石
        if ambientEnabled {
            nextAmbientCountdown -= dt
            if nextAmbientCountdown <= 0 {
                let count = Double.random(in: 0...1) < 0.42 ? 2 : 1
                spawnAmbient(count: count, in: size)
                nextAmbientCountdown = Double.random(in: 3.5...6.0)
            }
        }

        guard dt > 0, !particles.isEmpty else { return }

        let dtCG = CGFloat(dt)
        let width = size.width
        let height = size.height

        var index = particles.count - 1
        while index >= 0 {
            var p = particles[index]

            if p.delay > 0 {
                p.delay -= dt
                particles[index] = p
                index -= 1
                continue
            }

            p.age += dt
            let floorY = height * p.floorRatio

            if p.isSettling {
                // 落地后的极轻微滚动衰减与柔和淡出
                let rollDamp = max(0, 1.0 - 4.8 * dtCG)
                p.vx *= rollDamp
                p.angularVelocity *= max(0, 1.0 - 5.2 * dtCG)
                p.x += p.vx * dtCG
                p.y = floorY
                p.angle += p.angularVelocity * dtCG
                p.settleAge += dt

                if p.settleAge >= p.settleDuration || p.age >= p.maxLifetime {
                    particles.remove(at: index)
                } else {
                    particles[index] = p
                }
                index -= 1
                continue
            }

            // 轻重力加速 + 温柔空气阻力（避免生硬直坠）
            p.vy += p.gravity * dtCG
            let verticalDamp = max(0, 1.0 - p.drag * dtCG)
            let horizontalDamp = max(0, 1.0 - (p.drag * 1.35) * dtCG)
            p.vy *= verticalDamp
            p.vx *= horizontalDamp

            // 空中极轻柔的微风水平飘摆（首次落地轻弹后停止）
            let swayVx: CGFloat
            if p.bounceCount == 0 {
                swayVx = sin(CGFloat(p.age) * p.swayFrequency + p.swayPhase) * p.swayAmplitude
            } else {
                swayVx = 0
            }

            p.x += (p.vx + swayVx) * dtCG
            p.y += p.vy * dtCG
            p.angle += p.angularVelocity * dtCG

            // 底部 88%–95% 区域触发一次极微小的物理轻弹（bounce damping）
            if p.y >= floorY {
                p.y = floorY
                if p.bounceCount == 0 && p.vy > 14 {
                    let bounceSpeed = min(44, p.vy * p.restitution)
                    p.vy = -bounceSpeed
                    p.vx *= 0.56
                    p.angularVelocity = p.angularVelocity * 0.45 + p.vx * 0.04
                    p.bounceCount = 1
                } else {
                    p.vy = 0
                    p.isSettling = true
                }
            }

            // 越界或超时自然清理
            if p.x < -28 || p.x > width + 28 || p.age >= p.maxLifetime {
                particles.remove(at: index)
            } else {
                particles[index] = p
            }
            index -= 1
        }
    }

    func draw(
        in context: inout GraphicsContext,
        primaryColor: Color,
        accentColor: Color?
    ) {
        guard !particles.isEmpty else { return }

        for p in particles {
            guard p.delay <= 0 else { continue }
            let alpha = currentOpacity(for: p)
            guard alpha > 0.004 else { continue }

            let baseColor: Color
            let effectiveAlpha: Double
            if p.usesAccent, let accentColor {
                baseColor = accentColor
                effectiveAlpha = alpha * 0.90
            } else {
                baseColor = primaryColor
                effectiveAlpha = alpha
            }

            let path = pebblePath(for: p)

            if p.isHollow {
                // 极淡内填 + 细手绘描边，在深浅十套纸面上都清透细腻
                context.fill(path, with: .color(baseColor.opacity(effectiveAlpha * 0.16)))
                context.stroke(
                    path,
                    with: .color(baseColor.opacity(min(0.46, effectiveAlpha * 1.08))),
                    style: StrokeStyle(
                        lineWidth: p.strokeWidth,
                        lineCap: .round,
                        lineJoin: .round
                    )
                )
            } else {
                context.fill(path, with: .color(baseColor.opacity(effectiveAlpha)))
            }
        }
    }

    // MARK: - 粒子生成

    private func spawnAmbient(count: Int, in size: CGSize) {
        let heightScale = max(0.75, min(1.22, size.height / 780.0))
        for i in 0..<count {
            let stagger = i == 0 ? 0.0 : Double.random(in: 0.28...0.76)
            let x = size.width * CGFloat.random(in: 0.08...0.92)
            let y = CGFloat.random(in: -6...10)
            let particle = makeParticle(
                x: x,
                y: y,
                vx: CGFloat.random(in: -8...8),
                vy: CGFloat.random(in: 12...26) * heightScale,
                gravity: CGFloat.random(in: 32...48) * heightScale,
                delay: stagger,
                isBurst: false
            )
            appendParticle(particle)
        }
    }

    private func spawnBurst(count: Int, in size: CGSize) {
        let heightScale = max(0.75, min(1.22, size.height / 780.0))
        // 选取 2 处温和落点偏心，让 7–11 粒碎石错落自然，而非机械均匀平铺
        let pocketA = CGFloat.random(in: 0.18...0.48)
        let pocketB = CGFloat.random(in: 0.52...0.84)

        for i in 0..<count {
            let useUniform = i % 3 == 0
            let anchorX: CGFloat
            if useUniform {
                anchorX = CGFloat.random(in: 0.08...0.92)
            } else {
                let pocket = (i % 2 == 0) ? pocketA : pocketB
                anchorX = max(0.06, min(0.94, pocket + CGFloat.random(in: -0.18...0.18)))
            }

            let x = size.width * anchorX
            let y = CGFloat.random(in: -8...14)
            let stagger = Double(i) * 0.045 + Double.random(in: 0.0...0.24)

            let particle = makeParticle(
                x: x,
                y: y,
                vx: CGFloat.random(in: -22...22),
                vy: CGFloat.random(in: 18...44) * heightScale,
                gravity: CGFloat.random(in: 36...54) * heightScale,
                delay: stagger,
                isBurst: true
            )
            appendParticle(particle)
        }
    }

    private func makeParticle(
        x: CGFloat,
        y: CGFloat,
        vx: CGFloat,
        vy: CGFloat,
        gravity: CGFloat,
        delay: Double,
        isBurst: Bool
    ) -> PebbleParticle {
        let diameter = CGFloat.random(in: 2.2...5.4)
        let vertexCount = Int.random(in: 5...6)
        let vertices = makeOrganicVertices(count: vertexCount)
        let isHollow = Double.random(in: 0...1) < 0.36
        let usesAccent = Double.random(in: 0...1) < 0.18
        let baseOpacity = isBurst
            ? Double.random(in: 0.21...0.38)
            : Double.random(in: 0.18...0.33)

        return PebbleParticle(
            x: x,
            y: y,
            vx: vx,
            vy: vy,
            gravity: gravity,
            drag: CGFloat.random(in: 0.24...0.36),
            swayAmplitude: CGFloat.random(in: 5...13),
            swayFrequency: CGFloat.random(in: 0.65...1.25),
            swayPhase: CGFloat.random(in: 0...(2.0 * .pi)),
            angle: CGFloat.random(in: 0...(2.0 * .pi)),
            angularVelocity: CGFloat.random(in: -2.2...2.2),
            diameter: diameter,
            unitVertices: vertices,
            isHollow: isHollow,
            strokeWidth: CGFloat.random(in: 0.85...1.12),
            usesAccent: usesAccent,
            baseOpacity: baseOpacity,
            floorRatio: CGFloat.random(in: 0.88...0.95),
            restitution: CGFloat.random(in: 0.18...0.28),
            bounceCount: 0,
            isSettling: false,
            settleAge: 0,
            settleDuration: Double.random(in: 0.88...1.28),
            delay: delay,
            age: 0,
            maxLifetime: 16.0
        )
    }

    private func appendParticle(_ particle: PebbleParticle) {
        if particles.count >= maxParticleCount {
            if let settlingIndex = particles.firstIndex(where: { $0.isSettling }) {
                particles.remove(at: settlingIndex)
            } else {
                particles.removeFirst()
            }
        }
        particles.append(particle)
    }

    // MARK: - 5–6 顶点天然有机小石轮廓

    private func makeOrganicVertices(count: Int) -> [CGPoint] {
        let aspectX = CGFloat.random(in: 0.84...1.24)
        let aspectY = CGFloat.random(in: 0.72...1.06)
        var points: [CGPoint] = []
        points.reserveCapacity(count)

        let step = (2.0 * .pi) / CGFloat(count)
        for i in 0..<count {
            let theta = step * CGFloat(i) + CGFloat.random(in: -0.22...0.22)
            let radius = CGFloat.random(in: 0.74...1.14)
            points.append(
                CGPoint(
                    x: cos(theta) * radius * aspectX,
                    y: sin(theta) * radius * aspectY
                )
            )
        }
        return points
    }

    private func pebblePath(for particle: PebbleParticle) -> Path {
        let verts = particle.unitVertices
        let count = verts.count
        guard count >= 3 else { return Path() }

        let radius = particle.diameter * 0.5
        let cosA = cos(particle.angle)
        let sinA = sin(particle.angle)
        let cx = particle.x
        let cy = particle.y

        func worldPoint(_ u: CGPoint) -> CGPoint {
            let lx = u.x * radius
            let ly = u.y * radius
            return CGPoint(
                x: cx + lx * cosA - ly * sinA,
                y: cy + lx * sinA + ly * cosA
            )
        }

        // 用中点二次贝塞尔连接 5–6 个有机顶点，形成天然圆润的细碎河卵石轮廓
        var transformed: [CGPoint] = []
        transformed.reserveCapacity(count)
        for v in verts {
            transformed.append(worldPoint(v))
        }

        let last = transformed[count - 1]
        let first = transformed[0]
        let startMid = CGPoint(x: (last.x + first.x) * 0.5, y: (last.y + first.y) * 0.5)

        var path = Path()
        path.move(to: startMid)
        for i in 0..<count {
            let curr = transformed[i]
            let next = transformed[(i + 1) % count]
            let mid = CGPoint(x: (curr.x + next.x) * 0.5, y: (curr.y + next.y) * 0.5)
            path.addQuadCurve(to: mid, control: curr)
        }
        path.closeSubpath()
        return path
    }

    // MARK: - 柔和透明度包络

    private func currentOpacity(for particle: PebbleParticle) -> Double {
        let fadeIn = smoothstep(min(1.0, particle.age / 0.44))
        let fadeOut: Double
        if particle.isSettling {
            let t = min(1.0, particle.settleAge / max(0.1, particle.settleDuration))
            fadeOut = 1.0 - smoothstep(t)
        } else {
            fadeOut = 1.0
        }
        return particle.baseOpacity * fadeIn * fadeOut
    }

    private func smoothstep(_ t: Double) -> Double {
        let x = max(0.0, min(1.0, t))
        return x * x * (3.0 - 2.0 * x)
    }
}

// MARK: - 预览

#Preview("飘落小石粒 · 暖白纸") {
    ZStack {
        PaperBackground(colorScheme: .light, surface: .paper)
        FallingPebblesView(
            color: Palette.ink,
            accentColor: Palette.seal,
            burstTrigger: 1,
            ambientEnabled: true
        )
        .ignoresSafeArea()
    }
}
