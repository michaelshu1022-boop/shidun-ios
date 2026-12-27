//
//  GrugWelcomeView.swift
//  小石记 · XiaoShiJi
//
//  Grug 招牌彩蛋欢迎页：打开即可在整张纯色纸面上随手涂鸦，
//  四阶段编排入场动效（日出与纸面呼吸 → 手写标题与禅意叠石 → 逐段副文案 →
//  画布引导与底部双线手绘大按钮），自动尊重系统「减弱动态效果」。
//

import SwiftUI
import PencilKit
import UIKit

/// 首次启动与「重温开屏」使用的可涂鸦手绘欢迎页。
@MainActor
public struct GrugWelcomeView: View {

    public var surface: PaperSurface
    public var onEnter: @MainActor () -> Void

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var drawing = PKDrawing()
    @State private var canvasRevision: Int = 0
    @State private var hasStrokes: Bool = false

    // 四阶段编排入场状态（严格尊重 accessibilityReduceMotion）
    @State private var stageSunriseVisible: Bool = false
    @State private var stageTitleVisible: Bool = false
    @State private var stageSubtitleFirstVisible: Bool = false
    @State private var stageSubtitleSecondVisible: Bool = false
    @State private var stageActionVisible: Bool = false
    @State private var paperBreathing: Bool = false
    @State private var pebbleBurst: Int = 0

    public init(
        surface: PaperSurface = .paper,
        onEnter: @escaping @MainActor () -> Void
    ) {
        self.surface = surface
        self.onEnter = onEnter
    }

    public var body: some View {
        let palette = SurfacePalette(surface: surface, colorScheme: colorScheme)

        ZStack {
            // 1. 纯色 Grug 纸面 + 轻纸粒
            PaperBackground(colorScheme: colorScheme, surface: surface)

            // 纸面呼吸微光（阶段 1 随日出轻柔显现，Reduce Motion 下保持静谧常驻）
            RadialGradient(
                colors: [
                    palette.seal.opacity(paperBreathing ? 0.08 : 0.03),
                    palette.ink.opacity(paperBreathing ? 0.025 : 0.01),
                    .clear
                ],
                center: .top,
                startRadius: 16,
                endRadius: 340
            )
            .ignoresSafeArea()
            .opacity(stageSunriseVisible ? 1 : 0)
            .allowsHitTesting(false)

            // 1.5 极轻盈飘落小石粒层（随纸墨与朱砂微点柔和飘落，不拦截涂鸦手势）
            FallingPebblesView(
                color: palette.ink,
                accentColor: palette.seal,
                burstTrigger: pebbleBurst,
                ambientEnabled: true
            )
            .ignoresSafeArea()

            // 2. 全屏透明可画 PencilKit 画布（随纸墨单色马克笔，落笔即画）
            DoodleCanvas(
                initialDrawing: drawing,
                revision: canvasRevision,
                tool: .marker,
                ink: .warmInk,
                width: 6.0,
                isEditable: true,
                palette: palette,
                onDrawingChanged: { updated in
                    drawing = updated
                    let nonEmpty = !updated.strokes.isEmpty
                    if hasStrokes != nonEmpty {
                        if nonEmpty && !reduceMotion {
                            pebbleBurst &+= 1
                        }
                        if reduceMotion {
                            hasStrokes = nonEmpty
                        } else {
                            withAnimation(.easeOut(duration: 0.36)) {
                                hasStrokes = nonEmpty
                            }
                        }
                    }
                },
                onReady: { _ in }
            )
            .ignoresSafeArea()
            .accessibilityLabel("欢迎页手绘涂鸦纸")
            .accessibilityHint("可以在整张空白纸面上用手指随手画几笔")

            // 3. 前景日出动效、手写标题 + 叠石徽章、逐段副文案与空白涂鸦提示
            //    （全程不拦截空白区画画手势）
            VStack(spacing: 0) {
                Spacer(minLength: 36)

                // 阶段 1（0.00s）：手绘日出舒缓淡入放大 + 纸面慢呼吸感
                GrugLottieView(
                    .sunrise,
                    loopMode: .loop,
                    speed: 0.72,
                    tintColor: palette.ink
                )
                .frame(width: 176, height: 118)
                .scaleEffect(stageSunriseVisible ? (paperBreathing ? 1.016 : 1.0) : 0.88)
                .offset(y: stageSunriseVisible ? 0 : 12)
                .opacity(stageSunriseVisible ? 1 : 0)
                .padding(.bottom, 10)

                // 阶段 2（0.52s）：手写大标题「小石记」+ 迷你禅意叠石 + 手绘下划线从容浮现
                VStack(spacing: 4) {
                    HStack(alignment: .center, spacing: 8) {
                        Text("小石记")
                            .grugText(.hero)
                            .foregroundStyle(palette.ink)

                        GrugLottieView(
                            .buddyIdle,
                            loopMode: .loop,
                            speed: 0.65,
                            tintColor: palette.ink
                        )
                        .frame(width: 38, height: 38)
                        .offset(y: -2)
                    }

                    SketchUnderline(seed: 1.4)
                        .trim(from: 0, to: stageTitleVisible ? 1 : 0)
                        .stroke(
                            palette.ink.opacity(0.46),
                            style: StrokeStyle(lineWidth: 1.8, lineCap: .round)
                        )
                        .frame(width: 108, height: 8)
                }
                .scaleEffect(stageTitleVisible ? 1.0 : 0.93)
                .offset(y: stageTitleVisible ? 0 : 14)
                .opacity(stageTitleVisible ? 1 : 0)
                .padding(.bottom, 18)

                // 阶段 3（1.02s）：温柔克制的副文案逐段柔滑显现
                VStack(spacing: 5) {
                    Text("每天留一页安静的纸，")
                        .grugText(.body)
                        .multilineTextAlignment(.center)
                        .foregroundStyle(palette.soft)
                        .offset(y: stageSubtitleFirstVisible ? 0 : 10)
                        .opacity(stageSubtitleFirstVisible ? 1 : 0)

                    Text("读一句小话，贴几张照片，随手画两笔。")
                        .grugText(.body)
                        .multilineTextAlignment(.center)
                        .foregroundStyle(palette.soft)
                        .offset(y: stageSubtitleSecondVisible ? 0 : 10)
                        .opacity(stageSubtitleSecondVisible ? 1 : 0)
                }
                .padding(.horizontal, 28)

                Spacer(minLength: 22)

                // 阶段 4（1.62s）：中部空白区涂鸦轻提示丝滑浮现，落笔后安静淡出
                VStack(spacing: 6) {
                    GrugLottieView(
                        .drawHint,
                        loopMode: .loop,
                        speed: 0.72,
                        tintColor: palette.ink.opacity(0.68)
                    )
                    .frame(width: 66, height: 66)

                    Text("先在这张纸上，随便画两笔试试")
                        .grugText(.caption)
                        .foregroundStyle(palette.soft.opacity(0.88))
                }
                .scaleEffect(stageActionVisible ? 1.0 : 0.95)
                .offset(y: stageActionVisible ? 0 : 14)
                .opacity(stageActionVisible && !hasStrokes ? 1 : 0)
                .accessibilityHidden(hasStrokes || !stageActionVisible)

                Spacer(minLength: 112)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .allowsHitTesting(false)
        }
        // 4. 右上角轻量「清一下」微按钮（仅在有笔画时显现）
        .overlay(alignment: .topTrailing) {
            if hasStrokes {
                Button {
                    clearCanvas()
                } label: {
                    HStack(spacing: 5) {
                        GrugIcon(.eraser, size: 14, lineWidth: 1.5)
                        Text("清一下")
                            .grugText(.label)
                    }
                    .foregroundStyle(palette.ink)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .background {
                        SketchCardBackground(
                            fill: palette.card.opacity(0.86),
                            border: palette.ink.opacity(0.55),
                            lineWidth: 1.3,
                            seed: 5.2
                        )
                    }
                }
                .buttonStyle(.grugPress)
                .padding(.top, 16)
                .padding(.trailing, 20)
                .transition(.opacity)
                .accessibilityLabel("清一下")
                .accessibilityHint("清空欢迎页上的涂鸦笔画")
            }
        }
        // 5. 阶段 4（1.62s）：底部双线手绘大按钮从容浮起
        .overlay(alignment: .bottom) {
            Button {
                enterToday()
            } label: {
                HStack(spacing: 10) {
                    GrugIcon(.sunrise, size: 20, lineWidth: 1.7)
                    Text("翻开今天这一页")
                        .grugText(.sectionTitle)
                }
                .foregroundStyle(palette.ink)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 16)
                .padding(.horizontal, 22)
                .background {
                    ZStack {
                        SketchFrame(wobble: 2.0, seed: 2.7)
                            .fill(palette.card.opacity(0.92))
                        SketchBorder(
                            color: palette.ink,
                            lineWidth: 1.9,
                            wobble: 2.0,
                            seed: 2.7
                        )
                        SketchBorder(
                            color: palette.ink.opacity(0.42),
                            lineWidth: 1.1,
                            wobble: 2.4,
                            seed: 6.9
                        )
                        .padding(3.5)
                    }
                }
            }
            .buttonStyle(.grugPress)
            .scaleEffect(stageActionVisible ? 1.0 : 0.95)
            .offset(y: stageActionVisible ? 0 : 18)
            .opacity(stageActionVisible ? 1 : 0)
            .padding(.horizontal, 28)
            .padding(.bottom, 28)
            .accessibilityLabel("翻开今天这一页")
            .accessibilityHint("完成欢迎页并翻开今天的手帐纸页")
        }
        .task(id: reduceMotion) {
            await runEntranceChoreography()
        }
        .onDisappear {
            paperBreathing = false
        }
    }

    // MARK: - 四阶段入场编排

    private func runEntranceChoreography() async {
        if reduceMotion {
            stageSunriseVisible = true
            stageTitleVisible = true
            stageSubtitleFirstVisible = true
            stageSubtitleSecondVisible = true
            stageActionVisible = true
            paperBreathing = false
            return
        }

        // 若已经完整展示（例如系统动态效果开关切换），只恢复纸面慢呼吸
        if stageActionVisible {
            withAnimation(.easeInOut(duration: 4.8).repeatForever(autoreverses: true)) {
                paperBreathing = true
            }
            return
        }

        // 阶段 1（0.00s）：手绘日出舒缓淡入放大 + 纸面慢呼吸感
        withAnimation(.spring(response: 0.96, dampingFraction: 0.88)) {
            stageSunriseVisible = true
        }
        withAnimation(.easeInOut(duration: 4.8).repeatForever(autoreverses: true)) {
            paperBreathing = true
        }

        // 阶段 2（0.52s）：手写大标题「小石记」+ 下划线 + 迷你叠石从容浮现，同时轻洒几粒细小石子
        try? await Task.sleep(for: .milliseconds(520))
        guard !Task.isCancelled else { return }
        withAnimation(.spring(response: 0.88, dampingFraction: 0.84)) {
            stageTitleVisible = true
        }
        pebbleBurst &+= 1

        // 阶段 3（1.02s）：副文案逐段柔和渐变显现
        try? await Task.sleep(for: .milliseconds(500))
        guard !Task.isCancelled else { return }
        withAnimation(.easeOut(duration: 0.68)) {
            stageSubtitleFirstVisible = true
        }

        try? await Task.sleep(for: .milliseconds(280))
        guard !Task.isCancelled else { return }
        withAnimation(.easeOut(duration: 0.72)) {
            stageSubtitleSecondVisible = true
        }

        // 阶段 4（1.62s）：底部双线手绘大按钮与画布轻提示柔和浮起
        try? await Task.sleep(for: .milliseconds(320))
        guard !Task.isCancelled else { return }
        withAnimation(.spring(response: 0.84, dampingFraction: 0.84)) {
            stageActionVisible = true
        }
    }

    private func clearCanvas() {
        let generator = UIImpactFeedbackGenerator(style: .light)
        generator.impactOccurred()
        drawing = PKDrawing()
        canvasRevision &+= 1
        if reduceMotion {
            hasStrokes = false
        } else {
            pebbleBurst &+= 1
            withAnimation(.easeOut(duration: 0.34)) {
                hasStrokes = false
            }
        }
    }

    private func enterToday() {
        let generator = UIImpactFeedbackGenerator(style: .medium)
        generator.impactOccurred()
        onEnter()
    }
}

#Preview("暖白纸欢迎页") {
    GrugWelcomeView(surface: .paper) {}
}

#Preview("晨黄欢迎页") {
    GrugWelcomeView(surface: .sunlit) {}
}
