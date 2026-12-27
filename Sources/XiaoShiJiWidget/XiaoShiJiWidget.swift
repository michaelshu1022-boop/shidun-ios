//
//  XiaoShiJiWidget.swift
//  小石记 · XiaoShiJiWidget
//
//  桌面与锁屏「今日小石」小组件（Grug 极简呼吸感风格，覆盖全 6 种尺寸）：
//    - 桌面小号（.systemSmall）：纯色纸面 + 轻纸粒 + 左对齐大字手写语录 + 左下角极简落款 `小石记 · M.d`
//    - 桌面中号（.systemMedium）：左 64% 大字手写语录 + 右 36% 当日手绘拍立得照片 / 单色涂鸦 / 手绘叠石 + 左下角 `小石记 · M.d`
//    - 桌面大号（.systemLarge）：上半屏留白舞台（支持拍立得照片、单色涂鸦及二者拼贴，无内容时为手绘叠石与当日小图标）+ 下半屏大字手写语录与 `小石记 · M.d`
//    - 锁屏矩形（.accessoryRectangular）：透明底 + 手绘小图标与 `小石记 · M.d` + 高可读手写语录
//    - 锁屏圆形（.accessoryCircular）：AccessoryWidgetBackground 内迷你手绘叠石 + 当日日期号（如 `27`）
//    - 锁屏内联（.accessoryInline）：时间上方单行日出符号 + 今日语录精简预览
//
//  采用 AppIntentConfiguration 支持逐个小组件独立换纸色（10 套含薰衣草紫）与开关涂鸦/照片；
//  只依赖 WidgetKit / SwiftUI / UIKit / AppIntents 与 Sources/Shared，
//  直接读取 App Group 轻量涂鸦缓存 PNG 与轻量照片 JPEG（≤ 480px），内存占用极低。
//

import AppIntents
import OSLog
import SwiftUI
import UIKit
import WidgetKit

// MARK: - 时间线条目

struct WidgetPhotoSlot: Hashable, Sendable {
    let slotIndex: Int
    let path: String
    let normX: Double
    let normY: Double
    let angle: Double
    let isScattered: Bool
}

struct WisdomEntry: TimelineEntry, Sendable {
    let date: Date
    let dayNumber: Int
    let text: String
    let gloss: String?
    let source: String?
    let dayLabel: String
    let compactDateLabel: String
    let surface: PaperSurface
    let doodlePath: String?
    let photoSlots: [WidgetPhotoSlot]
    let totalPhotoCount: Int
    let showsDoodle: Bool

    init(
        date: Date,
        dayNumber: Int,
        text: String,
        gloss: String? = nil,
        source: String? = nil,
        dayLabel: String,
        compactDateLabel: String,
        surface: PaperSurface,
        doodlePath: String?,
        photoSlots: [WidgetPhotoSlot],
        totalPhotoCount: Int,
        showsDoodle: Bool
    ) {
        self.date = date
        self.dayNumber = dayNumber
        self.text = text
        self.gloss = gloss
        self.source = source
        self.dayLabel = dayLabel
        self.compactDateLabel = compactDateLabel
        self.surface = surface
        self.doodlePath = doodlePath
        self.photoSlots = photoSlots
        self.totalPhotoCount = totalPhotoCount
        self.showsDoodle = showsDoodle
    }

    /// 兼容读取顶层单图路径。
    var photoPath: String? {
        photoSlots.last?.path
    }

    /// Grug 风格极简点分日期（如 `5.11` / `12.27`），用于左下角手写落款 `小石记 · M.d`。
    var dotDateLabel: String {
        compactDateLabel.replacingOccurrences(of: "/", with: ".")
    }

    /// 方案 B 落款：有出处时呈现 `《大学》 · 小石记 12.27`，否则 `小石记 · 12.27`。
    var signatureLabel: String {
        if let source, !source.isEmpty {
            return "\(source) · 小石记 \(dotDateLabel)"
        }
        return "小石记 · \(dotDateLabel)"
    }

    /// 紧凑落款（小号小组件）：有出处时呈现 `《大学》 · 12.27`。
    var compactSignatureLabel: String {
        if let source, !source.isEmpty {
            return "\(source) · \(dotDateLabel)"
        }
        return "小石记 · \(dotDateLabel)"
    }

    /// 当日公历日期号（如 `"27"`），用于锁屏圆形小组件。
    var dayOfMonthLabel: String {
        var gregorian = Calendar(identifier: .gregorian)
        gregorian.timeZone = Calendar.autoupdatingCurrent.timeZone
        let day = gregorian.component(.day, from: date)
        return "\(day)"
    }
}

// MARK: - AppIntent 时间线提供者

struct WisdomProvider: AppIntentTimelineProvider {
    typealias Entry = WisdomEntry
    typealias Intent = XiaoShiJiWidgetIntent

    func placeholder(in context: Context) -> WisdomEntry {
        let now = Date()
        let daily = DailyWisdom(calendar: .autoupdatingCurrent)
        let first = WisdomLibrary.all.first ?? .placeholder
        return WisdomEntry(
            date: now,
            dayNumber: daily.dayNumber(of: now),
            text: first.text,
            gloss: first.gloss,
            source: first.source,
            dayLabel: DateLabels.day(now),
            compactDateLabel: DateLabels.compactDay(now),
            surface: .lavender,
            doodlePath: nil,
            photoSlots: [],
            totalPhotoCount: 0,
            showsDoodle: true
        )
    }

    func snapshot(for configuration: XiaoShiJiWidgetIntent, in context: Context) async -> WisdomEntry {
        entry(for: Date(), configuration: configuration)
    }

    func timeline(for configuration: XiaoShiJiWidgetIntent, in context: Context) async -> Timeline<WisdomEntry> {
        let now = Date()
        let daily = DailyWisdom(calendar: .autoupdatingCurrent)
        let resolvedSurface = resolveSurface(for: configuration)
        let upcoming = daily.upcoming(from: now, days: 7)

        let entries = upcoming.map { item -> WisdomEntry in
            let dayNum = daily.dayNumber(of: item.date)
            let photos = configuration.showsDoodle
                ? existingPhotos(forDayNumber: dayNum)
                : (slots: [], totalCount: 0)
            return WisdomEntry(
                date: item.date,
                dayNumber: dayNum,
                text: item.wisdom.text,
                gloss: item.wisdom.gloss,
                source: item.wisdom.source,
                dayLabel: DateLabels.day(item.date),
                compactDateLabel: DateLabels.compactDay(item.date),
                surface: resolvedSurface,
                doodlePath: configuration.showsDoodle ? existingDoodlePath(forDayNumber: dayNum) : nil,
                photoSlots: photos.slots,
                totalPhotoCount: photos.totalCount,
                showsDoodle: configuration.showsDoodle
            )
        }

        let nextRefresh = entries.dropFirst().first?.date ?? now.addingTimeInterval(60 * 60 * 24)
        return Timeline(entries: entries, policy: .after(nextRefresh))
    }

    private func entry(for date: Date, configuration: XiaoShiJiWidgetIntent) -> WisdomEntry {
        let daily = DailyWisdom(calendar: .autoupdatingCurrent)
        let resolvedSurface = resolveSurface(for: configuration)
        let wisdom = daily.wisdom(on: date)
        let dayNum = daily.dayNumber(of: date)
        let photos = configuration.showsDoodle
            ? existingPhotos(forDayNumber: dayNum)
            : (slots: [], totalCount: 0)

        return WisdomEntry(
            date: date,
            dayNumber: dayNum,
            text: wisdom.text,
            gloss: wisdom.gloss,
            source: wisdom.source,
            dayLabel: DateLabels.day(date),
            compactDateLabel: DateLabels.compactDay(date),
            surface: resolvedSurface,
            doodlePath: configuration.showsDoodle ? existingDoodlePath(forDayNumber: dayNum) : nil,
            photoSlots: photos.slots,
            totalPhotoCount: photos.totalCount,
            showsDoodle: configuration.showsDoodle
        )
    }

    private static let logger = Logger(subsystem: "com.example.xiaoshiji", category: "Widget")

    private func resolveSurface(for configuration: XiaoShiJiWidgetIntent) -> PaperSurface {
        let appSurface = PreferencesStore.snapshot().surface
        return configuration.surface.resolvedSurface(fallback: appSurface)
    }

    private func existingDoodlePath(forDayNumber dayNumber: Int) -> String? {
        AppGroup.existingWidgetDoodleURL(dayNumber: dayNumber)?.path
    }

    private func existingPhotos(forDayNumber dayNumber: Int) -> (slots: [WidgetPhotoSlot], totalCount: Int) {
        let fm = FileManager.default

        for containerBase in AppGroup.accessibleContainerURLs {
            let manifestURL = AppGroup.widgetPhotoManifestURL(dayNumber: dayNumber, in: containerBase)
            if let data = try? Data(contentsOf: manifestURL),
               let manifest = try? JSONDecoder().decode(WidgetPhotoManifest.self, from: data) {
                var slots: [WidgetPhotoSlot] = []
                slots.reserveCapacity(manifest.items.count)
                for item in manifest.items.prefix(AppGroup.maxWidgetPhotosPerDay) {
                    let photoURL = AppGroup.widgetPhotoURL(dayNumber: dayNumber, index: item.index, in: containerBase)
                    guard fm.fileExists(atPath: photoURL.path) else { continue }
                    slots.append(
                        WidgetPhotoSlot(
                            slotIndex: item.index,
                            path: photoURL.path,
                            normX: item.normX,
                            normY: item.normY,
                            angle: item.angle,
                            isScattered: item.isScattered
                        )
                    )
                }
                if !slots.isEmpty {
                    Self.logger.debug("Widget loaded \(slots.count, privacy: .public) manifest photos for day \(dayNumber, privacy: .public) via \(AppGroup.activeIdentifier, privacy: .public)")
                    return (slots, max(manifest.totalCount, slots.count))
                }
            }

            // 无 manifest 时按槽位编号回退扫描
            var indexedSlots: [WidgetPhotoSlot] = []
            for idx in 0..<AppGroup.maxWidgetPhotosPerDay {
                let url = AppGroup.widgetPhotoURL(dayNumber: dayNumber, index: idx, in: containerBase)
                if fm.fileExists(atPath: url.path) {
                    indexedSlots.append(
                        WidgetPhotoSlot(slotIndex: idx, path: url.path, normX: 0, normY: 0, angle: 0, isScattered: false)
                    )
                }
            }
            if !indexedSlots.isEmpty {
                return (indexedSlots, indexedSlots.count)
            }

            // 兼容旧版单图缓存 `day-<N>.jpg`
            let legacyURL = AppGroup.widgetPhotoURL(dayNumber: dayNumber, in: containerBase)
            if fm.fileExists(atPath: legacyURL.path) {
                let slot = WidgetPhotoSlot(slotIndex: 0, path: legacyURL.path, normX: 0, normY: 0, angle: 0, isScattered: false)
                return ([slot], 1)
            }
        }

        // 双通道兜底：共享 UserDefaults 多图副本（规避文件保护或目录延迟）
        if let fallback = AppGroup.loadWidgetPhotosFallback(dayNumber: dayNumber) {
            let slots: [WidgetPhotoSlot] = fallback.manifest.items
                .prefix(AppGroup.maxWidgetPhotosPerDay)
                .compactMap { item in
                    guard fallback.imagesByIndex[item.index] != nil else { return nil }
                    return WidgetPhotoSlot(
                        slotIndex: item.index,
                        path: "",
                        normX: item.normX,
                        normY: item.normY,
                        angle: item.angle,
                        isScattered: item.isScattered
                    )
                }
            if !slots.isEmpty {
                return (slots, max(fallback.manifest.totalCount, slots.count))
            }
        }

        return ([], 0)
    }
}

// MARK: - 小组件极简手绘叠石（无五官、自然三石叠放 + 细腻排线阴影）

/// 兼容旧引用的类型别名。
typealias WidgetAliyi = WidgetStone

/// 小组件专用手绘叠石：三块大小错落的天然河卵石稳稳叠放，辅以细腻钢笔排线阴影，纯粹一纸一墨。
struct WidgetStone: View {

    var lineColor: Color
    var bodyColor: Color
    var size: CGFloat = 64

    var body: some View {
        Canvas { context, canvasSize in
            let w = canvasSize.width
            let h = canvasSize.height
            let lw = max(1.25, w * 0.042)
            let hatchWidth = max(0.75, lw * 0.48)
            let strokeStyle = StrokeStyle(lineWidth: lw, lineCap: .round, lineJoin: .round)
            let hatchStyle = StrokeStyle(lineWidth: hatchWidth, lineCap: .round)
            let isCompact = w < 36

            // 1. 底层大石（宽厚稳重，微微左倾）
            var bottomStone = Path()
            bottomStone.move(to: CGPoint(x: w * 0.11, y: h * 0.74))
            bottomStone.addCurve(
                to: CGPoint(x: w * 0.48, y: h * 0.54),
                control1: CGPoint(x: w * 0.09, y: h * 0.59),
                control2: CGPoint(x: w * 0.25, y: h * 0.53)
            )
            bottomStone.addCurve(
                to: CGPoint(x: w * 0.90, y: h * 0.71),
                control1: CGPoint(x: w * 0.72, y: h * 0.54),
                control2: CGPoint(x: w * 0.91, y: h * 0.60)
            )
            bottomStone.addCurve(
                to: CGPoint(x: w * 0.51, y: h * 0.89),
                control1: CGPoint(x: w * 0.89, y: h * 0.85),
                control2: CGPoint(x: w * 0.73, y: h * 0.90)
            )
            bottomStone.addCurve(
                to: CGPoint(x: w * 0.11, y: h * 0.74),
                control1: CGPoint(x: w * 0.28, y: h * 0.89),
                control2: CGPoint(x: w * 0.13, y: h * 0.84)
            )
            bottomStone.closeSubpath()

            context.fill(bottomStone, with: .color(bodyColor))
            context.stroke(bottomStone, with: .color(lineColor), style: strokeStyle)

            // 底层大石右下弧面排线阴影
            var bottomHatch = Path()
            let bottomHatchSegments: [(CGPoint, CGPoint)] = isCompact
                ? [
                    (CGPoint(x: w * 0.62, y: h * 0.82), CGPoint(x: w * 0.72, y: h * 0.71)),
                    (CGPoint(x: w * 0.72, y: h * 0.81), CGPoint(x: w * 0.81, y: h * 0.70))
                ]
                : [
                    (CGPoint(x: w * 0.54, y: h * 0.84), CGPoint(x: w * 0.63, y: h * 0.74)),
                    (CGPoint(x: w * 0.62, y: h * 0.84), CGPoint(x: w * 0.72, y: h * 0.71)),
                    (CGPoint(x: w * 0.70, y: h * 0.82), CGPoint(x: w * 0.80, y: h * 0.69)),
                    (CGPoint(x: w * 0.78, y: h * 0.79), CGPoint(x: w * 0.84, y: h * 0.71))
                ]
            for (start, end) in bottomHatchSegments {
                bottomHatch.move(to: start)
                bottomHatch.addLine(to: end)
            }
            context.stroke(bottomHatch, with: .color(lineColor.opacity(0.45)), style: hatchStyle)

            // 2. 中层叠石（稍扁圆润，微微右偏平衡）
            var middleStone = Path()
            middleStone.move(to: CGPoint(x: w * 0.22, y: h * 0.45))
            middleStone.addCurve(
                to: CGPoint(x: w * 0.53, y: h * 0.30),
                control1: CGPoint(x: w * 0.21, y: h * 0.34),
                control2: CGPoint(x: w * 0.35, y: h * 0.29)
            )
            middleStone.addCurve(
                to: CGPoint(x: w * 0.80, y: h * 0.43),
                control1: CGPoint(x: w * 0.70, y: h * 0.31),
                control2: CGPoint(x: w * 0.81, y: h * 0.36)
            )
            middleStone.addCurve(
                to: CGPoint(x: w * 0.50, y: h * 0.54),
                control1: CGPoint(x: w * 0.79, y: h * 0.51),
                control2: CGPoint(x: w * 0.66, y: h * 0.55)
            )
            middleStone.addCurve(
                to: CGPoint(x: w * 0.22, y: h * 0.45),
                control1: CGPoint(x: w * 0.34, y: h * 0.54),
                control2: CGPoint(x: w * 0.23, y: h * 0.51)
            )
            middleStone.closeSubpath()

            context.fill(middleStone, with: .color(bodyColor))
            context.stroke(middleStone, with: .color(lineColor), style: strokeStyle)

            if !isCompact {
                var midHatch = Path()
                let midSegments: [(CGPoint, CGPoint)] = [
                    (CGPoint(x: w * 0.59, y: h * 0.50), CGPoint(x: w * 0.66, y: h * 0.41)),
                    (CGPoint(x: w * 0.66, y: h * 0.49), CGPoint(x: w * 0.73, y: h * 0.41)),
                    (CGPoint(x: w * 0.72, y: h * 0.46), CGPoint(x: w * 0.76, y: h * 0.41))
                ]
                for (start, end) in midSegments {
                    midHatch.move(to: start)
                    midHatch.addLine(to: end)
                }
                context.stroke(midHatch, with: .color(lineColor.opacity(0.42)), style: hatchStyle)
            }

            // 3. 顶层小鹅卵石（小巧轻盈，略向左微倾形成自然平衡）
            var topStone = Path()
            topStone.move(to: CGPoint(x: w * 0.35, y: h * 0.22))
            topStone.addCurve(
                to: CGPoint(x: w * 0.51, y: h * 0.11),
                control1: CGPoint(x: w * 0.35, y: h * 0.14),
                control2: CGPoint(x: w * 0.42, y: h * 0.10)
            )
            topStone.addCurve(
                to: CGPoint(x: w * 0.66, y: h * 0.21),
                control1: CGPoint(x: w * 0.60, y: h * 0.11),
                control2: CGPoint(x: w * 0.67, y: h * 0.15)
            )
            topStone.addCurve(
                to: CGPoint(x: w * 0.50, y: h * 0.30),
                control1: CGPoint(x: w * 0.65, y: h * 0.28),
                control2: CGPoint(x: w * 0.58, y: h * 0.30)
            )
            topStone.addCurve(
                to: CGPoint(x: w * 0.35, y: h * 0.22),
                control1: CGPoint(x: w * 0.42, y: h * 0.30),
                control2: CGPoint(x: w * 0.35, y: h * 0.27)
            )
            topStone.closeSubpath()

            context.fill(topStone, with: .color(bodyColor))
            context.stroke(topStone, with: .color(lineColor), style: strokeStyle)

            if !isCompact {
                var topHatch = Path()
                topHatch.move(to: CGPoint(x: w * 0.55, y: h * 0.26))
                topHatch.addLine(to: CGPoint(x: w * 0.61, y: h * 0.19))
                context.stroke(topHatch, with: .color(lineColor.opacity(0.40)), style: hatchStyle)

                // 地面微细托底影线
                var groundShadow = Path()
                groundShadow.move(to: CGPoint(x: w * 0.22, y: h * 0.94))
                groundShadow.addQuadCurve(
                    to: CGPoint(x: w * 0.80, y: h * 0.93),
                    control: CGPoint(x: w * 0.51, y: h * 0.96)
                )
                context.stroke(groundShadow, with: .color(lineColor.opacity(0.26)), style: hatchStyle)
            }
        }
        .frame(width: size, height: size * 0.92)
        .accessibilityHidden(true)
    }
}

/// 大号组件无涂鸦时的手绘留白舞台：天然叠石 + 当日随机手绘小图标 + 微弯地平线（纯粹一纸一墨）。
private struct WidgetLargeEmptyStage: View {

    var ink: Color
    var dayNumber: Int = 0

    var body: some View {
        ZStack {
            // 手绘微弯地面线 + 两粒小碎石
            Canvas { context, size in
                let w = size.width
                let h = size.height

                var ground = Path()
                ground.move(to: CGPoint(x: w * 0.14, y: h * 0.85))
                ground.addCurve(
                    to: CGPoint(x: w * 0.86, y: h * 0.83),
                    control1: CGPoint(x: w * 0.36, y: h * 0.80),
                    control2: CGPoint(x: w * 0.66, y: h * 0.87)
                )
                context.stroke(
                    ground,
                    with: .color(ink.opacity(0.30)),
                    style: StrokeStyle(lineWidth: 1.5, lineCap: .round)
                )

                let pebble1 = CGRect(x: w * 0.19, y: h * 0.77, width: 8, height: 5)
                let pebble2 = CGRect(x: w * 0.75, y: h * 0.77, width: 6, height: 4.5)
                context.stroke(
                    Path(ellipseIn: pebble1),
                    with: .color(ink.opacity(0.34)),
                    style: StrokeStyle(lineWidth: 1.25, lineCap: .round)
                )
                context.stroke(
                    Path(ellipseIn: pebble2),
                    with: .color(ink.opacity(0.28)),
                    style: StrokeStyle(lineWidth: 1.15, lineCap: .round)
                )
            }
            .allowsHitTesting(false)

            HStack(alignment: .bottom, spacing: 20) {
                WidgetStone(
                    lineColor: ink,
                    bodyColor: ink.opacity(0.08),
                    size: 94
                )
                .padding(.bottom, 6)

                VStack(spacing: 6) {
                    GrugDailyDoodleIcon(dayNumber: dayNumber, size: 36, lineWidth: 1.8)
                        .foregroundStyle(ink.opacity(0.80))
                        .rotationEffect(.degrees(GrugDailyDoodleKind.tiltDegrees(forDayNumber: dayNumber)))
                    Spacer(minLength: 0)
                }
                .frame(height: 92)
            }
        }
        .accessibilityHidden(true)
    }
}

// MARK: - 小组件手绘拍立得照片相框（微倾 SketchFrame + 顶部半透明手绘和纸胶带 SketchTape）

private struct WidgetPolaroidPhoto: View {

    var image: Image
    var palette: SurfacePalette
    var dayNumber: Int
    var width: CGFloat
    var height: CGFloat
    var tiltDegrees: Double
    var isCompact: Bool = false
    var seedOffset: Int = 0
    var showTape: Bool = true

    private var seed: CGFloat {
        CGFloat((((dayNumber &+ seedOffset &* 31) &* 13) % 97 + 97) % 97) * 0.17 + 0.6
    }

    private var paperFill: Color {
        palette.isDark ? Color(hex: 0xF3EEE2) : Color(hex: 0xFFFDF8)
    }

    private var tapeFill: Color {
        palette.isDark ? Color(hex: 0xE7DCC2, opacity: 0.66) : Color(hex: 0xEADBB9, opacity: 0.78)
    }

    var body: some View {
        let sidePad: CGFloat = isCompact ? 4.5 : 6.5
        let topPad: CGFloat = isCompact ? 5.0 : 7.0
        let bottomPad: CGFloat = isCompact ? 10.0 : 14.5
        let photoW = max(22, width - sidePad * 2)
        let photoH = max(22, height - topPad - bottomPad)
        let tapeW = min(width * 0.44, isCompact ? 30 : 44)
        let tapeH: CGFloat = isCompact ? 8.5 : 11.5
        let tapeTilt = tiltDegrees >= 0 ? -4.2 : 4.2

        ZStack(alignment: .top) {
            VStack(spacing: 0) {
                image
                    .resizable()
                    .interpolation(.high)
                    .scaledToFill()
                    .frame(width: photoW, height: photoH)
                    .clipped()
                    .clipShape(SketchFrame(wobble: 0.9, seed: seed + 1.1))
                    .overlay(
                        SketchFrame(wobble: 0.9, seed: seed + 1.1)
                            .stroke(palette.ink.opacity(0.20), lineWidth: 0.8)
                    )
                    .padding(.top, topPad)
                    .padding(.horizontal, sidePad)
                    .padding(.bottom, bottomPad)
            }
            .frame(width: width, height: height)
            .background(
                SketchFrame(wobble: 1.5, seed: seed)
                    .fill(paperFill)
                    .shadow(
                        color: Color.black.opacity(palette.isDark ? 0.34 : 0.14),
                        radius: isCompact ? 3 : 4.5,
                        x: 0,
                        y: isCompact ? 1.5 : 2.5
                    )
            )
            .overlay(
                SketchBorder(
                    color: palette.ink.opacity(palette.isDark ? 0.56 : 0.72),
                    lineWidth: isCompact ? 1.15 : 1.4,
                    wobble: 1.5,
                    seed: seed
                )
            )

            // 顶部半透明手绘和纸胶带
            if showTape {
                SketchTape(teethCount: 4, seed: seed + 2.3)
                    .fill(tapeFill)
                    .overlay(
                        SketchTape(teethCount: 4, seed: seed + 2.3)
                            .stroke(palette.ink.opacity(0.28), lineWidth: 0.8)
                    )
                    .frame(width: tapeW, height: tapeH)
                    .rotationEffect(.degrees(tapeTilt))
                    .offset(y: -tapeH * 0.42)
            }
        }
        .rotationEffect(.degrees(tiltDegrees))
        .accessibilityHidden(true)
    }
}

// MARK: - 小组件总入口视图

struct XiaoShiJiWidgetEntryView: View {

    var entry: WisdomEntry
    @Environment(\.widgetFamily) private var family
    @Environment(\.colorScheme) private var systemColorScheme

    private var palette: SurfacePalette {
        SurfacePalette(surface: entry.surface, colorScheme: systemColorScheme)
    }

    var body: some View {
        Group {
            switch family {
            case .systemSmall:
                smallWidgetView
            case .systemMedium:
                mediumWidgetView
            case .systemLarge:
                largeWidgetView
            case .accessoryRectangular:
                lockScreenRectangularView
            case .accessoryCircular:
                lockScreenCircularView
            case .accessoryInline:
                lockScreenInlineView
            default:
                smallWidgetView
            }
        }
        .widgetURL(URL(string: "xiaoshiji://today"))
        .accessibilityElement(children: .combine)
        .accessibilityLabel("小石记，\(entry.dayLabel)：\(entry.text)")
    }

    // MARK: 1. 桌面小号（.systemSmall）

    private var smallWidgetView: some View {
        let photoItems = entry.showsDoodle ? loadPhotoItems() : []
        let doodleImage = entry.showsDoodle ? loadDoodleImage() : nil
        let hasVisual = !photoItems.isEmpty || doodleImage != nil
        let photoTilt = Self.polaroidTiltDegrees(for: entry.dayNumber)

        return ZStack {
            palette.background
            PaperGrain(color: palette.grain, density: 36)

            if hasVisual {
                VStack(alignment: .leading, spacing: 6) {
                    smallVisualStage(
                        photos: photoItems,
                        doodle: doodleImage,
                        photoTilt: photoTilt
                    )
                    .frame(maxWidth: .infinity)
                    .frame(height: 62)

                    Text(entry.text)
                        .font(GrugFont.fixed(size: 13.5))
                        .lineSpacing(3)
                        .foregroundStyle(palette.ink)
                        .multilineTextAlignment(.leading)
                        .lineLimit(2)
                        .minimumScaleFactor(0.82)
                        .frame(maxWidth: .infinity, alignment: .leading)

                    Spacer(minLength: 0)

                    HStack(spacing: 4) {
                        GrugDailyDoodleIcon(dayNumber: entry.dayNumber, size: 11.5, lineWidth: 1.2)
                            .foregroundStyle(palette.soft)
                            .rotationEffect(.degrees(GrugDailyDoodleKind.tiltDegrees(forDayNumber: entry.dayNumber)))
                            .accessibilityHidden(true)

                        Text(entry.compactSignatureLabel)
                            .font(GrugFont.micro)
                            .foregroundStyle(palette.soft)
                            .lineLimit(1)
                    }
                }
                .padding(14)
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    Text(entry.text)
                        .font(GrugFont.widgetSmall)
                        .lineSpacing(GrugFont.lineSpacing(for: .widgetSmall))
                        .tracking(GrugFont.tracking(for: .widgetSmall))
                        .foregroundStyle(palette.ink)
                        .multilineTextAlignment(.leading)
                        .lineLimit(5)
                        .minimumScaleFactor(0.76)
                        .frame(maxWidth: .infinity, alignment: .leading)

                    Spacer(minLength: 4)

                    SketchUnderline(seed: 1.3)
                        .stroke(
                            palette.ink.opacity(0.36),
                            style: StrokeStyle(lineWidth: 1.4, lineCap: .round)
                        )
                        .frame(width: 44, height: 5)
                        .accessibilityHidden(true)

                    HStack(spacing: 4) {
                        GrugDailyDoodleIcon(dayNumber: entry.dayNumber, size: 12, lineWidth: 1.2)
                            .foregroundStyle(palette.soft)
                            .rotationEffect(.degrees(GrugDailyDoodleKind.tiltDegrees(forDayNumber: entry.dayNumber)))
                            .accessibilityHidden(true)

                        Text(entry.compactSignatureLabel)
                            .font(GrugFont.micro)
                            .foregroundStyle(palette.soft)
                            .lineLimit(1)
                    }
                }
                .padding(16)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .containerBackground(for: .widget) { palette.background }
    }

    @ViewBuilder
    private func smallVisualStage(
        photos: [LoadedWidgetPhoto],
        doodle: Image?,
        photoTilt: Double
    ) -> some View {
        if photos.count >= 2 {
            let visible = Array(photos.suffix(2))
            ZStack {
                ForEach(Array(visible.enumerated()), id: \.offset) { idx, item in
                    WidgetPolaroidPhoto(
                        image: item.image,
                        palette: palette,
                        dayNumber: entry.dayNumber,
                        width: 48,
                        height: 52,
                        tiltDegrees: idx == 0 ? -9.0 : 7.0,
                        isCompact: true,
                        seedOffset: idx + 1,
                        showTape: idx == visible.count - 1
                    )
                    .offset(x: idx == 0 ? -16 : 16, y: idx == 0 ? 2 : -1)
                }

                if let doodle {
                    doodle
                        .renderingMode(.template)
                        .resizable()
                        .interpolation(.high)
                        .scaledToFit()
                        .foregroundStyle(palette.ink.opacity(0.88))
                        .frame(width: 34, height: 34)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                        .accessibilityHidden(true)
                }
            }
        } else if let photo = photos.first?.image {
            HStack(alignment: .center, spacing: 8) {
                WidgetPolaroidPhoto(
                    image: photo,
                    palette: palette,
                    dayNumber: entry.dayNumber,
                    width: 52,
                    height: 56,
                    tiltDegrees: photoTilt,
                    isCompact: true
                )

                if let doodle {
                    doodle
                        .renderingMode(.template)
                        .resizable()
                        .interpolation(.high)
                        .scaledToFit()
                        .foregroundStyle(palette.ink)
                        .frame(maxWidth: .infinity, maxHeight: 54)
                        .accessibilityHidden(true)
                } else {
                    Spacer(minLength: 0)
                }
            }
        } else if let doodle {
            doodle
                .renderingMode(.template)
                .resizable()
                .interpolation(.high)
                .scaledToFit()
                .foregroundStyle(palette.ink)
                .frame(maxWidth: .infinity, maxHeight: 58)
                .accessibilityHidden(true)
        }
    }

    // MARK: 2. 桌面中号（.systemMedium）

    private var mediumWidgetView: some View {
        let photoItems = entry.showsDoodle ? loadPhotoItems() : []
        let doodleImage = entry.showsDoodle ? loadDoodleImage() : nil
        let photoTilt = Self.polaroidTiltDegrees(for: entry.dayNumber)

        return ZStack {
            palette.background
            PaperGrain(color: palette.grain, density: 48)

            VStack(alignment: .leading, spacing: 8) {
                // 主区：左 64% 大字手写语录 + 右 36% 当日多图手绘拍立得 / 单色涂鸦 / 极简手绘叠石
                GeometryReader { proxy in
                    let spacing: CGFloat = 12
                    let usableWidth = max(0, proxy.size.width - spacing)
                    let quoteWidth = usableWidth * 0.64
                    let artWidth = usableWidth * 0.36
                    let artHeight = proxy.size.height

                    HStack(alignment: .center, spacing: spacing) {
                        Text(entry.text)
                            .font(GrugFont.widgetMedium)
                            .lineSpacing(GrugFont.lineSpacing(for: .widgetMedium))
                            .tracking(GrugFont.tracking(for: .widgetMedium))
                            .foregroundStyle(palette.ink)
                            .multilineTextAlignment(.leading)
                            .lineLimit(4)
                            .minimumScaleFactor(0.76)
                            .frame(width: quoteWidth, alignment: .leading)

                        mediumArtStage(
                            photos: photoItems,
                            doodle: doodleImage,
                            artWidth: artWidth,
                            artHeight: artHeight,
                            photoTilt: photoTilt
                        )
                        .frame(width: artWidth, height: artHeight)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
                }

                // 底部极简落款 + 当日手绘图标 + 手绘细线
                HStack(alignment: .center, spacing: 8) {
                    HStack(spacing: 4) {
                        GrugDailyDoodleIcon(dayNumber: entry.dayNumber, size: 12.5, lineWidth: 1.25)
                            .foregroundStyle(palette.soft)
                            .rotationEffect(.degrees(GrugDailyDoodleKind.tiltDegrees(forDayNumber: entry.dayNumber)))
                            .accessibilityHidden(true)

                        Text(entry.signatureLabel)
                            .font(GrugFont.micro)
                            .foregroundStyle(palette.soft)
                            .lineLimit(1)
                    }

                    SketchUnderline(seed: 1.7)
                        .stroke(
                            palette.ink.opacity(0.28),
                            style: StrokeStyle(lineWidth: 1.35, lineCap: .round)
                        )
                        .frame(width: 48, height: 5)
                        .accessibilityHidden(true)

                    Spacer(minLength: 0)
                }
            }
            .padding(16)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .containerBackground(for: .widget) { palette.background }
    }

    @ViewBuilder
    private func mediumArtStage(
        photos: [LoadedWidgetPhoto],
        doodle: Image?,
        artWidth: CGFloat,
        artHeight: CGFloat,
        photoTilt: Double
    ) -> some View {
        if photos.count >= 2 {
            // 多张照片（最多扇形展示 3 张）+ 可选右下角单色涂鸦小贴片
            let visible = Array(photos.suffix(3))
            let cardW = min(max(48, artWidth * 0.64), max(48, artHeight * 0.72))
            let cardH = min(max(52, artHeight * 0.76), cardW * 1.08)
            let badgeSize = min(40, max(30, artWidth * 0.38))
            let overflowCount = max(0, entry.totalPhotoCount - visible.count)

            ZStack {
                ForEach(Array(visible.enumerated()), id: \.offset) { idx, item in
                    let layout = Self.mediumFanTransform(index: idx, count: visible.count)
                    WidgetPolaroidPhoto(
                        image: item.image,
                        palette: palette,
                        dayNumber: entry.dayNumber,
                        width: cardW,
                        height: cardH,
                        tiltDegrees: layout.tilt,
                        isCompact: true,
                        seedOffset: idx + 1,
                        showTape: idx == visible.count - 1
                    )
                    .offset(x: layout.dx, y: layout.dy)
                }

                if let doodle {
                    mediumDoodleStamp(doodle: doodle, size: badgeSize)
                }

                if overflowCount > 0 {
                    widgetOverflowBadge(extraCount: overflowCount)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: doodle == nil ? .bottomTrailing : .topTrailing)
                        .offset(x: 2, y: doodle == nil ? 2 : -2)
                }
            }
        } else if let photo = photos.first?.image, let doodle {
            // 单张照片 + 右下角叠一角单色涂鸦小贴片
            let cardW = min(max(56, artWidth * 0.78), max(56, artHeight * 0.80))
            let cardH = min(max(60, artHeight * 0.84), cardW * 1.08)
            let badgeSize = min(44, max(32, artWidth * 0.42))

            ZStack {
                WidgetPolaroidPhoto(
                    image: photo,
                    palette: palette,
                    dayNumber: entry.dayNumber,
                    width: cardW,
                    height: cardH,
                    tiltDegrees: -abs(photoTilt),
                    isCompact: true
                )
                .offset(x: -5, y: -2)

                mediumDoodleStamp(doodle: doodle, size: badgeSize)
            }
        } else if let photo = photos.first?.image {
            // 仅有单张照片：微倾手绘拍立得纸框 + 顶部和纸胶带
            let cardW = min(max(62, artWidth * 0.88), max(62, artHeight * 0.88))
            let cardH = min(max(66, artHeight * 0.90), cardW * 1.08)

            WidgetPolaroidPhoto(
                image: photo,
                palette: palette,
                dayNumber: entry.dayNumber,
                width: cardW,
                height: cardH,
                tiltDegrees: photoTilt,
                isCompact: true
            )
            .padding(.top, 3)
        } else if let doodle {
            // 仅有涂鸦：保持单色涂鸦
            doodle
                .renderingMode(.template)
                .resizable()
                .interpolation(.high)
                .scaledToFit()
                .foregroundStyle(palette.ink)
                .padding(2)
                .accessibilityHidden(true)
        } else {
            // 均无：新版手绘叠石
            WidgetStone(
                lineColor: palette.ink,
                bodyColor: palette.ink.opacity(0.09),
                size: min(68, max(46, artWidth * 0.72))
            )
        }
    }

    private func mediumDoodleStamp(doodle: Image, size: CGFloat) -> some View {
        doodle
            .renderingMode(.template)
            .resizable()
            .interpolation(.high)
            .scaledToFit()
            .foregroundStyle(palette.ink)
            .padding(4)
            .frame(width: size, height: size)
            .background(
                SketchFrame(wobble: 1.1, seed: 4.3)
                    .fill(palette.background.opacity(0.90))
            )
            .overlay(
                SketchBorder(
                    color: palette.ink.opacity(0.45),
                    lineWidth: 1.0,
                    wobble: 1.1,
                    seed: 4.3
                )
            )
            .rotationEffect(.degrees(3.6))
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
            .offset(x: 2, y: 2)
            .accessibilityHidden(true)
    }

    // MARK: 3. 桌面大号（.systemLarge · Grug 招牌留白多图照片与涂鸦大组件）

    private var largeWidgetView: some View {
        let photoItems = entry.showsDoodle ? loadPhotoItems() : []
        let doodleImage = entry.showsDoodle ? loadDoodleImage() : nil
        let photoTilt = Self.polaroidTiltDegrees(for: entry.dayNumber)

        return ZStack {
            palette.background
            PaperGrain(color: palette.grain, density: 64)

            GeometryReader { proxy in
                let innerWidth = max(0, proxy.size.width - 40)
                let innerHeight = max(0, proxy.size.height - 40)
                let stageHeight = max(124, innerHeight * 0.50)

                VStack(alignment: .leading, spacing: 12) {
                    // 上半屏约 50% 大留白舞台：支持多张拍立得照片拼贴、单色涂鸦、二者叠合或手绘叠石
                    largeArtStage(
                        photos: photoItems,
                        doodle: doodleImage,
                        stageWidth: innerWidth,
                        stageHeight: stageHeight,
                        photoTilt: photoTilt
                    )
                    .frame(maxWidth: .infinity)
                    .frame(height: stageHeight)

                    // 下半屏：左对齐大字手写经典 + 暖心白话小注 + 手绘细线 + 左下角极简落款
                    VStack(alignment: .leading, spacing: 5) {
                        Text(entry.text)
                            .font(GrugFont.widgetLarge)
                            .lineSpacing(GrugFont.lineSpacing(for: .widgetLarge))
                            .tracking(GrugFont.tracking(for: .widgetLarge))
                            .foregroundStyle(palette.ink)
                            .multilineTextAlignment(.leading)
                            .lineLimit(entry.gloss == nil ? 4 : 3)
                            .minimumScaleFactor(0.76)
                            .frame(maxWidth: .infinity, alignment: .leading)

                        if let gloss = entry.gloss, !gloss.isEmpty {
                            Text(gloss)
                                .font(GrugFont.fixed(size: 13.5))
                                .lineSpacing(3)
                                .foregroundStyle(palette.ink.opacity(0.68))
                                .multilineTextAlignment(.leading)
                                .lineLimit(2)
                                .minimumScaleFactor(0.84)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }

                    SketchUnderline(seed: 2.1)
                        .stroke(
                            palette.ink.opacity(0.38),
                            style: StrokeStyle(lineWidth: 1.6, lineCap: .round)
                        )
                        .frame(width: 78, height: 6)
                        .accessibilityHidden(true)

                    Spacer(minLength: 0)

                    HStack(spacing: 5) {
                        GrugDailyDoodleIcon(dayNumber: entry.dayNumber, size: 14, lineWidth: 1.35)
                            .foregroundStyle(palette.soft)
                            .rotationEffect(.degrees(GrugDailyDoodleKind.tiltDegrees(forDayNumber: entry.dayNumber)))
                            .accessibilityHidden(true)

                        Text(entry.signatureLabel)
                            .font(GrugFont.label)
                            .foregroundStyle(palette.soft)
                            .lineLimit(1)
                    }
                }
                .padding(20)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .containerBackground(for: .widget) { palette.background }
    }

    @ViewBuilder
    private func largeArtStage(
        photos: [LoadedWidgetPhoto],
        doodle: Image?,
        stageWidth: CGFloat,
        stageHeight: CGFloat,
        photoTilt: Double
    ) -> some View {
        if photos.count >= 2 {
            // 多张照片（2–4 张）：散落态尽量还原画布坐标与倾角，堆叠态自然扇形摊开让每张都清晰可见；若有涂鸦则同台叠墨
            let visible = Array(photos.suffix(AppGroup.maxWidgetPhotosPerDay))
            let isScattered = visible.contains(where: { $0.slot.isScattered })
            let cardSize = Self.largeMultiCardSize(count: visible.count, stageWidth: stageWidth, stageHeight: stageHeight)
            let overflowCount = max(0, entry.totalPhotoCount - visible.count)

            ZStack {
                ForEach(Array(visible.enumerated()), id: \.offset) { idx, item in
                    let placement = Self.largeMultiPlacement(
                        slot: item.slot,
                        index: idx,
                        count: visible.count,
                        isScattered: isScattered,
                        cardSize: cardSize,
                        stageWidth: stageWidth,
                        stageHeight: stageHeight
                    )
                    WidgetPolaroidPhoto(
                        image: item.image,
                        palette: palette,
                        dayNumber: entry.dayNumber,
                        width: cardSize.width,
                        height: cardSize.height,
                        tiltDegrees: placement.tilt,
                        isCompact: visible.count >= 4,
                        seedOffset: idx + 1,
                        showTape: visible.count <= 3 || idx == visible.count - 1
                    )
                    .offset(x: placement.dx, y: placement.dy)
                }

                if let doodle {
                    doodle
                        .renderingMode(.template)
                        .resizable()
                        .interpolation(.high)
                        .scaledToFit()
                        .foregroundStyle(palette.ink.opacity(0.90))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .accessibilityHidden(true)
                }

                if overflowCount > 0 {
                    widgetOverflowBadge(extraCount: overflowCount)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                        .padding(.trailing, 4)
                        .padding(.bottom, 2)
                }
            }
            .padding(.top, 4)
        } else if let photo = photos.first?.image, let doodle {
            // 既有单张照片又有涂鸦：微倾手绘拍立得照片 + 右侧错落单色涂鸦拼贴
            let cardW = min(max(96, stageWidth * 0.45), max(96, stageHeight * 0.86))
            let cardH = min(max(100, stageHeight * 0.86), cardW * 1.06)

            HStack(alignment: .center, spacing: 14) {
                WidgetPolaroidPhoto(
                    image: photo,
                    palette: palette,
                    dayNumber: entry.dayNumber,
                    width: cardW,
                    height: cardH,
                    tiltDegrees: -abs(photoTilt),
                    isCompact: false
                )
                .offset(y: -2)

                doodle
                    .renderingMode(.template)
                    .resizable()
                    .interpolation(.high)
                    .scaledToFit()
                    .foregroundStyle(palette.ink)
                    .padding(4)
                    .frame(maxWidth: .infinity, maxHeight: stageHeight * 0.84)
                    .rotationEffect(.degrees(2.2))
                    .offset(y: 4)
                    .accessibilityHidden(true)
            }
            .padding(.top, 4)
        } else if let photo = photos.first?.image {
            // 仅有单张照片：宽敞居中手绘拍立得照片 + 顶部半透明和纸胶带 + 右侧当日手绘小印记
            let cardW = min(max(118, stageWidth * 0.56), max(118, stageHeight * 1.06))
            let cardH = min(max(112, stageHeight * 0.86), cardW * 0.96)

            ZStack {
                WidgetPolaroidPhoto(
                    image: photo,
                    palette: palette,
                    dayNumber: entry.dayNumber,
                    width: cardW,
                    height: cardH,
                    tiltDegrees: photoTilt,
                    isCompact: false
                )
                .padding(.top, 5)

                VStack {
                    Spacer(minLength: 0)
                    HStack {
                        Spacer(minLength: 0)
                        GrugDailyDoodleIcon(dayNumber: entry.dayNumber, size: 24, lineWidth: 1.5)
                            .foregroundStyle(palette.ink.opacity(0.66))
                            .rotationEffect(.degrees(GrugDailyDoodleKind.tiltDegrees(forDayNumber: entry.dayNumber)))
                    }
                }
                .padding(.horizontal, 8)
                .padding(.bottom, 6)
                .accessibilityHidden(true)
            }
        } else if let doodle {
            // 仅有涂鸦：大留白单色手绘涂鸦
            doodle
                .renderingMode(.template)
                .resizable()
                .interpolation(.high)
                .scaledToFit()
                .foregroundStyle(palette.ink)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .accessibilityHidden(true)
        } else {
            // 均无：新版手绘叠石 + 当日随机手绘小图标
            WidgetLargeEmptyStage(ink: palette.ink, dayNumber: entry.dayNumber)
        }
    }

    private func widgetOverflowBadge(extraCount: Int) -> some View {
        Text("+\(extraCount)")
            .font(GrugFont.micro)
            .foregroundStyle(palette.ink.opacity(0.88))
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(
                SketchFrame(wobble: 1.1, seed: 6.1)
                    .fill(palette.background.opacity(0.92))
            )
            .overlay(
                SketchBorder(
                    color: palette.ink.opacity(0.42),
                    lineWidth: 1.0,
                    wobble: 1.1,
                    seed: 6.1
                )
            )
            .rotationEffect(.degrees(-2.4))
            .accessibilityHidden(true)
    }

    // MARK: 4. 锁屏矩形（.accessoryRectangular）

    private var lockScreenRectangularView: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 4) {
                GrugDailyDoodleIcon(dayNumber: entry.dayNumber, size: 11.5, lineWidth: 1.35)
                    .rotationEffect(.degrees(GrugDailyDoodleKind.tiltDegrees(forDayNumber: entry.dayNumber)))
                    .accessibilityHidden(true)
                Text("小石记 · \(entry.dotDateLabel)")
                    .font(GrugFont.micro)
            }
            .opacity(0.82)
            .lineLimit(1)

            Text(entry.text)
                .font(GrugFont.lockScreen)
                .lineSpacing(2)
                .multilineTextAlignment(.leading)
                .lineLimit(3)
                .minimumScaleFactor(0.80)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .containerBackground(.clear, for: .widget)
    }

    // MARK: 5. 锁屏圆形（.accessoryCircular · 叠石 + 当日日期号）

    private var lockScreenCircularView: some View {
        let digitTilt = (GrugDailyDoodleKind.tiltDegrees(forDayNumber: entry.dayNumber &+ 37) / 6.0) * 2.2
        return ZStack {
            AccessoryWidgetBackground()

            VStack(spacing: 1) {
                WidgetStone(
                    lineColor: .primary,
                    bodyColor: .primary.opacity(0.14),
                    size: 24
                )
                Text(entry.dayOfMonthLabel)
                    .font(GrugFont.fixed(size: 12.5))
                    .rotationEffect(.degrees(digitTilt))
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
            }
            .padding(4)
        }
        .containerBackground(.clear, for: .widget)
    }

    // MARK: 6. 锁屏内联（.accessoryInline）

    private var lockScreenInlineView: some View {
        Label {
            Text(entry.text)
                .font(GrugFont.lockScreen)
                .lineLimit(1)
        } icon: {
            Image(systemName: "sun.horizon")
        }
        .containerBackground(.clear, for: .widget)
    }

    // MARK: 复用读取与多图排布计算

    private struct LoadedWidgetPhoto {
        let slot: WidgetPhotoSlot
        let image: Image
    }

    private func loadDoodleImage() -> Image? {
        if let path = entry.doodlePath, !path.isEmpty,
           let uiImage = UIImage(contentsOfFile: path) {
            return Image(uiImage: uiImage)
        }
        if let data = AppGroup.loadWidgetDoodleFallback(dayNumber: entry.dayNumber),
           let uiImage = UIImage(data: data) {
            return Image(uiImage: uiImage)
        }
        return nil
    }

    private func loadPhotoItems() -> [LoadedWidgetPhoto] {
        var fallbackCache: [Int: Data]? = nil
        var result: [LoadedWidgetPhoto] = []
        result.reserveCapacity(entry.photoSlots.count)
        for slot in entry.photoSlots {
            if !slot.path.isEmpty, let uiImage = UIImage(contentsOfFile: slot.path) {
                result.append(LoadedWidgetPhoto(slot: slot, image: Image(uiImage: uiImage)))
                continue
            }
            if fallbackCache == nil {
                fallbackCache = AppGroup.loadWidgetPhotosFallback(dayNumber: entry.dayNumber)?.imagesByIndex ?? [:]
            }
            if let data = fallbackCache?[slot.slotIndex], let uiImage = UIImage(data: data) {
                result.append(LoadedWidgetPhoto(slot: slot, image: Image(uiImage: uiImage)))
            }
        }
        if result.isEmpty, let fallback = AppGroup.loadWidgetPhotosFallback(dayNumber: entry.dayNumber) {
            for item in fallback.manifest.items.prefix(AppGroup.maxWidgetPhotosPerDay) {
                if let data = fallback.imagesByIndex[item.index], let uiImage = UIImage(data: data) {
                    let slot = WidgetPhotoSlot(
                        slotIndex: item.index,
                        path: "",
                        normX: item.normX,
                        normY: item.normY,
                        angle: item.angle,
                        isScattered: item.isScattered
                    )
                    result.append(LoadedWidgetPhoto(slot: slot, image: Image(uiImage: uiImage)))
                }
            }
        }
        return result
    }

    /// 确定性拍立得微倾角（±1.2° ... ±3.0°），保证每次刷新画面稳定自然。
    private static func polaroidTiltDegrees(for dayNumber: Int) -> Double {
        let base = GrugDailyDoodleKind.tiltDegrees(forDayNumber: dayNumber &+ 19)
        let scaled = (base / 6.0) * 3.0
        return abs(scaled) < 1.2 ? (scaled >= 0 ? 1.8 : -1.8) : scaled
    }

    /// 中号组件右侧舞台（2–3 张）扇形摊开偏移与倾角。
    private static func mediumFanTransform(index: Int, count: Int) -> (dx: CGFloat, dy: CGFloat, tilt: Double) {
        if count <= 2 {
            switch index {
            case 0: return (-12, 4, -10.5)
            default: return (10, -3, 6.5)
            }
        }
        switch index {
        case 0: return (-18, 5, -13.5)
        case 1: return (17, 4, 12.0)
        default: return (0, -4, -2.0)
        }
    }

    /// 大号组件多图拍立得单卡尺寸（2/3/4 张分别自适应缩放，保证全员完整可见）。
    private static func largeMultiCardSize(
        count: Int,
        stageWidth: CGFloat,
        stageHeight: CGFloat
    ) -> CGSize {
        let widthRatio: CGFloat
        let heightRatio: CGFloat
        switch count {
        case 2:
            widthRatio = 0.44
            heightRatio = 0.78
        case 3:
            widthRatio = 0.34
            heightRatio = 0.74
        default:
            widthRatio = 0.29
            heightRatio = 0.68
        }
        let cardW = min(max(62, stageWidth * widthRatio), max(62, stageHeight * heightRatio))
        let cardH = min(max(66, stageHeight * 0.86), cardW * 1.06)
        return CGSize(width: cardW, height: cardH)
    }

    /// 大号组件多图排布：散落态映射画布归一化坐标，堆叠态按 2/3/4 张自然扇形摊开。
    private static func largeMultiPlacement(
        slot: WidgetPhotoSlot,
        index: Int,
        count: Int,
        isScattered: Bool,
        cardSize: CGSize,
        stageWidth: CGFloat,
        stageHeight: CGFloat
    ) -> (dx: CGFloat, dy: CGFloat, tilt: Double) {
        if isScattered {
            let maxOffsetX = max(12, (stageWidth - cardSize.width) * 0.46)
            let maxOffsetY = max(8, (stageHeight - cardSize.height) * 0.42)
            let clampedX = min(1.0, max(-1.0, CGFloat(slot.normX) / 0.42))
            let clampedY = min(1.0, max(-1.0, CGFloat(slot.normY) / 0.42))
            let rawTilt = min(18.0, max(-18.0, slot.angle))
            let fallbackTilts: [Double] = [-8.5, 7.2, -3.4, 9.0]
            let tilt = abs(rawTilt) < 0.8 ? fallbackTilts[index % fallbackTilts.count] : rawTilt
            return (clampedX * maxOffsetX, clampedY * maxOffsetY, tilt)
        }

        switch count {
        case 2:
            switch index {
            case 0: return (-cardSize.width * 0.44, 4, -9.5)
            default: return (cardSize.width * 0.44, -3, 7.5)
            }
        case 3:
            switch index {
            case 0: return (-cardSize.width * 0.76, 6, -11.0)
            case 1: return (cardSize.width * 0.76, 4, 10.0)
            default: return (0, -6, -2.0)
            }
        default:
            switch index {
            case 0: return (-cardSize.width * 1.00, 7, -12.0)
            case 1: return (-cardSize.width * 0.34, -7, -3.5)
            case 2: return (cardSize.width * 0.35, 7, 5.0)
            default: return (cardSize.width * 1.00, -4, 11.0)
            }
        }
    }
}

// MARK: - Widget 定义

struct XiaoShiJiWidget: Widget {
    let kind: String = "XiaoShiJiWidget"

    var body: some WidgetConfiguration {
        AppIntentConfiguration(
            kind: kind,
            intent: XiaoShiJiWidgetIntent.self,
            provider: WisdomProvider()
        ) { entry in
            XiaoShiJiWidgetEntryView(entry: entry)
        }
        .configurationDisplayName("今日小石")
        .description("桌面与锁屏看一眼今天这一句，支持 10 套纸色独立搭配，中号与大号还能摆出你的当日多张照片与涂鸦。")
        .supportedFamilies([
            .systemSmall,
            .systemMedium,
            .systemLarge,
            .accessoryRectangular,
            .accessoryCircular,
            .accessoryInline
        ])
        .contentMarginsDisabled()
    }
}

// MARK: - 预览（覆盖薰衣草紫/晨黄大号、多色桌面与三种锁屏尺寸）

#Preview("薰衣草大号", as: .systemLarge) {
    XiaoShiJiWidget()
} timeline: {
    WisdomEntry(
        date: Date(),
        dayNumber: 20454,
        text: "好事发生时就安静开心，坏事来了就在里面找一颗小糖。",
        dayLabel: "12 月 27 日",
        compactDateLabel: "12/27",
        surface: .lavender,
        doodlePath: nil,
        photoSlots: [],
        totalPhotoCount: 0,
        showsDoodle: true
    )
    WisdomEntry(
        date: Date().addingTimeInterval(60 * 60 * 24),
        dayNumber: 20455,
        text: "着急的时候，先喝口水，不急这三十秒。",
        dayLabel: "12 月 28 日",
        compactDateLabel: "12/28",
        surface: .sunlit,
        doodlePath: nil,
        photoSlots: [],
        totalPhotoCount: 0,
        showsDoodle: true
    )
}

#Preview("桌面中号", as: .systemMedium) {
    XiaoShiJiWidget()
} timeline: {
    WisdomEntry(
        date: Date(),
        dayNumber: 20454,
        text: "今天只捡一块小石头，捡完就够了。",
        dayLabel: "12 月 27 日",
        compactDateLabel: "12/27",
        surface: .forest,
        doodlePath: nil,
        photoSlots: [],
        totalPhotoCount: 0,
        showsDoodle: true
    )
    WisdomEntry(
        date: Date().addingTimeInterval(60 * 60 * 24),
        dayNumber: 20455,
        text: "慢一点没关系，只要今天也在往前挪。",
        dayLabel: "12 月 28 日",
        compactDateLabel: "12/28",
        surface: .dusk,
        doodlePath: nil,
        photoSlots: [],
        totalPhotoCount: 0,
        showsDoodle: false
    )
}

#Preview("桌面小号", as: .systemSmall) {
    XiaoShiJiWidget()
} timeline: {
    WisdomEntry(
        date: Date(),
        dayNumber: 20454,
        text: "先做五分钟，做不下去再说。",
        dayLabel: "12 月 27 日",
        compactDateLabel: "12/27",
        surface: .paper,
        doodlePath: nil,
        photoSlots: [],
        totalPhotoCount: 0,
        showsDoodle: true
    )
    WisdomEntry(
        date: Date().addingTimeInterval(60 * 60 * 24),
        dayNumber: 20455,
        text: "累了就放一放，石头不会长腿跑掉。",
        dayLabel: "12 月 28 日",
        compactDateLabel: "12/28",
        surface: .lavender,
        doodlePath: nil,
        photoSlots: [],
        totalPhotoCount: 0,
        showsDoodle: true
    )
}

#Preview("锁屏矩形", as: .accessoryRectangular) {
    XiaoShiJiWidget()
} timeline: {
    WisdomEntry(
        date: Date(),
        dayNumber: 20454,
        text: "着急的时候，先喝口水，不急这三十秒。",
        dayLabel: "12 月 27 日",
        compactDateLabel: "12/27",
        surface: .system,
        doodlePath: nil,
        photoSlots: [],
        totalPhotoCount: 0,
        showsDoodle: false
    )
}

#Preview("锁屏圆形", as: .accessoryCircular) {
    XiaoShiJiWidget()
} timeline: {
    WisdomEntry(
        date: Date(),
        dayNumber: 20454,
        text: "先做五分钟，做不下去再说。",
        dayLabel: "12 月 27 日",
        compactDateLabel: "12/27",
        surface: .system,
        doodlePath: nil,
        photoSlots: [],
        totalPhotoCount: 0,
        showsDoodle: false
    )
}

#Preview("锁屏内联", as: .accessoryInline) {
    XiaoShiJiWidget()
} timeline: {
    WisdomEntry(
        date: Date(),
        dayNumber: 20454,
        text: "先做五分钟，做不下去再说。",
        dayLabel: "12 月 27 日",
        compactDateLabel: "12/27",
        surface: .system,
        doodlePath: nil,
        photoSlots: [],
        totalPhotoCount: 0,
        showsDoodle: false
    )
}
