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

/// 纸面主题（对应 DESIGN.md 的「纸面」概念：米纸 / 暗洞 / 跟随系统）。
public enum PaperSurface: String, CaseIterable, Codable, Identifiable, Sendable {
    case paper
    case cave
    case system

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .paper: return "米纸"
        case .cave: return "暗洞"
        case .system: return "跟随系统"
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
        case .thin: return 2.0
        case .medium: return 4.5
        case .thick: return 8.0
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
    }

    private let defaults: UserDefaults

    // MARK: - 值

    /// 纸面主题（默认跟随系统，使系统浅色/深色外观自然生效）。
    public var surface: PaperSurface {
        didSet {
            defaults.set(surface.rawValue, forKey: Key.surface)
            #if canImport(WidgetKit)
            WidgetCenter.shared.reloadAllTimelines()
            #endif
        }
    }

    /// 每日提醒是否开启。
    public var reminderEnabled: Bool {
        didSet { defaults.set(reminderEnabled, forKey: Key.reminderEnabled) }
    }

    /// 每日提醒的时间（从当天 0 点起的分钟数；默认 7:30 = 450）。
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

    /// 是否已经完成第一次打开时的引导（下一节点用）。
    public var hasFinishedFirstRun: Bool {
        didSet { defaults.set(hasFinishedFirstRun, forKey: Key.hasFinishedFirstRun) }
    }

    // MARK: - 初始化

    public init(defaults: UserDefaults = AppGroup.defaults) {
        self.defaults = defaults

        let surfaceRaw = defaults.string(forKey: Key.surface) ?? PaperSurface.system.rawValue
        self.surface = PaperSurface(rawValue: surfaceRaw) ?? .system

        self.reminderEnabled = defaults.object(forKey: Key.reminderEnabled) as? Bool ?? false
        let storedMinutes = defaults.object(forKey: Key.reminderMinutes) as? Int ?? 450
        self.reminderMinutes = Self.clampMinutes(storedMinutes)

        let penRaw = defaults.string(forKey: Key.penWidth) ?? PenWidth.medium.rawValue
        self.penWidth = PenWidth(rawValue: penRaw) ?? .medium

        self.hapticsEnabled = defaults.object(forKey: Key.haptics) as? Bool ?? true
        self.hasFinishedFirstRun = defaults.object(forKey: Key.hasFinishedFirstRun) as? Bool ?? false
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
