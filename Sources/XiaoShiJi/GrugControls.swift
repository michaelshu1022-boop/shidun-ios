//
//  GrugControls.swift
//  小石记 · XiaoShiJi
//
//  全手绘自定义基础控件库与中文语音朗读器：
//  - GrugToggle        纯手绘不规则胶囊开关 + 鹅卵石滑块（彻底替代系统 Toggle）
//  - GrugPressStyle    手绘弹性按压反馈 ButtonStyle（0.96 微缩 + 轻回弹）
//  - GrugToastBanner   手绘边框浮层轻提示（复制 / 收藏 / 保存相册反馈）
//  - GrugQuoteSpeaker  AVSpeechSynthesizer 中文轻声朗读器（严格并发安全）
//

import SwiftUI
import UIKit
import Observation
import AVFoundation

// MARK: - 1. 纯手绘开关（GrugToggle）

@MainActor
public struct GrugToggle: View {

    @Binding public var isOn: Bool
    public var title: String?
    public var palette: SurfacePalette
    public var hapticsEnabled: Bool
    public var accessibilityLabelText: String?

    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric(relativeTo: .body) private var scaledTrackWidth: CGFloat = 52
    @ScaledMetric(relativeTo: .body) private var scaledTrackHeight: CGFloat = 30

    /// 独立手绘开关（适合放进已有文案的设置行，替代 `Toggle("", isOn:)`）。
    public init(
        isOn: Binding<Bool>,
        palette: SurfacePalette,
        hapticsEnabled: Bool = true,
        accessibilityLabel: String? = nil
    ) {
        self._isOn = isOn
        self.title = nil
        self.palette = palette
        self.hapticsEnabled = hapticsEnabled
        self.accessibilityLabelText = accessibilityLabel
    }

    /// 带手写标题的整行手绘开关。
    public init(
        _ title: String,
        isOn: Binding<Bool>,
        palette: SurfacePalette,
        hapticsEnabled: Bool = true
    ) {
        self._isOn = isOn
        self.title = title
        self.palette = palette
        self.hapticsEnabled = hapticsEnabled
        self.accessibilityLabelText = title
    }

    private var trackWidth: CGFloat {
        min(max(scaledTrackWidth, 48), 66)
    }

    private var trackHeight: CGFloat {
        min(max(scaledTrackHeight, 28), 38)
    }

    private var knobDiameter: CGFloat {
        trackHeight - 8
    }

    private var knobTravel: CGFloat {
        (trackWidth - knobDiameter - 8) * 0.5
    }

    public var body: some View {
        Button {
            toggleValue()
        } label: {
            Group {
                if let title {
                    HStack(spacing: 12) {
                        Text(title)
                            .grugText(.body)
                            .foregroundStyle(isEnabled ? palette.ink : palette.soft.opacity(0.65))
                            .multilineTextAlignment(.leading)
                        Spacer(minLength: 8)
                        switchGraphic
                    }
                    .contentShape(Rectangle())
                } else {
                    switchGraphic
                        .frame(minWidth: max(trackWidth, 44), minHeight: 44)
                        .contentShape(Rectangle())
                }
            }
        }
        .buttonStyle(GrugPressStyle(pressedScale: 0.96))
        .opacity(isEnabled ? 1.0 : 0.42)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isToggle)
        .accessibilityValue(isOn ? "已开启" : "已关闭")
        .modifier(OptionalAccessibilityLabelModifier(label: accessibilityLabelText))
    }

    private var switchGraphic: some View {
        ZStack {
            // 不规则手绘胶囊轨道底色
            GrugCapsuleTrackShape(seed: 2.1)
                .fill(isOn ? palette.seal.opacity(0.88) : palette.ink.opacity(0.08))

            // 轨道内微小手绘状态标记（辅助色盲用户辨识开关态）
            HStack(spacing: 0) {
                // 开启态左侧一小竖笔
                GrugTrackOnMarkShape()
                    .stroke(
                        palette.background.opacity(isOn ? 0.85 : 0),
                        style: StrokeStyle(lineWidth: 1.5, lineCap: .round)
                    )
                    .frame(width: 6, height: 8)
                    .padding(.leading, 9)

                Spacer(minLength: 0)

                // 关闭态右侧一小圆圈
                Circle()
                    .stroke(
                        palette.ink.opacity(isOn ? 0 : 0.36),
                        style: StrokeStyle(lineWidth: 1.3, lineCap: .round)
                    )
                    .frame(width: 6, height: 6)
                    .padding(.trailing, 9)
            }

            // 手绘轨道外描边
            GrugCapsuleTrackShape(seed: 2.1)
                .stroke(
                    isOn ? palette.ink.opacity(0.82) : palette.ink.opacity(0.46),
                    style: StrokeStyle(lineWidth: 1.65, lineCap: .round, lineJoin: .round)
                )

            // 手绘鹅卵石滑块
            ZStack {
                GrugPebbleKnobShape()
                    .fill(palette.background)
                GrugPebbleKnobShape()
                    .stroke(
                        palette.ink.opacity(0.88),
                        style: StrokeStyle(lineWidth: 1.55, lineCap: .round, lineJoin: .round)
                    )
            }
            .frame(width: knobDiameter, height: knobDiameter)
            .offset(x: isOn ? knobTravel : -knobTravel)
        }
        .frame(width: trackWidth, height: trackHeight)
        .animation(
            reduceMotion
                ? .linear(duration: 0.08)
                : .spring(response: 0.26, dampingFraction: 0.72),
            value: isOn
        )
    }

    private func toggleValue() {
        guard isEnabled else { return }
        if reduceMotion {
            isOn.toggle()
        } else {
            withAnimation(.spring(response: 0.26, dampingFraction: 0.72)) {
                isOn.toggle()
            }
        }
        if hapticsEnabled {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
        }
    }
}

private struct OptionalAccessibilityLabelModifier: ViewModifier {
    let label: String?

    func body(content: Content) -> some View {
        if let label {
            content.accessibilityLabel(label)
        } else {
            content
        }
    }
}

private struct GrugCapsuleTrackShape: Shape, Sendable {
    let seed: CGFloat

    func path(in rect: CGRect) -> Path {
        var p = Path()
        guard rect.width > 8, rect.height > 8 else { return p }
        let r = rect.height * 0.5
        let h = rect.height
        let j1 = sin(seed) * 0.75
        let j2 = cos(seed * 1.4) * 0.75

        // 顶部略带手抖弧线
        p.move(to: CGPoint(x: rect.minX + r, y: rect.minY + 0.6 + j1))
        p.addQuadCurve(
            to: CGPoint(x: rect.maxX - r, y: rect.minY + 0.5 - j2),
            control: CGPoint(x: rect.midX, y: rect.minY - 0.5 + j2)
        )
        // 右侧半圆（手绘感微椭圆）
        p.addCurve(
            to: CGPoint(x: rect.maxX - r, y: rect.maxY - 0.5 + j1),
            control1: CGPoint(x: rect.maxX + 0.6, y: rect.minY + h * 0.08),
            control2: CGPoint(x: rect.maxX + 0.4, y: rect.maxY - h * 0.08)
        )
        // 底部略带手抖弧线
        p.addQuadCurve(
            to: CGPoint(x: rect.minX + r, y: rect.maxY - 0.6 - j2),
            control: CGPoint(x: rect.midX, y: rect.maxY + 0.5 - j1)
        )
        // 左侧半圆
        p.addCurve(
            to: CGPoint(x: rect.minX + r, y: rect.minY + 0.6 + j1),
            control1: CGPoint(x: rect.minX - 0.5, y: rect.maxY - h * 0.08),
            control2: CGPoint(x: rect.minX - 0.4, y: rect.minY + h * 0.08)
        )
        p.closeSubpath()
        return p
    }
}

private struct GrugPebbleKnobShape: Shape, Sendable {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        guard rect.width > 4, rect.height > 4 else { return p }
        let w = rect.width
        let h = rect.height
        let x = rect.minX
        let y = rect.minY

        p.move(to: CGPoint(x: x + w * 0.14, y: y + h * 0.54))
        p.addCurve(
            to: CGPoint(x: x + w * 0.50, y: y + h * 0.10),
            control1: CGPoint(x: x + w * 0.10, y: y + h * 0.24),
            control2: CGPoint(x: x + w * 0.28, y: y + h * 0.08)
        )
        p.addCurve(
            to: CGPoint(x: x + w * 0.89, y: y + h * 0.48),
            control1: CGPoint(x: x + w * 0.74, y: y + h * 0.10),
            control2: CGPoint(x: x + w * 0.91, y: y + h * 0.26)
        )
        p.addCurve(
            to: CGPoint(x: x + w * 0.52, y: y + h * 0.90),
            control1: CGPoint(x: x + w * 0.88, y: y + h * 0.74),
            control2: CGPoint(x: x + w * 0.72, y: y + h * 0.91)
        )
        p.addCurve(
            to: CGPoint(x: x + w * 0.14, y: y + h * 0.54),
            control1: CGPoint(x: x + w * 0.28, y: y + h * 0.90),
            control2: CGPoint(x: x + w * 0.14, y: y + h * 0.76)
        )
        p.closeSubpath()
        return p
    }
}

private struct GrugTrackOnMarkShape: Shape, Sendable {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.midX - 0.3, y: rect.minY))
        p.addQuadCurve(
            to: CGPoint(x: rect.midX + 0.3, y: rect.maxY),
            control: CGPoint(x: rect.midX + 0.6, y: rect.midY)
        )
        return p
    }
}

// MARK: - 2. 手绘弹性按压动效（GrugPressStyle）

public struct GrugPressStyle: ButtonStyle, Sendable {

    public var pressedScale: CGFloat
    public var pressedOpacity: Double

    public init(pressedScale: CGFloat = 0.96, pressedOpacity: Double = 0.92) {
        self.pressedScale = pressedScale
        self.pressedOpacity = pressedOpacity
    }

    public func makeBody(configuration: Configuration) -> some View {
        GrugPressStyleBody(
            configuration: configuration,
            pressedScale: pressedScale,
            pressedOpacity: pressedOpacity
        )
    }
}

private struct GrugPressStyleBody: View {
    let configuration: ButtonStyle.Configuration
    let pressedScale: CGFloat
    let pressedOpacity: Double

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? pressedScale : 1.0)
            .opacity(configuration.isPressed ? pressedOpacity : 1.0)
            .animation(
                reduceMotion
                    ? .easeOut(duration: 0.12)
                    : .spring(response: 0.24, dampingFraction: 0.62),
                value: configuration.isPressed
            )
    }
}

public extension ButtonStyle where Self == GrugPressStyle {
    /// 手绘弹性按压反馈（0.96 微缩 + 轻回弹，尊重 Reduce Motion）。
    static var grugPress: GrugPressStyle {
        GrugPressStyle()
    }
}

// MARK: - 3. 手绘边框浮层轻提示（GrugToastBanner）

@MainActor
public struct GrugToastBanner: View {

    public var message: String
    public var icon: GrugIconKind
    public var palette: SurfacePalette
    public var isError: Bool

    public init(
        message: String,
        icon: GrugIconKind = .check,
        palette: SurfacePalette,
        isError: Bool = false
    ) {
        self.message = message
        self.icon = icon
        self.palette = palette
        self.isError = isError
    }

    public var body: some View {
        HStack(alignment: .center, spacing: 9) {
            GrugIcon(icon, size: 15, lineWidth: 1.7)
                .foregroundStyle(isError ? palette.seal : palette.ink)

            Text(message)
                .grugText(.caption)
                .foregroundStyle(palette.ink)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 11)
        .background(
            SketchCardBackground(
                fill: palette.card,
                border: isError ? palette.seal.opacity(0.82) : palette.ink.opacity(0.62),
                lineWidth: 1.7,
                seed: 4.3
            )
            .padding(2)
        )
        .shadow(
            color: palette.ink.opacity(palette.isDark ? 0.28 : 0.10),
            radius: 10,
            y: 4
        )
        .accessibilityElement(children: .combine)
        .accessibilityLabel(message)
        .accessibilityAddTraits(.isStaticText)
    }
}

// MARK: - 4. 中文轻声语音朗读器（GrugQuoteSpeaker）

@MainActor
@Observable
public final class GrugQuoteSpeaker {

    /// 当前是否正在朗读语录。
    public private(set) var isSpeaking: Bool = false

    /// 当前正在朗读的文本（便于界面对比或切换）。
    public private(set) var speakingText: String?

    @ObservationIgnored private let synthesizer = AVSpeechSynthesizer()
    @ObservationIgnored private var delegateProxy: SpeechDelegateProxy?
    @ObservationIgnored private var activeUtteranceID: ObjectIdentifier?

    public init() {
        let proxy = SpeechDelegateProxy { [weak self] utteranceID in
            self?.handleUtteranceEnded(utteranceID)
        }
        self.delegateProxy = proxy
        self.synthesizer.delegate = proxy
    }

    /// 以温和舒缓的中文（zh-CN）语速朗读指定语录。
    public func speak(_ text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            stop()
            return
        }

        if synthesizer.isSpeaking || synthesizer.isPaused {
            synthesizer.stopSpeaking(at: .immediate)
        }

        configureAudioSession(active: true)

        let utterance = AVSpeechUtterance(string: trimmed)
        utterance.voice = AVSpeechSynthesisVoice(language: "zh-CN")
        let gentleRate = AVSpeechUtteranceDefaultSpeechRate * 0.90
        utterance.rate = min(
            max(gentleRate, AVSpeechUtteranceMinimumSpeechRate),
            AVSpeechUtteranceMaximumSpeechRate
        )
        utterance.pitchMultiplier = 1.0
        utterance.preUtteranceDelay = 0.04
        utterance.postUtteranceDelay = 0.08

        activeUtteranceID = ObjectIdentifier(utterance)
        speakingText = trimmed
        isSpeaking = true
        synthesizer.speak(utterance)
    }

    /// 立即停止朗读并恢复音频会话状态。
    public func stop() {
        activeUtteranceID = nil
        isSpeaking = false
        speakingText = nil
        if synthesizer.isSpeaking || synthesizer.isPaused {
            synthesizer.stopSpeaking(at: .immediate)
        }
        configureAudioSession(active: false)
    }

    /// 若正在朗读同一句则停止，否则开始朗读该句。
    public func toggle(_ text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if isSpeaking, speakingText == trimmed {
            stop()
        } else {
            speak(trimmed)
        }
    }

    private func handleUtteranceEnded(_ utteranceID: ObjectIdentifier) {
        guard activeUtteranceID == utteranceID else { return }
        activeUtteranceID = nil
        isSpeaking = false
        speakingText = nil
        configureAudioSession(active: false)
    }

    private func configureAudioSession(active: Bool) {
        let session = AVAudioSession.sharedInstance()
        if active {
            try? session.setCategory(.playback, mode: .spokenAudio, options: [.duckOthers])
            try? session.setActive(true)
        } else {
            try? session.setActive(false, options: .notifyOthersOnDeactivation)
        }
    }
}

/// 将 `AVSpeechSynthesizerDelegate` 的非隔离回调安全桥接回 `GrugQuoteSpeaker`（`@MainActor`）。
@MainActor
private final class SpeechDelegateProxy: NSObject, AVSpeechSynthesizerDelegate {

    private let onUtteranceEnded: @MainActor @Sendable (ObjectIdentifier) -> Void

    init(onUtteranceEnded: @escaping @MainActor @Sendable (ObjectIdentifier) -> Void) {
        self.onUtteranceEnded = onUtteranceEnded
        super.init()
    }

    nonisolated func speechSynthesizer(
        _ synthesizer: AVSpeechSynthesizer,
        didFinish utterance: AVSpeechUtterance
    ) {
        let utteranceID = ObjectIdentifier(utterance)
        Task { @MainActor in
            self.onUtteranceEnded(utteranceID)
        }
    }

    nonisolated func speechSynthesizer(
        _ synthesizer: AVSpeechSynthesizer,
        didCancel utterance: AVSpeechUtterance
    ) {
        let utteranceID = ObjectIdentifier(utterance)
        Task { @MainActor in
            self.onUtteranceEnded(utteranceID)
        }
    }
}

// MARK: - 预览

#Preview("Grug 手绘控件") {
    struct Demo: View {
        @State private var onA = true
        @State private var onB = false
        private let palette = SurfacePalette(surface: .paper, colorScheme: .light)

        var body: some View {
            VStack(spacing: 24) {
                GrugToggle("手绘顶部状态栏", isOn: $onA, palette: palette)
                HStack {
                    Text("带上涂鸦")
                        .grugText(.body)
                        .foregroundStyle(palette.ink)
                    Spacer()
                    GrugToggle(isOn: $onB, palette: palette, accessibilityLabel: "带上涂鸦")
                }
                GrugToastBanner(message: "已经抄下来了。", icon: .copy, palette: palette)
                GrugToastBanner(message: "没拿到相册权限，请去设置打开。", icon: .close, palette: palette, isError: true)
            }
            .padding(24)
            .background(palette.background)
        }
    }
    return Demo()
}
