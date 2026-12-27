//
//  Preferences.swift
//
//  本地偏好配置（离线）。写在 App Group 的 UserDefaults 里，所以小组件也读得到同一份。
//  用一个小包装类（Observation 可观察），不用各自散落的 @AppStorage，
//  这样偏好只有一个来源、可以注入、也能在测试里清空。
//

import Foundation
import CoreGraphics
import Observation
#if canImport(WidgetKit)
import WidgetKit
#endif

/// 纸面主题（Grug 式一纸一墨：跟随系统 / 白纸 / 暗洞 / 松林 / 晴空 / 薄荷 / 夜海 / 晨黄 / 暖陶 / 薰衣草）。
public enum PaperSurface: String, CaseIterable, Codable, Identifiable, Sendable {
    case system
    case paper
    case cave
    case forest
    case sky
    case mint
    case dusk
    case sunlit
    case terracotta
    case lavender

    public var id: String { rawValue }

    /// 不含「随系统」的全部纯色纸面列表（便于色点选择器与独立小组件配色使用）。
    public static var solidSurfaces: [PaperSurface] {
        [.paper, .cave, .forest, .sky, .mint, .dusk, .sunlit, .terracotta, .lavender]
    }

    public var title: String {
        switch self {
        case .system: return "随系统"
        case .paper: return "暖白纸"
        case .cave: return "暗洞"
        case .forest: return "松林"
        case .sky: return "晴空"
        case .mint: return "薄荷"
        case .dusk: return "夜海"
        case .sunlit: return "晨黄"
        case .terracotta: return "暖陶"
        case .lavender: return "薰衣草"
        }
    }

    /// 简短纸面说明（用于换纸面选择器与无障碍朗读）。
    public var subtitle: String {
        switch self {
        case .system: return "随浅色或深色外观切换"
        case .paper: return "暖白纸面 · 暖墨"
        case .cave: return "炭灰暗洞 · 米白粉笔"
        case .forest: return "深松绿纸 · 浅鹅黄墨"
        case .sky: return "晴空蓝纸 · 深松绿墨"
        case .mint: return "淡薄荷纸 · 暗酒红墨"
        case .dusk: return "深靛夜纸 · 暖橙墨"
        case .sunlit: return "亮黄纸面 · 森林绿墨"
        case .terracotta: return "暖陶红纸 · 深赭墨"
        case .lavender: return "薰衣草淡紫纸 · 深炭墨"
        }
    }

    /// 在 SwiftUI 中是否强制深色或浅色外观（`.system` 交回系统）。
    public var prefersDarkInterface: Bool? {
        switch self {
        case .system: return nil
        case .paper, .sky, .mint, .sunlit, .terracotta, .lavender: return false
        case .cave, .forest, .dusk: return true
        }
    }

    /// 色点预览：纸面底色 24-bit HEX（`.system` 取暖白纸作为基准色）。
    public var swatchPaperHex: UInt32 {
        switch self {
        case .system, .paper: return 0xFAF7F0
        case .cave: return 0x181715
        case .forest: return 0x034232
        case .sky: return 0x76C5FF
        case .mint: return 0xC7F9E4
        case .dusk: return 0x0B0B1A
        case .sunlit: return 0xFFDF00
        case .terracotta: return 0xD9855D
        case .lavender: return 0xC9B8EE
        }
    }

    /// 色点预览：主墨色 24-bit HEX。
    public var swatchInkHex: UInt32 {
        switch self {
        case .system, .paper: return 0x24211D
        case .cave: return 0xF0ECE2
        case .forest: return 0xE6E2B3
        case .sky: return 0x0A4035
        case .mint: return 0x7D1E16
        case .dusk: return 0xF28C38
        case .sunlit: return 0x2B5B3B
        case .terracotta: return 0x231610
        case .lavender: return 0x181620
        }
    }

    /// 色点预览：印章强调色 24-bit HEX。
    public var swatchSealHex: UInt32 {
        switch self {
        case .system, .paper: return 0xB0411E
        case .cave: return 0xE6734D
        case .forest: return 0xF5B971
        case .sky: return 0x8C2512
        case .mint: return 0x9E261B
        case .dusk: return 0xFFB56B
        case .sunlit: return 0x9C2D11
        case .terracotta: return 0x5B1907
        case .lavender: return 0x6E2448
        }
    }
}

/// 笔尖粗细档位。
public enum PenWidth: String, CaseIterable, Codable, Identifiable, Sendable {
    case thin
    case medium
    case thick

    public var id: String { rawValue }

    /// 实际笔宽（pt）。
    public var points: CGFloat {
        switch self {
        case .thin: return 2.2
        case .medium: return 4.2
        case .thick: return 7.6
        }
    }

    public var title: String {
        switch self {
        case .thin: return "细"
        case .medium: return "中"
        case .thick: return "粗"
        }
    }
}

/// 所有本地偏好。`@Observable` 让 SwiftUI 自动跟着变。
@MainActor
@Observable
public final class PreferencesStore {

    // MARK: - 存储键

    private enum Key {
        static let surface = "prefs.surface"
        static let reminderEnabled = "prefs.reminderEnabled"
        static let reminderMinutes = "prefs.reminderMinutes"
        static let penWidth = "prefs.penWidth"
        static let haptics = "prefs.haptics"
        static let hasFinishedFirstRun = "prefs.hasFinishedFirstRun"
        static let usesHandDrawnStatusBar = "prefs.usesHandDrawnStatusBar"
    }

    private let defaults: UserDefaults

    // MARK: - 值

    /// 纸面主题（默认跟随系统，使系统浅色/深色外观自然生效；随时可在今日页一键换色）。
    public var surface: PaperSurface {
        didSet {
            guard surface != oldValue else { return }
            defaults.set(surface.rawValue, forKey: Key.surface)
            #if canImport(WidgetKit)
            WidgetReloadScheduler.scheduleReload()
            #endif
        }
    }

    /// 每日提醒是否开启。
    public var reminderEnabled: Bool {
        didSet { defaults.set(reminderEnabled, forKey: Key.reminderEnabled) }
    }

    /// 每日提醒的时间（从当天 0 点起的分钟数；默认 8:30 = 510）。
    public var reminderMinutes: Int {
        didSet {
            let clamped = Self.clampMinutes(reminderMinutes)
            if reminderMinutes != clamped {
                reminderMinutes = clamped
                return
            }
            defaults.set(clamped, forKey: Key.reminderMinutes)
        }
    }

    /// 画笔粗细。
    public var penWidth: PenWidth {
        didSet { defaults.set(penWidth.rawValue, forKey: Key.penWidth) }
    }

    /// 轻触反馈。
    public var hapticsEnabled: Bool {
        didSet { defaults.set(hapticsEnabled, forKey: Key.haptics) }
    }

    /// 是否已经完成第一次打开时的引导。
    public var hasFinishedFirstRun: Bool {
        didSet { defaults.set(hasFinishedFirstRun, forKey: Key.hasFinishedFirstRun) }
    }

    /// 是否启用 Grug 风格手绘顶部状态栏（默认开启，可在设置中切回系统状态栏）。
    public var usesHandDrawnStatusBar: Bool {
        didSet { defaults.set(usesHandDrawnStatusBar, forKey: Key.usesHandDrawnStatusBar) }
    }

    // MARK: - 初始化

    public init(defaults: UserDefaults = AppGroup.defaults) {
        self.defaults = defaults

        let surfaceRaw = defaults.string(forKey: Key.surface) ?? PaperSurface.system.rawValue
        self.surface = PaperSurface(rawValue: surfaceRaw) ?? .system

        self.reminderEnabled = defaults.object(forKey: Key.reminderEnabled) as? Bool ?? false
        let storedMinutes = defaults.object(forKey: Key.reminderMinutes) as? Int ?? 510
        self.reminderMinutes = Self.clampMinutes(storedMinutes)

        let penRaw = defaults.string(forKey: Key.penWidth) ?? PenWidth.medium.rawValue
        self.penWidth = PenWidth(rawValue: penRaw) ?? .medium

        self.hapticsEnabled = defaults.object(forKey: Key.haptics) as? Bool ?? true
        self.hasFinishedFirstRun = defaults.object(forKey: Key.hasFinishedFirstRun) as? Bool ?? false
        self.usesHandDrawnStatusBar = defaults.object(forKey: Key.usesHandDrawnStatusBar) as? Bool ?? false
    }

    // MARK: - 便利

    /// 提醒时间的时分（用来喂给 DatePicker / 通知调度）。
    public var reminderTime: (hour: Int, minute: Int) {
        let clamped = Self.clampMinutes(reminderMinutes)
        return (clamped / 60, clamped % 60)
    }

    /// 给小组件读的一份快照（不依赖 @Observable，且标记 nonisolated 供 TimelineProvider 同步读取）。
    public nonisolated static func snapshot(defaults: UserDefaults = AppGroup.defaults) -> (surface: PaperSurface, reminderEnabled: Bool) {
        let raw = defaults.string(forKey: Key.surface) ?? PaperSurface.system.rawValue
        return (
            PaperSurface(rawValue: raw) ?? .system,
            defaults.object(forKey: Key.reminderEnabled) as? Bool ?? false
        )
    }

    private nonisolated static func clampMinutes(_ minutes: Int) -> Int {
        max(0, min(24 * 60 - 1, minutes))
    }
}
