//
//  GrugWelcomeView.swift
//  小石记 · XiaoShiJi
//
//  Grug 招牌彩蛋欢迎页：打开即可在整张纯色纸面上随手涂鸦，
//  上方手绘日出动效与手写欢迎语，底部双线手绘大按钮进入今日石头。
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
                        if reduceMotion {
                            hasStrokes = nonEmpty
                        } else {
                            withAnimation(.easeOut(duration: 0.24)) {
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

            // 3. 前景日出动效、手写标题与空白涂鸦提示（不拦截空白区画画手势）
            VStack(spacing: 0) {
                Spacer(minLength: 42)

                GrugLottieView(
                    .sunrise,
                    loopMode: .loop,
                    tintColor: palette.ink
                )
                .frame(width: 150, height: 100)
                .padding(.bottom, 12)

                Text("小石记")
                    .grugText(.hero)
                    .foregroundStyle(palette.ink)

                SketchUnderline(seed: 1.4)
                    .stroke(
                        palette.ink.opacity(0.45),
                        style: StrokeStyle(lineWidth: 1.8, lineCap: .round)
                    )
                    .frame(width: 84, height: 8)
                    .padding(.top, 4)
                    .padding(.bottom, 18)

                Text("每天日出，捡一块小石头。\n读一句，随手画两笔。")
                    .grugText(.body)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(palette.soft)
                    .padding(.horizontal, 32)

                Spacer(minLength: 24)

                // 中部空白区涂鸦轻提示：落笔后安静淡出
                VStack(spacing: 6) {
                    GrugLottieView(
                        .drawHint,
                        loopMode: .loop,
                        tintColor: palette.ink.opacity(0.68)
                    )
                    .frame(width: 64, height: 64)

                    Text("在这张纸上，先随便画两笔试试")
                        .grugText(.caption)
                        .foregroundStyle(palette.soft.opacity(0.88))
                }
                .opacity(hasStrokes ? 0 : 1)
                .accessibilityHidden(hasStrokes)

                Spacer(minLength: 120)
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
        // 5. 底部双线手绘大按钮
        .overlay(alignment: .bottom) {
            Button {
                enterToday()
            } label: {
                HStack(spacing: 10) {
                    GrugIcon(.sun, size: 19, lineWidth: 1.7)
                    Text("捡起今天这块石头")
                        .grugText(.sectionTitle)
                }
                .foregroundStyle(palette.ink)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 16)
                .padding(.horizontal, 22)
                .background {
                    ZStack {
                        SketchFrame(wobble: 2.0, seed: 2.7)
                            .fill(palette.card.opacity(0.90))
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
            .padding(.horizontal, 28)
            .padding(.bottom, 28)
            .accessibilityLabel("捡起今天这块石头")
            .accessibilityHint("完成欢迎页并进入今日语录")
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
            withAnimation(.easeOut(duration: 0.2)) {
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
