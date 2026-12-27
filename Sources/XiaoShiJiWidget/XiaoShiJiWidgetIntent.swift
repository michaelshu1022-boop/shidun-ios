//
//  XiaoShiJiWidgetIntent.swift
//  小石记 · XiaoShiJiWidget
//
//  桌面与锁屏小组件的 AppIntents 配置（iOS 17+）。
//  允许用户长按任意一个小组件，通过「编辑小组件」独立选择纸面颜色与是否展示当日涂鸦；
//  从而在主屏幕上同时摆出「晨黄大号涂鸦组件 + 松林/暖白小号语录组件」的 Grug 桌面组合。
//

import AppIntents
import Foundation
import WidgetKit

// MARK: - 纸面颜色选项（覆盖全部 10 套纸色配置）

/// 单个小组件可独立指定的纸面颜色（`followApp` 跟随主 App，其余 9 项锁定纯色纸面）。
enum WidgetSurfaceOption: String, AppEnum, CaseIterable, Sendable {
    case followApp
    case paper
    case cave
    case forest
    case sky
    case mint
    case dusk
    case sunlit
    case terracotta
    case lavender

    static let typeDisplayRepresentation: TypeDisplayRepresentation = TypeDisplayRepresentation(name: "纸面颜色")

    static let caseDisplayRepresentations: [WidgetSurfaceOption: DisplayRepresentation] = [
        .followApp: DisplayRepresentation(title: "跟随 App", subtitle: "与主 App 当前纸面保持同步"),
        .paper: DisplayRepresentation(title: "暖白纸", subtitle: "暖白纸面 · 暖墨"),
        .cave: DisplayRepresentation(title: "暗洞", subtitle: "炭灰暗洞 · 米白粉笔"),
        .forest: DisplayRepresentation(title: "松林", subtitle: "深林绿纸 · 浅鹅黄墨"),
        .sky: DisplayRepresentation(title: "晴空", subtitle: "晴空蓝纸 · 深松绿墨"),
        .mint: DisplayRepresentation(title: "薄荷", subtitle: "淡薄荷纸 · 暗酒红墨"),
        .dusk: DisplayRepresentation(title: "夜海", subtitle: "深靛夜纸 · 暖橙墨"),
        .sunlit: DisplayRepresentation(title: "晨黄", subtitle: "晨光黄纸 · 松林绿墨"),
        .terracotta: DisplayRepresentation(title: "暖陶", subtitle: "暖陶红纸 · 深赭墨"),
        .lavender: DisplayRepresentation(title: "薰衣草", subtitle: "薰衣草淡紫纸 · 深炭墨")
    ]

    /// 转换为对应的 `PaperSurface`；选择 `.followApp` 时返回 `nil`，由调用方回落到 App 偏好。
    var paperSurface: PaperSurface? {
        switch self {
        case .followApp: return nil
        case .paper: return .paper
        case .cave: return .cave
        case .forest: return .forest
        case .sky: return .sky
        case .mint: return .mint
        case .dusk: return .dusk
        case .sunlit: return .sunlit
        case .terracotta: return .terracotta
        case .lavender: return .lavender
        }
    }

    /// 结合主 App 偏好解析出最终生效的 `PaperSurface`。
    func resolvedSurface(fallback: PaperSurface) -> PaperSurface {
        paperSurface ?? fallback
    }
}

// MARK: - 今日小石小组件配置 Intent

/// 长按「今日小石」小组件「编辑小组件」面板对应的配置 Intent。
struct XiaoShiJiWidgetIntent: WidgetConfigurationIntent {

    static let title: LocalizedStringResource = "今日小石配置"

    static let description = IntentDescription("为当前小组件单独挑选纸面颜色，并选择是否展示当日手绘涂鸦与照片。")

    @Parameter(title: "纸面颜色", default: .followApp)
    var surface: WidgetSurfaceOption

    @Parameter(title: "展示当日涂鸦与照片", default: true)
    var showsDoodle: Bool

    init() {}

    init(surface: WidgetSurfaceOption, showsDoodle: Bool = true) {
        self.surface = surface
        self.showsDoodle = showsDoodle
    }
}

// MARK: - 小石手绘日历小组件配置 Intent

/// 长按「小石日历」手绘月历小组件「编辑小组件」面板对应的独立换色 Intent。
struct XiaoShiJiCalendarWidgetIntent: WidgetConfigurationIntent {

    static let title: LocalizedStringResource = "小石手绘日历配置"

    static let description = IntentDescription("为手绘月历小组件单独挑选纸面颜色，与主屏幕纸面自由搭配。")

    @Parameter(title: "纸面颜色", default: .followApp)
    var surface: WidgetSurfaceOption

    init() {}

    init(surface: WidgetSurfaceOption) {
        self.surface = surface
    }
}
