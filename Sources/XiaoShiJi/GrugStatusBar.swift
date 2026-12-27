//
//  GrugStatusBar.swift
//  小石记 · XiaoShiJi
//
//  Grug 风格极简手绘状态栏（致敬 Apple Design Awards 2026 获奖设计）：
//  左翼手写实时时钟（HH:mm），右翼手绘极简电池 `[100]|`（不规则手绘外框 +
//  居中手写电量数字 + 右侧短竖线正极 + 充电手绘闪电），中间自然留空避让灵动岛/刘海。
//  整体对 VoiceOver 隐藏，不打断辅助朗读；严格满足 Swift 5.9/6 并发隔离要求。
//

import SwiftUI
import UIKit

@MainActor
public struct GrugStatusBar: View {

    public var palette: SurfacePalette

    @State private var batteryLevel: Double = 1.0
    @State private var isCharging: Bool = false

    public init(palette: SurfacePalette) {
        self.palette = palette
    }

    public var body: some View {
        HStack(alignment: .center, spacing: 0) {
            // 左翼：手写实时时间（按整分对齐系统时钟，避让灵动岛左耳）
            TimelineView(.everyMinute) { context in
                Text(Self.formattedClock(from: context.date))
                    .font(GrugFont.statusBar)
                    .foregroundStyle(palette.ink)
                    .lineLimit(1)
                    .fixedSize()
            }

            // 中央留白：自然避让灵动岛 / 刘海
            Spacer(minLength: 120)

            // 右翼：Grug 招牌极简手绘电池 `[100]|`（充电时附手绘闪电）
            HStack(alignment: .center, spacing: 4) {
                if isCharging {
                    GrugIcon(.bolt, size: 11, lineWidth: 1.45)
                        .foregroundStyle(palette.seal)
                }

                GrugHandDrawnBattery(
                    level: batteryLevel,
                    isCharging: isCharging,
                    palette: palette
                )
            }
            .fixedSize()
        }
        .padding(.leading, 24)
        .padding(.trailing, 20)
        .padding(.vertical, 4)
        .frame(maxWidth: .infinity, minHeight: 26)
        .onAppear {
            UIDevice.current.isBatteryMonitoringEnabled = true
            refreshBattery()
        }
        .onDisappear {
            UIDevice.current.isBatteryMonitoringEnabled = false
        }
        .onReceive(NotificationCenter.default.publisher(for: UIDevice.batteryLevelDidChangeNotification)) { _ in
            refreshBattery()
        }
        .onReceive(NotificationCenter.default.publisher(for: UIDevice.batteryStateDidChangeNotification)) { _ in
            refreshBattery()
        }
        .accessibilityHidden(true)
    }

    // MARK: - 实时时间与电量采集

    private nonisolated static func formattedClock(from date: Date) -> String {
        let components = Calendar.autoupdatingCurrent.dateComponents([.hour, .minute], from: date)
        let hour = components.hour ?? 9
        let minute = components.minute ?? 41
        return String(format: "%d:%02d", hour, minute)
    }

    private func refreshBattery() {
        let device = UIDevice.current
        let rawLevel = device.batteryLevel
        let state = device.batteryState

        if rawLevel < 0 || state == .unknown {
            // 模拟器或电量不可读时优雅降级为满格 100，不显示负号
            batteryLevel = 1.0
            isCharging = false
        } else {
            batteryLevel = Double(min(max(rawLevel, 0), 1))
            isCharging = (state == .charging || state == .full)
        }
    }
}

// MARK: - Grug 极简手绘电池 `[100]|`

@MainActor
private struct GrugHandDrawnBattery: View {

    let level: Double
    let isCharging: Bool
    let palette: SurfacePalette

    private var percentage: Int {
        max(0, min(100, Int((level * 100).rounded())))
    }

    private var isLowBattery: Bool {
        !isCharging && percentage <= 20
    }

    private var fillColor: Color {
        if isCharging {
            return palette.seal.opacity(0.24)
        }
        if isLowBattery {
            return palette.seal.opacity(0.26)
        }
        return palette.ink.opacity(0.14)
    }

    private var strokeColor: Color {
        isLowBattery ? palette.seal : palette.ink.opacity(0.88)
    }

    private var digitColor: Color {
        isLowBattery ? palette.seal : palette.ink
    }

    var body: some View {
        HStack(alignment: .center, spacing: 2.5) {
            ZStack {
                // 按电量比例填充的手绘墨块（衬于数字下方，保证数字始终清晰）
                GeometryReader { geo in
                    let clamped = max(0.0, min(1.0, level))
                    if clamped > 0 {
                        let innerInset: CGFloat = 2.2
                        let maxFillWidth = max(0, geo.size.width - innerInset * 2)
                        let fillWidth = max(3, maxFillWidth * clamped)
                        HandDrawnBatteryFillShape()
                            .fill(fillColor)
                            .frame(
                                width: fillWidth,
                                height: max(0, geo.size.height - innerInset * 2)
                            )
                            .offset(x: innerInset, y: innerInset)
                    }
                }

                // 居中手写电量数字（如 100 / 84 / 18，使用固定手绘字体不叠加等宽修饰器）
                Text("\(percentage)")
                    .font(GrugFont.fixed(size: 10.5))
                    .foregroundStyle(digitColor)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)

                // 微歪手绘圆角电池外框
                HandDrawnBatteryFrameShape()
                    .stroke(
                        strokeColor,
                        style: StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round)
                    )
            }
            .frame(width: 34, height: 17)

            // 电池右侧一短竖线正极 `|`
            HandDrawnBatteryTerminalShape()
                .stroke(
                    strokeColor,
                    style: StrokeStyle(lineWidth: 1.7, lineCap: .round)
                )
                .frame(width: 2.5, height: 7.5)
        }
    }
}

// MARK: - 手绘电池几何路径（纯 SwiftUI Shape，严格 Sendable）

private struct HandDrawnBatteryFrameShape: Shape, Sendable {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        guard rect.width > 4, rect.height > 4 else { return p }
        let x0 = rect.minX + 0.8
        let y0 = rect.minY + 0.8
        let x1 = rect.maxX - 0.8
        let y1 = rect.maxY - 0.8
        let r = min(4.2, min(rect.width, rect.height) * 0.28)

        // 顶边（微拱）
        p.move(to: CGPoint(x: x0 + r, y: y0 + 0.3))
        p.addQuadCurve(
            to: CGPoint(x: x1 - r, y: y0 - 0.2),
            control: CGPoint(x: rect.midX, y: y0 - 0.5)
        )
        // 右上圆角
        p.addQuadCurve(
            to: CGPoint(x: x1 + 0.2, y: y0 + r),
            control: CGPoint(x: x1 + 0.2, y: y0 - 0.1)
        )
        // 右边（轻微手抖）
        p.addQuadCurve(
            to: CGPoint(x: x1 - 0.2, y: y1 - r),
            control: CGPoint(x: x1 + 0.5, y: rect.midY)
        )
        // 右下圆角
        p.addQuadCurve(
            to: CGPoint(x: x1 - r, y: y1 + 0.2),
            control: CGPoint(x: x1, y: y1 + 0.2)
        )
        // 底边（微微下沉）
        p.addQuadCurve(
            to: CGPoint(x: x0 + r, y: y1 - 0.2),
            control: CGPoint(x: rect.midX, y: y1 + 0.5)
        )
        // 左下圆角
        p.addQuadCurve(
            to: CGPoint(x: x0 - 0.2, y: y1 - r),
            control: CGPoint(x: x0 - 0.2, y: y1)
        )
        // 左边
        p.addQuadCurve(
            to: CGPoint(x: x0 + 0.1, y: y0 + r),
            control: CGPoint(x: x0 - 0.5, y: rect.midY)
        )
        // 左上圆角收笔（留极微小手绘感）
        p.addQuadCurve(
            to: CGPoint(x: x0 + r + 0.6, y: y0 + 0.4),
            control: CGPoint(x: x0 + 0.1, y: y0 + 0.2)
        )
        return p
    }
}

private struct HandDrawnBatteryFillShape: Shape, Sendable {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        guard rect.width > 1, rect.height > 1 else { return p }
        let r = min(2.4, min(rect.width, rect.height) * 0.35)
        p.addRoundedRect(in: rect, cornerSize: CGSize(width: r, height: r))
        return p
    }
}

private struct HandDrawnBatteryTerminalShape: Shape, Sendable {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.midX - 0.2, y: rect.minY))
        p.addQuadCurve(
            to: CGPoint(x: rect.midX + 0.2, y: rect.maxY),
            control: CGPoint(x: rect.midX + 0.5, y: rect.midY)
        )
        return p
    }
}

// MARK: - 预览

#Preview("手绘状态栏 · 多纸面") {
    VStack(spacing: 16) {
        ForEach(PaperSurface.solidSurfaces) { surface in
            let palette = SurfacePalette(surface: surface, colorScheme: .light)
            GrugStatusBar(palette: palette)
                .padding(.vertical, 6)
                .background(palette.background)
        }
    }
}
