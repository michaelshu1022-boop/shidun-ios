//
//  LottieAnimationView.swift
//  小石记 · XiaoShiJi
//
//  Grug 手绘动效资产索引与双引擎 Lottie 播放视图（仅主 App 使用）。
//
//  双引擎架构：
//   1. `#if canImport(Lottie)`：若工程接入官方 `airbnb/lottie-spm`（Lottie 4.x），
//      直接桥接 `Lottie.LottieAnimationView` + `ColorValueProvider` 动态换色。
//   2. `#else`：零外部依赖离线模式，内置严格解析 Bodymovin / Lottie v5.7+ JSON
//      的纯 SwiftUI `TimelineView` + `Canvas` 矢量渲染引擎（支持 Shape Layers、
//      `sh` 贝塞尔路径、`el` 椭圆、`rc` 矩形、`st` 描边、`fl` 填充、`tm` Trim Path、
//      `tr` 组变换、图层父子级联 `parent`、线性与三次贝塞尔关键帧插值与内存缓存），
//      确保完全离线也能以 60fps 丝滑播放 `Resources/Lottie/*.json` 并随 7+ 套纸面动态换色。
//

import SwiftUI
import UIKit
#if canImport(Lottie)
import Lottie
#endif

// MARK: - 动效资产枚举

/// `Resources/Lottie/` 下内置的 5 支 Grug 极简手绘单色 Lottie JSON 动效。
public enum GrugLottieAsset: String, CaseIterable, Identifiable, Sendable {
    /// 手绘小石头阿砾：轻微呼吸起伏、自然眨眼、偶尔轻晃微笑（循环）
    case buddyIdle = "grug_buddy_idle"
    /// 手绘日出：地平线 + 升起的太阳 + 逐条舒展的手绘光芒（开屏 / 日出再见）
    case sunrise = "grug_sunrise"
    /// 手绘收藏/完成涂鸦礼花星芒爆裂微动效（单次播放）
    case sparkle = "grug_sparkle"
    /// 手绘弯曲引导箭头 + 铅笔轻点涂鸦提示（空画布循环）
    case drawHint = "grug_draw_hint"
    /// 手绘洞穴涂鸦圆圈 Trim-Path 加载动画（循环）
    case loading = "grug_loading"

    public var id: String { rawValue }

    /// JSON 资源文件名（不含 `.json` 扩展名）。
    public var resourceName: String { rawValue }

    /// 默认资源子目录名。
    public var subdirectory: String { "Lottie" }

    /// 每支动效的推荐默认循环模式。
    public var defaultLoopMode: GrugLottieLoopMode {
        switch self {
        case .buddyIdle, .drawHint, .loading:
            return .loop
        case .sunrise, .sparkle:
            return .playOnce
        }
    }

    /// 减弱动态效果（Reduce Motion）开启时静止展示的代表性进度帧（0.0...1.0）。
    public var restingProgress: Double {
        switch self {
        case .buddyIdle:
            return 0.0
        case .sunrise:
            return 1.0
        case .sparkle:
            return 0.42
        case .drawHint:
            return 0.48
        case .loading:
            return 0.35
        }
    }

    /// 读屏辅助描述文本。
    public var accessibilityLabelText: String {
        switch self {
        case .buddyIdle:
            return "小石头阿砾待机动画"
        case .sunrise:
            return "手绘日出动画"
        case .sparkle:
            return "手绘星芒动效"
        case .drawHint:
            return "涂鸦引导箭头"
        case .loading:
            return "正在加载"
        }
    }

    /// 在指定 Bundle 中查找 Lottie JSON 文件路径（兼容目录引用与扁平拷贝两种打包方式）。
    public func resourceURL(in bundle: Bundle = .main) -> URL? {
        if let url = bundle.url(forResource: resourceName, withExtension: "json", subdirectory: subdirectory) {
            return url
        }
        if let url = bundle.url(forResource: resourceName, withExtension: "json") {
            return url
        }
        if let url = bundle.url(forResource: resourceName, withExtension: "json", subdirectory: "Resources/\(subdirectory)") {
            return url
        }
        return nil
    }
}

// MARK: - 循环模式

/// Lottie 播放循环模式。
public enum GrugLottieLoopMode: String, Hashable, Sendable {
    /// 无限循环播放。
    case loop
    /// 从头播放一次并停在末帧（递增 `playTrigger` 可重播）。
    case playOnce
    /// 正向播完后反向播回，往复循环。
    case autoReverse
}

// MARK: - 核心视图

/// 统一的手绘 Lottie 播放视图：支持动态着色、触发重播、自动尊重 Reduce Motion 与前后台节能。
@MainActor
public struct GrugLottieView: View {

    public var asset: GrugLottieAsset
    public var loopMode: GrugLottieLoopMode
    public var speed: Double
    public var tintColor: Color?
    public var playTrigger: Int
    public var isPaused: Bool

    private let resourceURL: URL?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase

    public init(
        asset: GrugLottieAsset,
        loopMode: GrugLottieLoopMode? = nil,
        speed: Double = 1.0,
        tintColor: Color? = nil,
        playTrigger: Int = 0,
        isPaused: Bool = false,
        bundle: Bundle = .main
    ) {
        self.asset = asset
        self.loopMode = loopMode ?? asset.defaultLoopMode
        self.speed = speed
        self.tintColor = tintColor
        self.playTrigger = playTrigger
        self.isPaused = isPaused
        self.resourceURL = asset.resourceURL(in: bundle)
    }

    /// 便捷无标签构造器，支持 `GrugLottieView(.loading)` 简洁写法。
    public init(
        _ asset: GrugLottieAsset,
        loopMode: GrugLottieLoopMode? = nil,
        speed: Double = 1.0,
        tintColor: Color? = nil,
        playTrigger: Int = 0,
        isPaused: Bool = false,
        bundle: Bundle = .main
    ) {
        self.init(
            asset: asset,
            loopMode: loopMode,
            speed: speed,
            tintColor: tintColor,
            playTrigger: playTrigger,
            isPaused: isPaused,
            bundle: bundle
        )
    }

    public var body: some View {
        let active = scenePhase == .active && !isPaused
        Group {
            #if canImport(Lottie)
            OfficialLottieRepresentable(
                asset: asset,
                resourceURL: resourceURL,
                loopMode: loopMode,
                speed: speed,
                tintColor: tintColor,
                playTrigger: playTrigger,
                reduceMotion: reduceMotion,
                isActive: active
            )
            #else
            NativeLottieCanvasView(
                asset: asset,
                resourceURL: resourceURL,
                loopMode: loopMode,
                speed: speed,
                tintColor: tintColor,
                playTrigger: playTrigger,
                reduceMotion: reduceMotion,
                isActive: active
            )
            #endif
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(asset.accessibilityLabelText)
    }
}

// MARK: - 引擎 A：官方 airbnb/lottie-spm 桥接

#if canImport(Lottie)

@MainActor
private struct OfficialLottieRepresentable: UIViewRepresentable {

    let asset: GrugLottieAsset
    let resourceURL: URL?
    let loopMode: GrugLottieLoopMode
    let speed: Double
    let tintColor: Color?
    let playTrigger: Int
    let reduceMotion: Bool
    let isActive: Bool

    @MainActor
    final class Coordinator {
        let lottieView = Lottie.LottieAnimationView()
        var loadedAsset: GrugLottieAsset?
        var lastPlayTrigger: Int = 0
        var lastReduceMotion: Bool?
        var lastLoopMode: GrugLottieLoopMode?
        var hasAppliedCustomTint: Bool = false
    }

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeUIView(context: Context) -> UIView {
        let container = UIView()
        container.backgroundColor = .clear
        container.clipsToBounds = false

        let lottieView = context.coordinator.lottieView
        lottieView.translatesAutoresizingMaskIntoConstraints = false
        lottieView.contentMode = .scaleAspectFit
        lottieView.backgroundBehavior = .pauseAndRestore
        lottieView.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        lottieView.setContentCompressionResistancePriority(.defaultLow, for: .vertical)
        lottieView.setContentHuggingPriority(.defaultLow, for: .horizontal)
        lottieView.setContentHuggingPriority(.defaultLow, for: .vertical)

        container.addSubview(lottieView)
        NSLayoutConstraint.activate([
            lottieView.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            lottieView.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            lottieView.topAnchor.constraint(equalTo: container.topAnchor),
            lottieView.bottomAnchor.constraint(equalTo: container.bottomAnchor),
        ])

        context.coordinator.lastPlayTrigger = playTrigger
        syncView(context.coordinator, forceReplay: true)
        return container
    }

    func updateUIView(_ uiView: UIView, context: Context) {
        let triggerChanged = context.coordinator.lastPlayTrigger != playTrigger
        if triggerChanged {
            context.coordinator.lastPlayTrigger = playTrigger
        }
        syncView(context.coordinator, forceReplay: triggerChanged)
    }

    private func syncView(_ coordinator: Coordinator, forceReplay: Bool) {
        let lottieView = coordinator.lottieView
        let assetChanged = coordinator.loadedAsset != asset
        if assetChanged {
            lottieView.animation = loadOfficialAnimation()
            coordinator.loadedAsset = asset
        }

        lottieView.loopMode = mappedLoopMode
        lottieView.animationSpeed = CGFloat(max(0.05, speed))
        applyTintColor(to: lottieView, coordinator: coordinator)

        let reduceMotionChanged = coordinator.lastReduceMotion != reduceMotion
        let loopModeChanged = coordinator.lastLoopMode != loopMode
        coordinator.lastReduceMotion = reduceMotion
        coordinator.lastLoopMode = loopMode

        if reduceMotion {
            lottieView.stop()
            lottieView.currentProgress = CGFloat(asset.restingProgress)
            return
        }

        if !isActive {
            lottieView.pause()
            return
        }

        if assetChanged || forceReplay || reduceMotionChanged || loopModeChanged {
            lottieView.stop()
            lottieView.currentProgress = 0
            lottieView.play()
        } else if !lottieView.isAnimationPlaying {
            if loopMode != .playOnce || lottieView.currentProgress < 0.999 {
                lottieView.play()
            }
        }
    }

    private var mappedLoopMode: Lottie.LottieLoopMode {
        switch loopMode {
        case .loop:
            return .loop
        case .playOnce:
            return .playOnce
        case .autoReverse:
            return .autoReverse
        }
    }

    private func loadOfficialAnimation() -> Lottie.LottieAnimation? {
        if let url = resourceURL ?? asset.resourceURL(in: .main),
           let animation = Lottie.LottieAnimation.filepath(url.path) {
            return animation
        }
        if let animation = Lottie.LottieAnimation.named(
            asset.resourceName,
            bundle: .main,
            subdirectory: asset.subdirectory
        ) {
            return animation
        }
        return Lottie.LottieAnimation.named(asset.resourceName, bundle: .main)
    }

    private func applyTintColor(to lottieView: Lottie.LottieAnimationView, coordinator: Coordinator) {
        let keypath = Lottie.AnimationKeypath(keys: ["**", "Color"])
        if let tintColor {
            let resolved = UIColor(tintColor).resolvedColor(with: lottieView.traitCollection)
            let provider = Lottie.ColorValueProvider(makeLottieColor(from: resolved))
            lottieView.setValueProvider(provider, keypath: keypath)
            coordinator.hasAppliedCustomTint = true
        } else if coordinator.hasAppliedCustomTint {
            let defaultInk = Lottie.LottieColor(r: 0.141, g: 0.129, b: 0.114, a: 1.0)
            lottieView.setValueProvider(Lottie.ColorValueProvider(defaultInk), keypath: keypath)
            coordinator.hasAppliedCustomTint = false
        }
    }

    private func makeLottieColor(from uiColor: UIColor) -> Lottie.LottieColor {
        var r: CGFloat = 0
        var g: CGFloat = 0
        var b: CGFloat = 0
        var a: CGFloat = 1
        if uiColor.getRed(&r, green: &g, blue: &b, alpha: &a) {
            return Lottie.LottieColor(r: Double(r), g: Double(g), b: Double(b), a: Double(a))
        }
        if let srgb = CGColorSpace(name: CGColorSpace.sRGB),
           let converted = uiColor.cgColor.converted(to: srgb, intent: .defaultIntent, options: nil),
           let components = converted.components,
           components.count >= 3 {
            let alpha = components.count >= 4 ? Double(components[3]) : Double(converted.alpha)
            return Lottie.LottieColor(
                r: Double(components[0]),
                g: Double(components[1]),
                b: Double(components[2]),
                a: alpha
            )
        }
        return Lottie.LottieColor(r: 0.141, g: 0.129, b: 0.114, a: 1.0)
    }
}

#else

// MARK: - 引擎 B：纯 SwiftUI Bodymovin / Lottie 矢量解析与 60fps 渲染引擎

@MainActor
private final class LottiePlaybackClock {
    private var lastTickTimestamp: TimeInterval?
    private var smoothedDelta: Double?
    private(set) var elapsedSeconds: Double = 0
    private(set) var reachedPlayOnceEnd: Bool = false

    func reset() {
        lastTickTimestamp = nil
        smoothedDelta = nil
        elapsedSeconds = 0
        reachedPlayOnceEnd = false
    }

    func markPaused() {
        lastTickTimestamp = nil
        smoothedDelta = nil
    }

    func advance(
        to date: Date,
        speed: Double,
        documentDuration: Double,
        loopMode: GrugLottieLoopMode
    ) -> Double {
        let safeDuration = max(0.001, documentDuration)
        let effectiveSpeed = max(0.05, speed)
        let now = date.timeIntervalSinceReferenceDate

        let stepDt: Double
        if let last = lastTickTimestamp {
            let raw = now - last
            if raw <= 0 {
                stepDt = 0
            } else {
                // 单帧时间上限钳制为 50ms，避免后台唤醒或偶发掉帧造成跳帧
                let clamped = min(raw, 1.0 / 20.0)
                if effectiveSpeed < 1.0, let prev = smoothedDelta, clamped >= 0.002, clamped <= 0.045 {
                    // 慢速播放时对微小帧间隔抖动做轻量平滑，确保 60/120Hz 均丝滑无卡顿
                    let filtered = prev * 0.22 + clamped * 0.78
                    smoothedDelta = filtered
                    stepDt = filtered
                } else {
                    smoothedDelta = clamped
                    stepDt = clamped
                }
            }
        } else {
            stepDt = 0
        }
        lastTickTimestamp = now

        if !(loopMode == .playOnce && reachedPlayOnceEnd) {
            elapsedSeconds += stepDt * effectiveSpeed
        }

        switch loopMode {
        case .loop:
            if elapsedSeconds >= safeDuration {
                elapsedSeconds = elapsedSeconds.truncatingRemainder(dividingBy: safeDuration)
            }
            reachedPlayOnceEnd = false
            return max(0.0, min(1.0, elapsedSeconds / safeDuration))

        case .playOnce:
            if elapsedSeconds >= safeDuration {
                elapsedSeconds = safeDuration
                reachedPlayOnceEnd = true
                return 1.0
            }
            reachedPlayOnceEnd = false
            return max(0.0, min(1.0, elapsedSeconds / safeDuration))

        case .autoReverse:
            let cycle = safeDuration * 2.0
            if elapsedSeconds >= cycle {
                elapsedSeconds = elapsedSeconds.truncatingRemainder(dividingBy: cycle)
            }
            reachedPlayOnceEnd = false
            let normalized = elapsedSeconds / safeDuration
            let folded = normalized <= 1.0 ? normalized : (2.0 - normalized)
            return max(0.0, min(1.0, folded))
        }
    }
}

@MainActor
private struct NativeLottieCanvasView: View {

    let asset: GrugLottieAsset
    let resourceURL: URL?
    let loopMode: GrugLottieLoopMode
    let speed: Double
    let tintColor: Color?
    let playTrigger: Int
    let reduceMotion: Bool
    let isActive: Bool

    @State private var clock = LottiePlaybackClock()
    @State private var hasFinishedPlayOnce: Bool = false
    @State private var playOnceSession: Int = 0

    private struct PlayOnceMonitorKey: Equatable, Hashable, Sendable {
        let asset: GrugLottieAsset
        let loopMode: GrugLottieLoopMode
        let playTrigger: Int
        let playOnceSession: Int
        let reduceMotion: Bool
        let isActive: Bool
    }

    private var monitorKey: PlayOnceMonitorKey {
        PlayOnceMonitorKey(
            asset: asset,
            loopMode: loopMode,
            playTrigger: playTrigger,
            playOnceSession: playOnceSession,
            reduceMotion: reduceMotion,
            isActive: isActive
        )
    }

    private var isTimelinePaused: Bool {
        reduceMotion || !isActive || (loopMode == .playOnce && hasFinishedPlayOnce)
    }

    /// 慢速待机循环动效（如底部明日日出、空画布引导箭头）按 30fps 采样即可完全丝滑，
    /// 可降低 120Hz ProMotion 机型约 75% 的空闲 GPU/CPU 唤醒开销。
    private var preferredFrameInterval: Double? {
        (loopMode == .loop && speed < 0.85) ? (1.0 / 30.0) : nil
    }

    var body: some View {
        let resolvedURL = resourceURL ?? asset.resourceURL(in: .main)
        let document = LottieDocumentCache.shared.document(for: asset, url: resolvedURL)
        let playOnceDuration = document?.duration

        TimelineView(.animation(minimumInterval: preferredFrameInterval, paused: isTimelinePaused)) { timeline in
            Canvas { context, size in
                guard let document else { return }
                let frame = currentFrame(for: document, at: timeline.date)
                LottieVectorRenderer.render(
                    document: document,
                    frame: frame,
                    in: &context,
                    canvasSize: size,
                    tintColor: tintColor
                )
            }
        }
        .onChange(of: playTrigger) { _, _ in
            resetPlayback()
        }
        .onChange(of: asset) { _, _ in
            resetPlayback()
        }
        .onChange(of: loopMode) { _, _ in
            resetPlayback()
        }
        .onChange(of: isActive) { _, active in
            if !active {
                clock.markPaused()
            }
        }
        .onChange(of: reduceMotion) { _, reduced in
            if reduced {
                clock.markPaused()
            } else if loopMode == .playOnce {
                resetPlayback()
            }
        }
        .onDisappear {
            clock.markPaused()
        }
        .task(id: monitorKey) {
            guard loopMode == .playOnce,
                  !reduceMotion,
                  isActive,
                  !hasFinishedPlayOnce,
                  let duration = playOnceDuration else {
                return
            }

            while !Task.isCancelled {
                if clock.reachedPlayOnceEnd || clock.elapsedSeconds >= duration - 0.0005 {
                    hasFinishedPlayOnce = true
                    return
                }
                let effectiveSpeed = max(0.05, speed)
                let remaining = max(0.0, duration - clock.elapsedSeconds) / effectiveSpeed
                let sleepStep = min(0.35, max(0.03, remaining + 0.02))
                try? await Task.sleep(for: .seconds(sleepStep))
            }
        }
    }

    private func resetPlayback() {
        clock.reset()
        hasFinishedPlayOnce = false
        playOnceSession &+= 1
    }

    private func currentFrame(for document: LottieDocument, at date: Date) -> Double {
        let span = max(0.001, document.outPoint - document.inPoint)
        if reduceMotion {
            return document.inPoint + asset.restingProgress * span
        }
        if loopMode == .playOnce && hasFinishedPlayOnce {
            return document.outPoint
        }
        if !isActive {
            let safeDuration = max(0.001, document.duration)
            let progress: Double
            switch loopMode {
            case .loop:
                progress = (clock.elapsedSeconds / safeDuration).truncatingRemainder(dividingBy: 1.0)
            case .playOnce:
                progress = min(1.0, clock.elapsedSeconds / safeDuration)
            case .autoReverse:
                let normalized = (clock.elapsedSeconds / safeDuration).truncatingRemainder(dividingBy: 2.0)
                progress = normalized <= 1.0 ? normalized : (2.0 - normalized)
            }
            return document.inPoint + max(0.0, min(1.0, progress)) * span
        }

        let progress = clock.advance(
            to: date,
            speed: speed,
            documentDuration: document.duration,
            loopMode: loopMode
        )
        return document.inPoint + progress * span
    }
}

// MARK: - 内存缓存

private final class LottieDocumentCache: @unchecked Sendable {

    static let shared = LottieDocumentCache()

    private let lock = NSLock()
    private var storage: [String: LottieDocument] = [:]

    private init() {}

    func document(for asset: GrugLottieAsset, url: URL?) -> LottieDocument? {
        guard let url else { return nil }
        let cacheKey = "\(url.path)::\(asset.rawValue)"
        lock.lock()
        if let cached = storage[cacheKey] {
            lock.unlock()
            return cached
        }
        lock.unlock()

        guard let data = try? Data(contentsOf: url),
              let decoded = try? JSONDecoder().decode(LottieDocument.self, from: data) else {
            return nil
        }

        lock.lock()
        storage[cacheKey] = decoded
        lock.unlock()
        return decoded
    }
}

// MARK: - Bodymovin / Lottie JSON 数据模型

private struct LottieDocument: Decodable, Sendable {
    let version: String
    let frameRate: Double
    let inPoint: Double
    let outPoint: Double
    let width: Double
    let height: Double
    let layers: [LottieLayer]
    let layerIndexByInd: [Int: Int]

    var duration: Double {
        max(0.001, (outPoint - inPoint) / max(1.0, frameRate))
    }

    private enum CodingKeys: String, CodingKey {
        case version = "v"
        case frameRate = "fr"
        case inPoint = "ip"
        case outPoint = "op"
        case width = "w"
        case height = "h"
        case layers
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        version = try c.decodeIfPresent(String.self, forKey: .version) ?? "5.7.0"
        frameRate = try c.decodeIfPresent(Double.self, forKey: .frameRate) ?? 60.0
        inPoint = try c.decodeIfPresent(Double.self, forKey: .inPoint) ?? 0.0
        outPoint = try c.decodeIfPresent(Double.self, forKey: .outPoint) ?? 60.0
        width = try c.decodeIfPresent(Double.self, forKey: .width) ?? 200.0
        height = try c.decodeIfPresent(Double.self, forKey: .height) ?? 200.0
        layers = try c.decodeIfPresent([LottieLayer].self, forKey: .layers) ?? []

        var map: [Int: Int] = [:]
        map.reserveCapacity(layers.count)
        for (idx, layer) in layers.enumerated() {
            map[layer.ind] = idx
        }
        layerIndexByInd = map
    }
}

private struct LottieLayer: Decodable, Sendable {
    let ind: Int
    let parent: Int?
    let type: Int
    let inPoint: Double
    let outPoint: Double
    let transform: LottieTransform
    let shapes: [LottieShapeItem]

    private enum CodingKeys: String, CodingKey {
        case ind
        case parent
        case type = "ty"
        case inPoint = "ip"
        case outPoint = "op"
        case transform = "ks"
        case shapes
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        ind = try c.decodeIfPresent(Int.self, forKey: .ind) ?? 0
        parent = try c.decodeIfPresent(Int.self, forKey: .parent)
        type = try c.decodeIfPresent(Int.self, forKey: .type) ?? 4
        inPoint = try c.decodeIfPresent(Double.self, forKey: .inPoint) ?? 0.0
        outPoint = try c.decodeIfPresent(Double.self, forKey: .outPoint) ?? 0.0
        transform = try c.decodeIfPresent(LottieTransform.self, forKey: .transform) ?? .identity
        shapes = try c.decodeIfPresent([LottieShapeItem].self, forKey: .shapes) ?? []
    }
}

private struct LottieTransform: Decodable, Sendable {
    let anchor: LottieVectorProperty
    let position: LottieVectorProperty
    let scale: LottieVectorProperty
    let rotation: LottieScalarProperty
    let opacity: LottieScalarProperty

    static let identity = LottieTransform(
        anchor: .constant([0, 0, 0]),
        position: .constant([0, 0, 0]),
        scale: .constant([100, 100, 100]),
        rotation: .constant(0),
        opacity: .constant(100)
    )

    private enum CodingKeys: String, CodingKey {
        case anchor = "a"
        case position = "p"
        case scale = "s"
        case rotation = "r"
        case opacity = "o"
    }

    init(
        anchor: LottieVectorProperty,
        position: LottieVectorProperty,
        scale: LottieVectorProperty,
        rotation: LottieScalarProperty,
        opacity: LottieScalarProperty
    ) {
        self.anchor = anchor
        self.position = position
        self.scale = scale
        self.rotation = rotation
        self.opacity = opacity
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        anchor = try c.decodeIfPresent(LottieVectorProperty.self, forKey: .anchor) ?? .constant([0, 0, 0])
        position = try c.decodeIfPresent(LottieVectorProperty.self, forKey: .position) ?? .constant([0, 0, 0])
        scale = try c.decodeIfPresent(LottieVectorProperty.self, forKey: .scale) ?? .constant([100, 100, 100])
        rotation = try c.decodeIfPresent(LottieScalarProperty.self, forKey: .rotation) ?? .constant(0)
        opacity = try c.decodeIfPresent(LottieScalarProperty.self, forKey: .opacity) ?? .constant(100)
    }
}

// MARK: - 关键帧与三次贝塞尔缓动插值

private struct LottieEasingHandle: Decodable, Sendable {
    let x: Double
    let y: Double

    private enum CodingKeys: String, CodingKey {
        case x, y
    }

    init(x: Double, y: Double) {
        self.x = x
        self.y = y
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        if let arr = try? c.decode([Double].self, forKey: .x), let first = arr.first {
            x = first
        } else {
            x = (try? c.decode(Double.self, forKey: .x)) ?? 0.5
        }
        if let arr = try? c.decode([Double].self, forKey: .y), let first = arr.first {
            y = first
        } else {
            y = (try? c.decode(Double.self, forKey: .y)) ?? 0.5
        }
    }
}

private struct LottieVectorKeyframe: Decodable, Sendable {
    let time: Double
    let start: [Double]?
    let end: [Double]?
    let hold: Bool
    let outTangent: LottieEasingHandle?
    let inTangent: LottieEasingHandle?

    private enum CodingKeys: String, CodingKey {
        case time = "t"
        case start = "s"
        case end = "e"
        case hold = "h"
        case outTangent = "o"
        case inTangent = "i"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        time = try c.decodeIfPresent(Double.self, forKey: .time) ?? 0.0
        if let arr = try? c.decode([Double].self, forKey: .start) {
            start = arr
        } else if let scalar = try? c.decode(Double.self, forKey: .start) {
            start = [scalar]
        } else {
            start = nil
        }
        if let arr = try? c.decode([Double].self, forKey: .end) {
            end = arr
        } else if let scalar = try? c.decode(Double.self, forKey: .end) {
            end = [scalar]
        } else {
            end = nil
        }
        hold = (try? c.decodeIfPresent(Int.self, forKey: .hold)) == 1
        outTangent = try c.decodeIfPresent(LottieEasingHandle.self, forKey: .outTangent)
        inTangent = try c.decodeIfPresent(LottieEasingHandle.self, forKey: .inTangent)
    }
}

private enum LottieCubicBezierSolver {
    /// 按 Bodymovin 缓动曲线 `P1=(x1,y1), P2=(x2,y2)` 将线性时间 `t` 映射为缓动进度。
    static func evaluate(t: Double, x1: Double, y1: Double, x2: Double, y2: Double) -> Double {
        if t <= 0 { return 0 }
        if t >= 1 { return 1 }
        if abs(x1 - y1) < 1e-5 && abs(x2 - y2) < 1e-5 { return t }

        let cx1 = max(0.0, min(1.0, x1))
        let cx2 = max(0.0, min(1.0, x2))

        @inline(__always)
        func sampleCurve(_ u: Double, _ p1: Double, _ p2: Double) -> Double {
            let inv = 1.0 - u
            return 3.0 * inv * inv * u * p1 + 3.0 * inv * u * u * p2 + u * u * u
        }

        @inline(__always)
        func sampleDerivative(_ u: Double, _ p1: Double, _ p2: Double) -> Double {
            let inv = 1.0 - u
            return 3.0 * inv * inv * p1 + 6.0 * inv * u * (p2 - p1) + 3.0 * u * u * (1.0 - p2)
        }

        // 先尝试牛顿迭代，快速收敛
        var u = t
        for _ in 0..<8 {
            let err = sampleCurve(u, cx1, cx2) - t
            if abs(err) < 1e-6 {
                return sampleCurve(u, y1, y2)
            }
            let d = sampleDerivative(u, cx1, cx2)
            if abs(d) < 1e-6 { break }
            u = max(0.0, min(1.0, u - err / d))
        }

        // 若切线过平，退回单调二分法确保精确收敛
        var lo = 0.0
        var hi = 1.0
        u = t
        for _ in 0..<18 {
            let x = sampleCurve(u, cx1, cx2)
            if abs(x - t) < 1e-6 { break }
            if x < t { lo = u } else { hi = u }
            u = 0.5 * (lo + hi)
        }
        return sampleCurve(u, y1, y2)
    }
}

private struct LottieVectorProperty: Decodable, Sendable {
    let staticValue: [Double]
    let keyframes: [LottieVectorKeyframe]

    static func constant(_ values: [Double]) -> LottieVectorProperty {
        LottieVectorProperty(staticValue: values, keyframes: [])
    }

    private enum CodingKeys: String, CodingKey {
        case animated = "a"
        case value = "k"
    }

    init(staticValue: [Double], keyframes: [LottieVectorKeyframe]) {
        self.staticValue = staticValue
        self.keyframes = keyframes
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let animated = (try? c.decodeIfPresent(Int.self, forKey: .animated)) ?? 0
        if animated == 1, let kfs = try? c.decode([LottieVectorKeyframe].self, forKey: .value) {
            keyframes = kfs
            staticValue = kfs.first?.start ?? [0, 0, 0]
        } else if let arr = try? c.decode([Double].self, forKey: .value) {
            staticValue = arr
            keyframes = []
        } else if let scalar = try? c.decode(Double.self, forKey: .value) {
            staticValue = [scalar]
            keyframes = []
        } else {
            staticValue = [0, 0, 0]
            keyframes = []
        }
    }

    func value(at frame: Double) -> [Double] {
        guard !keyframes.isEmpty else { return staticValue }
        if frame <= keyframes[0].time {
            return keyframes[0].start ?? staticValue
        }
        for idx in 0..<(keyframes.count - 1) {
            let curr = keyframes[idx]
            let next = keyframes[idx + 1]
            guard frame <= next.time else { continue }
            let startVec = curr.start ?? staticValue
            if curr.hold || next.time <= curr.time {
                return startVec
            }
            let endVec = next.start ?? curr.end ?? startVec
            let rawT = max(0.0, min(1.0, (frame - curr.time) / (next.time - curr.time)))
            let easedT: Double
            if let o = curr.outTangent, let i = curr.inTangent {
                easedT = LottieCubicBezierSolver.evaluate(t: rawT, x1: o.x, y1: o.y, x2: i.x, y2: i.y)
            } else {
                easedT = rawT
            }
            let count = min(startVec.count, endVec.count)
            var result: [Double] = []
            result.reserveCapacity(count)
            for j in 0..<count {
                result.append(startVec[j] + (endVec[j] - startVec[j]) * easedT)
            }
            return result
        }
        if let last = keyframes.last {
            if let s = last.start { return s }
            if keyframes.count >= 2, let prevEnd = keyframes[keyframes.count - 2].end {
                return prevEnd
            }
        }
        return staticValue
    }

    func point(at frame: Double) -> CGPoint {
        let v = value(at: frame)
        return CGPoint(
            x: v.count > 0 ? v[0] : 0,
            y: v.count > 1 ? v[1] : 0
        )
    }

    func scaleSize(at frame: Double) -> CGSize {
        let v = value(at: frame)
        return CGSize(
            width: v.count > 0 ? v[0] : 100,
            height: v.count > 1 ? v[1] : 100
        )
    }
}

private struct LottieScalarProperty: Decodable, Sendable {
    let vector: LottieVectorProperty

    static func constant(_ value: Double) -> LottieScalarProperty {
        LottieScalarProperty(vector: .constant([value]))
    }

    init(vector: LottieVectorProperty) {
        self.vector = vector
    }

    init(from decoder: Decoder) throws {
        vector = try LottieVectorProperty(from: decoder)
    }

    func value(at frame: Double) -> Double {
        vector.value(at: frame).first ?? 0.0
    }
}

private struct LottieColorProperty: Decodable, Sendable {
    let vector: LottieVectorProperty

    static let defaultInk = LottieColorProperty(vector: .constant([0.141, 0.129, 0.114, 1.0]))

    init(vector: LottieVectorProperty) {
        self.vector = vector
    }

    init(from decoder: Decoder) throws {
        vector = try LottieVectorProperty(from: decoder)
    }

    func color(at frame: Double, tintColor: Color?, opacity: Double) -> Color {
        let clampedOpacity = max(0.0, min(1.0, opacity))
        if let tintColor {
            return tintColor.opacity(clampedOpacity)
        }
        let c = vector.value(at: frame)
        let r = c.count > 0 ? c[0] : 0.141
        let g = c.count > 1 ? c[1] : 0.129
        let b = c.count > 2 ? c[2] : 0.114
        let a = c.count > 3 ? c[3] : 1.0
        return Color(.sRGB, red: r, green: g, blue: b, opacity: a * clampedOpacity)
    }
}

// MARK: - 矢量形状模型（gr / sh / el / rc / st / fl / tm / tr）

private struct LottieBezierData: Decodable, Sendable {
    let closed: Bool
    let vertices: [[Double]]
    let inTangents: [[Double]]
    let outTangents: [[Double]]

    private enum CodingKeys: String, CodingKey {
        case closed = "c"
        case vertices = "v"
        case inTangents = "i"
        case outTangents = "o"
    }

    init(closed: Bool, vertices: [[Double]], inTangents: [[Double]], outTangents: [[Double]]) {
        self.closed = closed
        self.vertices = vertices
        self.inTangents = inTangents
        self.outTangents = outTangents
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        closed = try c.decodeIfPresent(Bool.self, forKey: .closed) ?? false
        vertices = try c.decodeIfPresent([[Double]].self, forKey: .vertices) ?? []
        inTangents = try c.decodeIfPresent([[Double]].self, forKey: .inTangents) ?? []
        outTangents = try c.decodeIfPresent([[Double]].self, forKey: .outTangents) ?? []
    }

    func toPath() -> Path {
        var path = Path()
        let count = vertices.count
        guard count >= 2, inTangents.count >= count, outTangents.count >= count else {
            return path
        }

        func pt(_ arr: [Double]) -> CGPoint {
            CGPoint(x: arr.count > 0 ? arr[0] : 0, y: arr.count > 1 ? arr[1] : 0)
        }

        let first = pt(vertices[0])
        path.move(to: first)

        for idx in 1..<count {
            let prevV = pt(vertices[idx - 1])
            let prevO = pt(outTangents[idx - 1])
            let currV = pt(vertices[idx])
            let currI = pt(inTangents[idx])
            let c1 = CGPoint(x: prevV.x + prevO.x, y: prevV.y + prevO.y)
            let c2 = CGPoint(x: currV.x + currI.x, y: currV.y + currI.y)
            path.addCurve(to: currV, control1: c1, control2: c2)
        }

        if closed {
            let lastV = pt(vertices[count - 1])
            let lastO = pt(outTangents[count - 1])
            let firstI = pt(inTangents[0])
            let c1 = CGPoint(x: lastV.x + lastO.x, y: lastV.y + lastO.y)
            let c2 = CGPoint(x: first.x + firstI.x, y: first.y + firstI.y)
            path.addCurve(to: first, control1: c1, control2: c2)
            path.closeSubpath()
        }
        return path
    }

    static func interpolate(_ a: LottieBezierData, _ b: LottieBezierData, t: Double) -> LottieBezierData {
        guard a.vertices.count == b.vertices.count,
              a.inTangents.count == b.inTangents.count,
              a.outTangents.count == b.outTangents.count else {
            return t < 0.5 ? a : b
        }
        func lerpPairs(_ lhs: [[Double]], _ rhs: [[Double]]) -> [[Double]] {
            zip(lhs, rhs).map { p, q in
                zip(p, q).map { $0 + ($1 - $0) * t }
            }
        }
        return LottieBezierData(
            closed: a.closed,
            vertices: lerpPairs(a.vertices, b.vertices),
            inTangents: lerpPairs(a.inTangents, b.inTangents),
            outTangents: lerpPairs(a.outTangents, b.outTangents)
        )
    }
}

private struct LottieShapeKeyframe: Decodable, Sendable {
    let time: Double
    let start: LottieBezierData?
    let end: LottieBezierData?
    let hold: Bool
    let outTangent: LottieEasingHandle?
    let inTangent: LottieEasingHandle?

    private enum CodingKeys: String, CodingKey {
        case time = "t"
        case start = "s"
        case end = "e"
        case hold = "h"
        case outTangent = "o"
        case inTangent = "i"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        time = try c.decodeIfPresent(Double.self, forKey: .time) ?? 0.0
        if let arr = try? c.decode([LottieBezierData].self, forKey: .start) {
            start = arr.first
        } else {
            start = try? c.decode(LottieBezierData.self, forKey: .start)
        }
        if let arr = try? c.decode([LottieBezierData].self, forKey: .end) {
            end = arr.first
        } else {
            end = try? c.decode(LottieBezierData.self, forKey: .end)
        }
        hold = (try? c.decodeIfPresent(Int.self, forKey: .hold)) == 1
        outTangent = try c.decodeIfPresent(LottieEasingHandle.self, forKey: .outTangent)
        inTangent = try c.decodeIfPresent(LottieEasingHandle.self, forKey: .inTangent)
    }
}

private struct LottieShapeProperty: Decodable, Sendable {
    let staticShape: LottieBezierData?
    let keyframes: [LottieShapeKeyframe]

    private enum CodingKeys: String, CodingKey {
        case animated = "a"
        case value = "k"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let animated = (try? c.decodeIfPresent(Int.self, forKey: .animated)) ?? 0
        if animated == 1, let kfs = try? c.decode([LottieShapeKeyframe].self, forKey: .value) {
            keyframes = kfs
            staticShape = kfs.first?.start
        } else {
            staticShape = try? c.decode(LottieBezierData.self, forKey: .value)
            keyframes = []
        }
    }

    func path(at frame: Double) -> Path {
        guard !keyframes.isEmpty else {
            return staticShape?.toPath() ?? Path()
        }
        if frame <= keyframes[0].time {
            return (keyframes[0].start ?? staticShape)?.toPath() ?? Path()
        }
        for idx in 0..<(keyframes.count - 1) {
            let curr = keyframes[idx]
            let next = keyframes[idx + 1]
            guard frame <= next.time else { continue }
            guard let s = curr.start ?? staticShape else { return Path() }
            if curr.hold || next.time <= curr.time {
                return s.toPath()
            }
            guard let e = next.start ?? curr.end else { return s.toPath() }
            let rawT = max(0.0, min(1.0, (frame - curr.time) / (next.time - curr.time)))
            let easedT: Double
            if let o = curr.outTangent, let i = curr.inTangent {
                easedT = LottieCubicBezierSolver.evaluate(t: rawT, x1: o.x, y1: o.y, x2: i.x, y2: i.y)
            } else {
                easedT = rawT
            }
            return LottieBezierData.interpolate(s, e, t: easedT).toPath()
        }
        return (keyframes.last?.start ?? staticShape)?.toPath() ?? Path()
    }
}

private struct LottieEllipse: Decodable, Sendable {
    let direction: Int
    let position: LottieVectorProperty
    let size: LottieVectorProperty

    private enum CodingKeys: String, CodingKey {
        case direction = "d"
        case position = "p"
        case size = "s"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        direction = try c.decodeIfPresent(Int.self, forKey: .direction) ?? 1
        position = try c.decodeIfPresent(LottieVectorProperty.self, forKey: .position) ?? .constant([0, 0])
        size = try c.decodeIfPresent(LottieVectorProperty.self, forKey: .size) ?? .constant([0, 0])
    }

    func path(at frame: Double) -> Path {
        let center = position.point(at: frame)
        let dims = size.value(at: frame)
        let rx = (dims.count > 0 ? dims[0] : 0) * 0.5
        let ry = (dims.count > 1 ? dims[1] : 0) * 0.5
        guard rx > 0.001, ry > 0.001 else { return Path() }

        // 按 Bodymovin 规范从 12 点钟方向顺时针构造 4 段三次贝塞尔，保证 Trim Path 起点与官方 Lottie 一致
        let kappa = 0.552284749831
        let kx = rx * kappa
        let ky = ry * kappa

        let top = CGPoint(x: center.x, y: center.y - ry)
        let right = CGPoint(x: center.x + rx, y: center.y)
        let bottom = CGPoint(x: center.x, y: center.y + ry)
        let left = CGPoint(x: center.x - rx, y: center.y)

        var path = Path()
        path.move(to: top)
        if direction == 3 {
            path.addCurve(to: left, control1: CGPoint(x: center.x - kx, y: center.y - ry), control2: CGPoint(x: center.x - rx, y: center.y - ky))
            path.addCurve(to: bottom, control1: CGPoint(x: center.x - rx, y: center.y + ky), control2: CGPoint(x: center.x - kx, y: center.y + ry))
            path.addCurve(to: right, control1: CGPoint(x: center.x + kx, y: center.y + ry), control2: CGPoint(x: center.x + rx, y: center.y + ky))
            path.addCurve(to: top, control1: CGPoint(x: center.x + rx, y: center.y - ky), control2: CGPoint(x: center.x + kx, y: center.y - ry))
        } else {
            path.addCurve(to: right, control1: CGPoint(x: center.x + kx, y: center.y - ry), control2: CGPoint(x: center.x + rx, y: center.y - ky))
            path.addCurve(to: bottom, control1: CGPoint(x: center.x + rx, y: center.y + ky), control2: CGPoint(x: center.x + kx, y: center.y + ry))
            path.addCurve(to: left, control1: CGPoint(x: center.x - kx, y: center.y + ry), control2: CGPoint(x: center.x - rx, y: center.y + ky))
            path.addCurve(to: top, control1: CGPoint(x: center.x - rx, y: center.y - ky), control2: CGPoint(x: center.x - kx, y: center.y - ry))
        }
        path.closeSubpath()
        return path
    }
}

private struct LottieRect: Decodable, Sendable {
    let position: LottieVectorProperty
    let size: LottieVectorProperty
    let cornerRadius: LottieScalarProperty

    private enum CodingKeys: String, CodingKey {
        case position = "p"
        case size = "s"
        case cornerRadius = "r"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        position = try c.decodeIfPresent(LottieVectorProperty.self, forKey: .position) ?? .constant([0, 0])
        size = try c.decodeIfPresent(LottieVectorProperty.self, forKey: .size) ?? .constant([0, 0])
        cornerRadius = try c.decodeIfPresent(LottieScalarProperty.self, forKey: .cornerRadius) ?? .constant(0)
    }

    func path(at frame: Double) -> Path {
        let center = position.point(at: frame)
        let dims = size.value(at: frame)
        let w = dims.count > 0 ? dims[0] : 0
        let h = dims.count > 1 ? dims[1] : 0
        let r = min(cornerRadius.value(at: frame), min(w, h) * 0.5)
        let rect = CGRect(x: center.x - w * 0.5, y: center.y - h * 0.5, width: w, height: h)
        return Path(roundedRect: rect, cornerRadius: max(0, r))
    }
}

private struct LottieStroke: Decodable, Sendable {
    let color: LottieColorProperty
    let opacity: LottieScalarProperty
    let width: LottieScalarProperty
    let lineCap: Int
    let lineJoin: Int
    let miterLimit: Double

    private enum CodingKeys: String, CodingKey {
        case color = "c"
        case opacity = "o"
        case width = "w"
        case lineCap = "lc"
        case lineJoin = "lj"
        case miterLimit = "ml"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        color = try c.decodeIfPresent(LottieColorProperty.self, forKey: .color) ?? .defaultInk
        opacity = try c.decodeIfPresent(LottieScalarProperty.self, forKey: .opacity) ?? .constant(100)
        width = try c.decodeIfPresent(LottieScalarProperty.self, forKey: .width) ?? .constant(2)
        lineCap = try c.decodeIfPresent(Int.self, forKey: .lineCap) ?? 2
        lineJoin = try c.decodeIfPresent(Int.self, forKey: .lineJoin) ?? 2
        miterLimit = try c.decodeIfPresent(Double.self, forKey: .miterLimit) ?? 4.0
    }

    var cgLineCap: CGLineCap {
        switch lineCap {
        case 1: return .butt
        case 3: return .square
        default: return .round
        }
    }

    var cgLineJoin: CGLineJoin {
        switch lineJoin {
        case 1: return .miter
        case 3: return .bevel
        default: return .round
        }
    }
}

private struct LottieFill: Decodable, Sendable {
    let color: LottieColorProperty
    let opacity: LottieScalarProperty
    let fillRule: Int

    private enum CodingKeys: String, CodingKey {
        case color = "c"
        case opacity = "o"
        case fillRule = "r"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        color = try c.decodeIfPresent(LottieColorProperty.self, forKey: .color) ?? .defaultInk
        opacity = try c.decodeIfPresent(LottieScalarProperty.self, forKey: .opacity) ?? .constant(100)
        fillRule = try c.decodeIfPresent(Int.self, forKey: .fillRule) ?? 1
    }
}

private struct LottieTrimPath: Decodable, Sendable {
    let start: LottieScalarProperty
    let end: LottieScalarProperty
    let offset: LottieScalarProperty
    let mode: Int

    private enum CodingKeys: String, CodingKey {
        case start = "s"
        case end = "e"
        case offset = "o"
        case mode = "m"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        start = try c.decodeIfPresent(LottieScalarProperty.self, forKey: .start) ?? .constant(0)
        end = try c.decodeIfPresent(LottieScalarProperty.self, forKey: .end) ?? .constant(100)
        offset = try c.decodeIfPresent(LottieScalarProperty.self, forKey: .offset) ?? .constant(0)
        mode = try c.decodeIfPresent(Int.self, forKey: .mode) ?? 1
    }

    func apply(to path: Path, at frame: Double) -> Path {
        let rawS = start.value(at: frame) / 100.0
        let rawE = end.value(at: frame) / 100.0
        let lo = min(rawS, rawE)
        let hi = max(rawS, rawE)
        let span = hi - lo
        if span <= 0.0001 {
            return Path()
        }
        if span >= 0.9999 {
            return path
        }

        let offsetFrac = (offset.value(at: frame) / 360.0).truncatingRemainder(dividingBy: 1.0)
        var f0 = (lo + offsetFrac).truncatingRemainder(dividingBy: 1.0)
        if f0 < 0 { f0 += 1.0 }
        let f1 = f0 + span

        if f1 <= 1.0 {
            let from = CGFloat(max(0.0, min(1.0, f0)))
            let to = CGFloat(max(from, min(1.0, f1)))
            guard to - from > 0.0001 else { return Path() }
            return path.trimmedPath(from: from, to: to)
        }

        let firstFrom = CGFloat(max(0.0, min(1.0, f0)))
        var combined = (1.0 - firstFrom > 0.0001) ? path.trimmedPath(from: firstFrom, to: 1.0) : Path()
        let wrapTo = CGFloat(max(0.0, min(1.0, f1 - 1.0)))
        if wrapTo > 0.0001 {
            combined.addPath(path.trimmedPath(from: 0.0, to: wrapTo))
        }
        return combined
    }
}

private struct LottieShapeGroup: Decodable, Sendable {
    let items: [LottieShapeItem]

    private enum CodingKeys: String, CodingKey {
        case items = "it"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        items = try c.decodeIfPresent([LottieShapeItem].self, forKey: .items) ?? []
    }
}

private enum LottieShapeItem: Decodable, Sendable {
    case group(LottieShapeGroup)
    case path(LottieShapeProperty)
    case ellipse(LottieEllipse)
    case rect(LottieRect)
    case stroke(LottieStroke)
    case fill(LottieFill)
    case trim(LottieTrimPath)
    case transform(LottieTransform)
    case unknown

    private enum TypeKey: String, CodingKey {
        case type = "ty"
        case shape = "ks"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: TypeKey.self)
        let type = (try? c.decode(String.self, forKey: .type)) ?? ""
        switch type {
        case "gr":
            self = .group(try LottieShapeGroup(from: decoder))
        case "sh":
            let prop = try c.decode(LottieShapeProperty.self, forKey: .shape)
            self = .path(prop)
        case "el":
            self = .ellipse(try LottieEllipse(from: decoder))
        case "rc":
            self = .rect(try LottieRect(from: decoder))
        case "st":
            self = .stroke(try LottieStroke(from: decoder))
        case "fl":
            self = .fill(try LottieFill(from: decoder))
        case "tm":
            self = .trim(try LottieTrimPath(from: decoder))
        case "tr":
            self = .transform(try LottieTransform(from: decoder))
        default:
            self = .unknown
        }
    }
}

// MARK: - Canvas 矢量渲染器

private enum LottieVectorRenderer {

    static func render(
        document: LottieDocument,
        frame: Double,
        in context: inout GraphicsContext,
        canvasSize: CGSize,
        tintColor: Color?
    ) {
        guard canvasSize.width > 1, canvasSize.height > 1 else { return }

        let docW = max(1.0, CGFloat(document.width))
        let docH = max(1.0, CGFloat(document.height))
        let scale = min(canvasSize.width / docW, canvasSize.height / docH)
        let offsetX = (canvasSize.width - docW * scale) * 0.5
        let offsetY = (canvasSize.height - docH * scale) * 0.5

        var rootContext = context
        rootContext.translateBy(x: offsetX, y: offsetY)
        rootContext.scaleBy(x: scale, y: scale)

        // Bodymovin 图层数组中 index 0 在最顶层，因此倒序从底层画到顶层
        for layer in document.layers.reversed() {
            guard layer.type == 4 else { continue }
            guard isLayerVisible(layer, at: frame, documentOutPoint: document.outPoint) else { continue }

            let layerOpacity = max(0.0, min(1.0, layer.transform.opacity.value(at: frame) / 100.0))
            guard layerOpacity > 0.001 else { continue }

            var layerContext = rootContext
            applyLayerHierarchyTransform(
                for: layer,
                in: document,
                frame: frame,
                context: &layerContext
            )
            layerContext.opacity *= layerOpacity

            renderShapeItems(
                layer.shapes,
                in: &layerContext,
                frame: frame,
                tintColor: tintColor
            )
        }
    }

    private static func isLayerVisible(_ layer: LottieLayer, at frame: Double, documentOutPoint: Double) -> Bool {
        if frame < layer.inPoint { return false }
        if frame < layer.outPoint { return true }
        // 停留在整支动画末帧（如 playOnce 结束）时保留覆盖到文档末帧的图层
        return abs(frame - documentOutPoint) < 0.001 && layer.outPoint >= documentOutPoint - 0.001
    }

    private static func applyLayerHierarchyTransform(
        for layer: LottieLayer,
        in document: LottieDocument,
        frame: Double,
        context: inout GraphicsContext
    ) {
        var chain: [LottieLayer] = [layer]
        var cursor = layer
        var depth = 0
        while let parentInd = cursor.parent,
              depth < 16,
              let parentIdx = document.layerIndexByInd[parentInd] {
            let parentLayer = document.layers[parentIdx]
            chain.append(parentLayer)
            cursor = parentLayer
            depth += 1
        }
        // 从最顶层祖先依次向子图层施加几何变换（After Effects 父子变换不传递 opacity）
        for item in chain.reversed() {
            applyGeometricTransform(item.transform, at: frame, to: &context)
        }
    }

    private static func applyGeometricTransform(
        _ transform: LottieTransform,
        at frame: Double,
        to context: inout GraphicsContext
    ) {
        let p = transform.position.point(at: frame)
        let a = transform.anchor.point(at: frame)
        let s = transform.scale.scaleSize(at: frame)
        let r = transform.rotation.value(at: frame)

        context.translateBy(x: p.x, y: p.y)
        if abs(r) > 0.0001 {
            context.rotate(by: .degrees(r))
        }
        let sx = s.width / 100.0
        let sy = s.height / 100.0
        if abs(sx - 1.0) > 0.0001 || abs(sy - 1.0) > 0.0001 {
            context.scaleBy(x: sx, y: sy)
        }
        if abs(a.x) > 0.0001 || abs(a.y) > 0.0001 {
            context.translateBy(x: -a.x, y: -a.y)
        }
    }

    private static func renderShapeItems(
        _ items: [LottieShapeItem],
        in context: inout GraphicsContext,
        frame: Double,
        tintColor: Color?
    ) {
        var localContext = context

        // 1. 组内变换 `tr`
        for item in items {
            if case .transform(let tr) = item {
                let op = max(0.0, min(1.0, tr.opacity.value(at: frame) / 100.0))
                if op <= 0.001 { return }
                applyGeometricTransform(tr, at: frame, to: &localContext)
                localContext.opacity *= op
            }
        }

        // 2. 收集本层级的路径几何、Trim Path 修饰器与绘制算子
        var rawPaths: [Path] = []
        var trims: [LottieTrimPath] = []
        var paints: [LottieShapeItem] = []
        var childGroups: [LottieShapeGroup] = []

        for item in items {
            switch item {
            case .group(let grp):
                childGroups.append(grp)
            case .path(let prop):
                let p = prop.path(at: frame)
                if !p.isEmpty { rawPaths.append(p) }
            case .ellipse(let el):
                let p = el.path(at: frame)
                if !p.isEmpty { rawPaths.append(p) }
            case .rect(let rc):
                let p = rc.path(at: frame)
                if !p.isEmpty { rawPaths.append(p) }
            case .trim(let tm):
                trims.append(tm)
            case .stroke, .fill:
                paints.append(item)
            case .transform, .unknown:
                break
            }
        }

        // 3. 递归渲染嵌套子组（倒序：后项在下、前项在上）
        for grp in childGroups.reversed() {
            renderShapeItems(grp.items, in: &localContext, frame: frame, tintColor: tintColor)
        }

        guard !rawPaths.isEmpty, !paints.isEmpty else { return }

        // 4. 对本组几何路径依次应用 Trim Path
        var trimmedPaths = rawPaths
        for trim in trims {
            trimmedPaths = trimmedPaths.compactMap { path in
                let result = trim.apply(to: path, at: frame)
                return result.isEmpty ? nil : result
            }
        }
        guard !trimmedPaths.isEmpty else { return }

        // 5. 按 Bodymovin 画家顺序倒序执行 Fill / Stroke（保证 Stroke 盖在 Fill 上）
        for paint in paints.reversed() {
            switch paint {
            case .fill(let fill):
                let alpha = fill.opacity.value(at: frame) / 100.0
                guard alpha > 0.001 else { continue }
                let color = fill.color.color(at: frame, tintColor: tintColor, opacity: alpha)
                let style = FillStyle(eoFill: fill.fillRule == 2)
                for path in trimmedPaths {
                    localContext.fill(path, with: .color(color), style: style)
                }
            case .stroke(let stroke):
                let alpha = stroke.opacity.value(at: frame) / 100.0
                let lineWidth = stroke.width.value(at: frame)
                guard alpha > 0.001, lineWidth > 0.05 else { continue }
                let color = stroke.color.color(at: frame, tintColor: tintColor, opacity: alpha)
                let style = StrokeStyle(
                    lineWidth: CGFloat(lineWidth),
                    lineCap: stroke.cgLineCap,
                    lineJoin: stroke.cgLineJoin,
                    miterLimit: CGFloat(stroke.miterLimit)
                )
                for path in trimmedPaths {
                    localContext.stroke(path, with: .color(color), style: style)
                }
            default:
                break
            }
        }
    }
}

#endif
