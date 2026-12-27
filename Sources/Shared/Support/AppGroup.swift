//
//  AppGroup.swift
//  小石记 · XiaoShiJi
//
//  App 与桌面小组件共用的「同一个口袋」：App Group 容器。
//  只有这个常量里的值需要和 Resources/XiaoShiJi.entitlements 保持一致。
//

import Foundation

public enum AppGroup {
    /// 与 Resources/XiaoShiJi.entitlements 里的 application-groups 必须一致。
    public static let identifier = "group.com.example.xiaoshiji"

    /// 共享的磁盘目录，不存在时返回 nil（未配置 App Group 时的保守退化）。
    public static var containerURL: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: identifier)
    }

    /// 共享的 UserDefaults（小组件读今日语录、读偏好都用它）。
    /// 仅在 App Group 容器真正可用时才使用 suiteName，避免无权限时写入被静默丢弃。
    public static var defaults: UserDefaults {
        if containerURL != nil, let shared = UserDefaults(suiteName: identifier) {
            return shared
        }
        return .standard
    }

    /// 共享给大号桌面小组件展示的今日涂鸦轻量 PNG 路径（不把 SwiftData/PencilKit 拖进小组件）。
    public static func widgetDoodleURL(dayNumber: Int) -> URL? {
        guard let base = containerURL else { return nil }
        return base
            .appendingPathComponent("WidgetDoodles", isDirectory: true)
            .appendingPathComponent("day-\(dayNumber).png")
    }
}
